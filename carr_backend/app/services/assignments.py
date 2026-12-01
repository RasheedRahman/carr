import secrets
from datetime import datetime
from typing import Optional

from app.models import Driver, Ride, RideStatus
from app.services.offers import driver_active_ride
from app.services.pricing import fare_for, get_company, normalize_category
from app.services.tracking import build_tracking
from app.services.ws_manager import manager


class AssignmentError(Exception):
    def __init__(self, message: str, status_code: int = 409):
        super().__init__(message)
        self.message = message
        self.status_code = status_code


async def assign_ride_to_driver(
    ride: Ride,
    driver: Driver,
    assigned_by: str,
    source: str = "company",
) -> Ride:
    if ride.status not in (RideStatus.PENDING, RideStatus.SCHEDULED):
        raise AssignmentError("Ride is no longer available")
    if driver is None:
        raise AssignmentError("Driver not found", 404)
    if not driver.is_active or (driver.approval_status or "approved") != "approved":
        raise AssignmentError("Driver is not active")
    if not driver.is_available:
        raise AssignmentError("Driver is offline")
    if await driver_active_ride(driver.id) is not None:
        raise AssignmentError("Driver is on another ride")
    if normalize_category(ride.vehicle_category) != normalize_category(
        driver.vehicle_category
    ):
        raise AssignmentError("Vehicle category does not match this ride")

    company = await get_company(driver.company_id)
    breakdown = fare_for(
        driver,
        company,
        ride.distance_km or 0.0,
        ride.duration_minutes or 0.0,
        ride.ride_type,
        ride.vehicle_category,
    )
    now = datetime.utcnow()
    ride.driver = driver
    if driver.last_lat is not None and driver.last_lng is not None:
        ride.driver_lat = driver.last_lat
        ride.driver_lng = driver.last_lng
        ride.driver_location_at = driver.last_location_at or now
    ride.ride_pin = f"{secrets.randbelow(9000) + 1000}"
    ride.status = RideStatus.ACCEPTED
    ride.accepted_at = now
    ride.estimated_fare = breakdown["total_fare"]
    ride.base_fare = breakdown["base_fare"]
    ride.distance_fare = breakdown["distance_fare"]
    ride.time_fare = breakdown["time_fare"]
    ride.surge_multiplier = breakdown["surge_multiplier"]
    ride.taxes = breakdown["taxes"]
    ride.rate_source = breakdown["rate_source"]
    ride.rate_snapshot = breakdown["rate_snapshot"]
    ride.company_id = driver.company_id
    ride.source = source
    ride.assignment_type = "manual"
    ride.assigned_by = assigned_by
    ride.commission_type = "none"
    ride.commission_value = 0.0
    ride.commission_base = round(max(0.0, ride.estimated_fare - ride.taxes), 2)
    ride.commission_amount = 0.0
    ride.commission_source = "manual"
    ride.driver_earning = ride.estimated_fare
    ride.dispatch_driver_ids = []
    ride.dispatch_expires_at = None
    ride.fare_status = "accepted"
    ride.updated_at = now
    await ride.save()

    try:
        await manager.broadcast(
            str(ride.id),
            {"event": "ride_update", "data": await build_tracking(ride)},
        )
        assigned = await build_tracking(ride, driver)
        assigned.pop("ride_pin", None)
        await manager.send_driver(
            str(driver.id),
            {"event": "ride_assigned", "data": assigned},
        )
    except Exception:
        pass
    return ride
