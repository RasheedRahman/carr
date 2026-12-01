import asyncio
from datetime import datetime, timedelta
from typing import Iterable, Optional

from beanie import PydanticObjectId

from app.models import Driver, Ride, RideStatus
from app.services.pricing import driver_rates_complete, get_company
from app.services.offers import driver_active_ride, offer_payload
from app.services.route_service import haversine_km
from app.services.ws_manager import manager

OFFER_SECONDS = 45
OFFER_LIMIT = 3
DISPATCH_RADII_KM = (3.0, 7.0, 15.0, 30.0)
ACTIVE_RIDE_STATUSES = (
    RideStatus.ACCEPTED.value,
    RideStatus.PICKED_UP.value,
    RideStatus.IN_PROGRESS.value,
)
_loop_task: Optional[asyncio.Task] = None


async def _busy_driver_ids() -> set[str]:
    rides = await Ride.find(
        {"status": {"$in": list(ACTIVE_RIDE_STATUSES)}, "driver": {"$ne": None}},
        fetch_links=True,
    ).to_list()
    result = set()
    for ride in rides:
        driver = ride.driver
        if driver is not None and getattr(driver, "id", None) is not None:
            result.add(str(driver.id))
    return result


def _unique(values: Iterable[str]) -> list[str]:
    seen: set[str] = set()
    result = []
    for value in values:
        if value not in seen:
            seen.add(value)
            result.append(value)
    return result


async def _ranked_drivers(ride: Ride) -> list[tuple[float, Driver]]:
    excluded = set(ride.declined_driver_ids or [])
    busy = await _busy_driver_ids()
    drivers = await Driver.find(
        Driver.is_available == True,
        Driver.is_active == True,
        Driver.approval_status == "approved",
        Driver.vehicle_category == (ride.vehicle_category or "sedan"),
    ).to_list()
    ranked = []
    for driver in drivers:
        driver_id = str(driver.id)
        if driver_id in excluded or driver_id in busy:
            continue
        if driver.company_id:
            pass  # company drivers live off the company card or Carr global rates
        elif not driver_rates_complete(driver):
            continue
        distance = 0.0
        if (
            ride.pickup_lat is not None
            and ride.pickup_lng is not None
            and driver.last_lat is not None
            and driver.last_lng is not None
        ):
            distance = haversine_km(
                ride.pickup_lat,
                ride.pickup_lng,
                driver.last_lat,
                driver.last_lng,
            )
        ranked.append((distance, driver))
    ranked.sort(key=lambda item: (item[0], -(item[1].rating or 0)))
    return ranked


async def discard_ride(ride: Ride, reason: str) -> None:
    now = datetime.utcnow()
    offered = list(ride.dispatch_driver_ids or [])
    ride.updated_at = now
    if offered:
        try:
            await manager.broadcast_drivers(
                offered,
                {"event": "ride_offer_expired", "data": {"ride_id": str(ride.id)}},
            )
        except Exception:
            pass
    try:
        from app.services.tracking import build_tracking

        data = await build_tracking(ride)
        data["status"] = RideStatus.CANCELLED.value
        data["cancellation_reason"] = reason
        await manager.broadcast(
            str(ride.id),
            {"event": "ride_update", "data": data},
        )
    except Exception:
        pass
    await ride.delete()


_cancel_unavailable = discard_ride


async def dispatch_ride(ride: Ride) -> list[str]:
    now = datetime.utcnow()
    if ride.target_driver_id:
        try:
            driver = await Driver.get(PydanticObjectId(ride.target_driver_id))
        except Exception:
            driver = None
        unavailable = (
            driver is None
            or not driver.is_available
            or not driver.is_active
            or (driver.approval_status or "approved") != "approved"
            or (driver.vehicle_category or "sedan") != (ride.vehicle_category or "sedan")
        )
        busy = not unavailable and await driver_busy(driver)
        if unavailable or busy:
            if ride.auto_match:
                previous = ride.target_driver_id
                if previous:
                    ride.declined_driver_ids = _unique(
                        list(ride.declined_driver_ids or []) + [previous]
                    )
                ride.target_driver_id = None
                ride.dispatch_wave = 0
                ride.dispatch_driver_ids = []
                ride.dispatch_expires_at = None
                ride.fare_status = None
                ride.updated_at = now
                await ride.save()
            else:
                await _cancel_unavailable(
                    ride,
                    "Driver is no longer available"
                    if unavailable
                    else "Driver is on another ride",
                )
                return []
        else:
            offered = [str(driver.id)]
            ride.dispatch_driver_ids = offered
            ride.dispatch_expires_at = now + timedelta(seconds=OFFER_SECONDS)
            ride.fare_status = "offered"
            ride.updated_at = now
            await ride.save()
            try:
                await manager.send_driver(
                    str(driver.id),
                    {"event": "ride_offer", "data": await offer_payload(ride, driver, now)},
                )
                await manager.broadcast(
                    str(ride.id),
                    {
                        "event": "dispatch_update",
                        "data": {
                            "ride_id": str(ride.id),
                            "wave": ride.dispatch_wave,
                            "offered_drivers": 1,
                            "expires_at": ride.dispatch_expires_at.isoformat(),
                        },
                    },
                )
            except Exception:
                pass
            return offered

    ranked = await _ranked_drivers(ride)
    radius = DISPATCH_RADII_KM[min(ride.dispatch_wave, len(DISPATCH_RADII_KM) - 1)]
    if ride.pickup_lat is not None and ride.pickup_lng is not None:
        selected = [
            (distance, driver) for distance, driver in ranked if distance <= radius
        ][:OFFER_LIMIT]
    else:
        selected = ranked[:OFFER_LIMIT]
    offered = [str(driver.id) for _, driver in selected]
    if not offered and ride.dispatch_wave >= len(DISPATCH_RADII_KM) - 1:
        # No driver within the maximum radius in any wave: the booking dies
        # here rather than sitting in PENDING forever.
        await discard_ride(ride, "No drivers available")
        return []

    ride.dispatch_driver_ids = offered
    ride.dispatch_radius_km = radius
    ride.dispatch_expires_at = now + timedelta(seconds=OFFER_SECONDS)
    ride.fare_status = "offered" if offered else "no_drivers"
    ride.updated_at = now
    await ride.save()
    try:
        for _, driver in selected:
            await manager.send_driver(
                str(driver.id),
                {"event": "ride_offer", "data": await offer_payload(ride, driver, now)},
            )
        await manager.broadcast(
            str(ride.id),
            {
                "event": "dispatch_update",
                "data": {
                    "ride_id": str(ride.id),
                    "wave": ride.dispatch_wave,
                    "offered_drivers": len(offered),
                    "expires_at": ride.dispatch_expires_at.isoformat(),
                },
            },
        )
    except Exception:
        pass
    return offered


async def driver_busy(driver: Driver) -> bool:
    return await driver_active_ride(driver.id) is not None


async def reassign_expired(ride: Ride) -> None:
    if ride.target_driver_id:
        if ride.auto_match:
            offered = [ride.target_driver_id]
            try:
                await manager.broadcast_drivers(
                    offered,
                    {"event": "ride_offer_expired", "data": {"ride_id": str(ride.id)}},
                )
            except Exception:
                pass
            ride.declined_driver_ids = _unique(
                list(ride.declined_driver_ids or []) + offered
            )
            ride.dispatch_driver_ids = [
                d for d in (ride.dispatch_driver_ids or []) if d not in offered
            ]
            ride.target_driver_id = None
            ride.dispatch_wave = 0
            ride.updated_at = datetime.utcnow()
            await ride.save()
            await dispatch_ride(ride)
            return
        await _cancel_unavailable(ride, "Driver did not respond")
        return
    offered = list(ride.dispatch_driver_ids or [])
    try:
        await manager.broadcast_drivers(
            offered,
            {"event": "ride_offer_expired", "data": {"ride_id": str(ride.id)}},
        )
    except Exception:
        pass
    ride.declined_driver_ids = _unique(
        list(ride.declined_driver_ids or []) + offered
    )
    ride.dispatch_wave += 1
    ride.updated_at = datetime.utcnow()
    await ride.save()
    await dispatch_ride(ride)


async def _tick() -> None:
    now = datetime.utcnow()
    scheduled = await Ride.find(
        {
            "status": RideStatus.SCHEDULED.value,
            "scheduled_for": {"$lte": now + timedelta(minutes=15)},
        }
    ).to_list()
    for ride in scheduled:
        ride.status = RideStatus.PENDING
        ride.updated_at = now
        await ride.save()
        await dispatch_ride(ride)

    expired = await Ride.find(
        {
            "status": RideStatus.PENDING.value,
            "dispatch_expires_at": {"$lte": now},
        }
    ).to_list()
    for ride in expired:
        await reassign_expired(ride)


async def _run_loop() -> None:
    while True:
        try:
            await _tick()
        except Exception:
            pass
        await asyncio.sleep(10)


def start_dispatch_loop() -> None:
    global _loop_task
    if _loop_task is None or _loop_task.done():
        _loop_task = asyncio.create_task(_run_loop())


async def stop_dispatch_loop() -> None:
    global _loop_task
    if _loop_task is None:
        return
    _loop_task.cancel()
    try:
        await _loop_task
    except asyncio.CancelledError:
        pass
    _loop_task = None
