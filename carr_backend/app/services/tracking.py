from datetime import datetime
from typing import Any, Optional

from app.models import Customer, Driver, Ride, RideStatus
from app.services.route_service import fare_breakdown, route_between


def _target_for(ride: Ride) -> tuple[Optional[float], Optional[float]]:
    if ride.status == RideStatus.ACCEPTED:
        return ride.pickup_lat, ride.pickup_lng
    if ride.status in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS):
        return ride.drop_lat, ride.drop_lng
    return None, None


async def _resolve_driver(ride: Ride, driver: Optional[Driver] = None) -> Optional[Driver]:
    if driver is not None:
        return driver
    if ride.driver is None:
        return None
    if getattr(ride.driver, "name", None):
        return ride.driver  # type: ignore[return-value]
    try:
        return await ride.driver.fetch()
    except Exception:
        return None


async def _resolve_customer(ride: Ride) -> Optional[Customer]:
    if ride.customer is None:
        return None
    if getattr(ride.customer, "name", None):
        return ride.customer  # type: ignore[return-value]
    try:
        return await ride.customer.fetch()
    except Exception:
        return None


async def build_tracking(
    ride: Ride, driver: Optional[Driver] = None
) -> dict[str, Any]:
    drv = await _resolve_driver(ride, driver)
    cust = await _resolve_customer(ride)
    customer_name = cust.name.split(" ")[0] if cust and cust.name else None
    lat = getattr(drv, "last_lat", None)
    if lat is None:
        lat = ride.driver_lat
    lng = getattr(drv, "last_lng", None)
    if lng is None:
        lng = ride.driver_lng
    target_lat, target_lng = _target_for(ride)

    eta: Optional[dict[str, Any]] = None
    if lat is not None and lng is not None and target_lat is not None and target_lng is not None:
        try:
            eta = await route_between(lat, lng, target_lat, target_lng)
        except Exception:
            eta = None

    if ride.base_fare or ride.distance_fare or ride.time_fare:
        breakdown = {
            "base_fare": ride.base_fare,
            "distance_fare": ride.distance_fare,
            "time_fare": ride.time_fare,
            "surge_multiplier": ride.surge_multiplier,
            "taxes": ride.taxes,
            "subtotal": round(
                (ride.base_fare + ride.distance_fare + ride.time_fare)
                * ride.surge_multiplier,
                2,
            ),
            "total_fare": ride.final_fare if ride.final_fare > 0 else ride.estimated_fare,
            "currency": "INR",
            "ride_type": ride.ride_type,
        }
    else:
        breakdown = fare_breakdown(
            ride.distance_km or 0.0,
            ride.duration_minutes or 0.0,
            ride.ride_type,
            ride.surge_multiplier or 1.0,
        )
        if ride.estimated_fare > 0:
            breakdown["total_fare"] = ride.estimated_fare

    return {
        "ride_id": str(ride.id),
        "status": ride.status,
        "pickup_location": ride.pickup_location,
        "drop_location": ride.drop_location,
        "pickup_title": ride.pickup_title,
        "drop_title": ride.drop_title,
        "pickup_lat": ride.pickup_lat,
        "pickup_lng": ride.pickup_lng,
        "drop_lat": ride.drop_lat,
        "drop_lng": ride.drop_lng,
        "customer_name": customer_name,
        "customer_avatar": cust.profile_picture_url if cust else None,
        "customer_rating": cust.rating if cust else None,
        "driver": {
            "id": str(drv.id) if drv else None,
            "name": drv.name if drv else None,
            "phone": drv.phone if drv else None,
            "vehicle_type": drv.vehicle_type if drv else None,
            "vehicle_number": drv.vehicle_number if drv else None,
            "vehicle_category": drv.vehicle_category if drv else None,
            "profile_picture_url": drv.profile_picture_url if drv else None,
            "rating": drv.rating if drv else None,
        } if drv else None,
        "driver_lat": lat,
        "driver_lng": lng,
        "eta_minutes": eta["duration_min"] if eta else None,
        "distance_remaining_km": eta["distance_km"] if eta else None,
        "provider": eta["provider"] if eta else None,
        "estimated_fare": ride.estimated_fare,
        "final_fare": ride.final_fare,
        "offered_fare": ride.offered_fare,
        "fare_status": ride.fare_status,
        "fare_breakdown": breakdown,
        "ride_pin": ride.ride_pin
        if ride.status in (RideStatus.ACCEPTED, RideStatus.PICKED_UP, RideStatus.IN_PROGRESS)
        and not ride.pin_verified
        else None,
        "pin_verified": ride.pin_verified,
        "payment_method": ride.payment_method,
        "is_paid": ride.is_paid,
        "awaiting_payment": ride.awaiting_payment,
        "scheduled_for": ride.scheduled_for.isoformat()
        if ride.scheduled_for
        else None,
        "cancellation_fee": ride.cancellation_fee,
        "cancellation_fee_paid": ride.cancellation_fee_paid,
        "cancelled_by": ride.cancelled_by,
        "driver_rating_given": ride.driver_rating,
        "driver_review": ride.driver_review,
        "customer_rating_given": ride.customer_rating,
        "share_token": ride.share_token,
        "stream_active": bool(
            ride.stream_started_at is not None
            and ride.stream_ended_at is None
            and ride.status in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS)
        ),
        "stream_started_at": ride.stream_started_at.isoformat()
        if ride.stream_started_at
        else None,
        "updated_at": datetime.utcnow().isoformat(),
    }
