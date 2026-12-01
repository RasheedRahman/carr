from datetime import datetime
from typing import Optional

from beanie import PydanticObjectId

from app.models import Driver, Ride, RideStatus
from app.services.route_service import haversine_km

ACTIVE_STATUSES = (
    RideStatus.ACCEPTED.value,
    RideStatus.PICKED_UP.value,
    RideStatus.IN_PROGRESS.value,
)


async def _customer(ride: Ride):
    customer = ride.customer
    if customer is None:
        return None
    if not getattr(customer, "name", None):
        try:
            customer = await customer.fetch()
        except Exception:
            return None
    if not getattr(customer, "name", None):
        return None
    return customer


async def _customer_name(ride: Ride) -> str:
    customer = await _customer(ride)
    return customer.name.split(" ")[0] if customer else "Customer"


async def _customer_avatar(ride: Ride):
    customer = await _customer(ride)
    return customer.profile_picture_url if customer else None


async def _customer_rating(ride: Ride):
    customer = await _customer(ride)
    return customer.rating if customer else None


def _seconds_left(ride: Ride, now: datetime) -> int:
    expires = ride.dispatch_expires_at
    if not expires:
        return 0
    return max(0, int((expires - now).total_seconds()))


async def offer_payload(
    ride: Ride,
    driver: Optional[Driver] = None,
    now: Optional[datetime] = None,
) -> dict:
    now = now or datetime.utcnow()
    distance = None
    if (
        driver is not None
        and driver.last_lat is not None
        and driver.last_lng is not None
        and ride.pickup_lat is not None
        and ride.pickup_lng is not None
    ):
        distance = round(
            haversine_km(
                driver.last_lat,
                driver.last_lng,
                ride.pickup_lat,
                ride.pickup_lng,
            ),
            2,
        )
    return {
        "id": str(ride.id),
        "customer_name": await _customer_name(ride),
        "customer_avatar": await _customer_avatar(ride),
        "customer_rating": await _customer_rating(ride),
        "customer_phone": "",
        "pickup_location": ride.pickup_location,
        "drop_location": ride.drop_location,
        "pickup_title": ride.pickup_title,
        "drop_title": ride.drop_title,
        "pickup_lat": ride.pickup_lat,
        "pickup_lng": ride.pickup_lng,
        "drop_lat": ride.drop_lat,
        "drop_lng": ride.drop_lng,
        "ride_type": ride.ride_type,
        "vehicle_category": ride.vehicle_category,
        "source": ride.source,
        "assignment_type": ride.assignment_type,
        "distance_km": ride.distance_km,
        "duration_minutes": ride.duration_minutes,
        "estimated_fare": ride.estimated_fare,
        "offered_fare": ride.offered_fare,
        "fare_status": ride.fare_status,
        "dispatch_expires_at": ride.dispatch_expires_at.isoformat()
        if ride.dispatch_expires_at
        else None,
        "seconds_left": _seconds_left(ride, now),
        "pickup_distance_km": distance,
        "target_driver_id": ride.target_driver_id,
        "payment_method": ride.payment_method,
        "created_at": ride.created_at.isoformat() if ride.created_at else None,
    }


async def pending_offers(driver: Driver) -> list[dict]:
    now = datetime.utcnow()
    rides = await Ride.find(
        {
            "status": RideStatus.PENDING.value,
            "dispatch_driver_ids": str(driver.id),
            "dispatch_expires_at": {"$gt": now},
        },
        fetch_links=True,
    ).sort("dispatch_expires_at").to_list()
    return [await offer_payload(ride, driver, now) for ride in rides]


async def driver_active_ride(driver_id) -> Optional[Ride]:
    try:
        object_id = PydanticObjectId(driver_id)
    except Exception:
        return None
    rides = await Ride.find(Ride.driver.id == object_id).to_list()
    for ride in rides:
        if ride.status in ACTIVE_STATUSES:
            return ride
    return None


async def active_rides(driver: Driver) -> list[dict]:
    rides = await Ride.find(
        Ride.driver.id == driver.id, fetch_links=True
    ).sort("-accepted_at").to_list()
    rides = [ride for ride in rides if ride.status in ACTIVE_STATUSES]
    result = []
    for ride in rides:
        result.append(
            {
                "id": str(ride.id),
                "pickup_location": ride.pickup_location,
                "drop_location": ride.drop_location,
                "pickup_title": ride.pickup_title,
                "drop_title": ride.drop_title,
                "pickup_lat": ride.pickup_lat,
                "pickup_lng": ride.pickup_lng,
                "drop_lat": ride.drop_lat,
                "drop_lng": ride.drop_lng,
                "distance_km": ride.distance_km,
                "estimated_fare": ride.estimated_fare,
                "final_fare": ride.final_fare,
                "ride_pin": ride.ride_pin,
                "pin_verified": ride.pin_verified,
                "status": ride.status,
                "payment_method": ride.payment_method,
                "awaiting_payment": ride.awaiting_payment,
                "ride_type": ride.ride_type,
                "customer_name": await _customer_name(ride),
                "customer_avatar": await _customer_avatar(ride),
                "customer_rating": await _customer_rating(ride),
                "accepted_at": ride.accepted_at.isoformat()
                if ride.accepted_at
                else None,
            }
        )
    return result
