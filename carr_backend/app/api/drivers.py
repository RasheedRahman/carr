from pydantic import BaseModel
from fastapi import APIRouter, Depends, HTTPException, Query
from typing import Optional
from datetime import datetime
from beanie import PydanticObjectId
from app.models import Driver, Ride, RideStatus
from app.api.auth import get_current_customer, get_current_driver
from app.services.offers import ACTIVE_STATUSES
from app.services.pricing import (
    clean_rate_card,
    driver_rates_complete,
    driver_rates_allowed,
    fare_for,
    get_company,
    normalize_category,
)

from app.services.route_service import (
    haversine_km,
    route_between,
)
from app.services.tracking import build_tracking
from app.services.wallet import wallet_summary
from app.services.ws_manager import manager

router = APIRouter(prefix="/drivers", tags=["drivers"])

class DriverProfileUpdate(BaseModel):
    profile_picture_url: Optional[str] = None


class DriverLocation(BaseModel):
    lat: float
    lng: float

class DriverRatesBody(BaseModel):
    rate_base_fare_local: Optional[float] = None
    rate_per_km_local: Optional[float] = None
    rate_per_min_local: Optional[float] = None
    rate_surge_max_local: Optional[float] = None
    rate_base_fare_city: Optional[float] = None
    rate_per_km_city: Optional[float] = None
    rate_per_min_city: Optional[float] = None
    rate_surge_max_city: Optional[float] = None
    rates: Optional[dict] = None


def _legacy_rates(driver: Driver) -> dict:
    return {
        "rate_base_fare_local": driver.rate_base_fare_local,
        "rate_per_km_local": driver.rate_per_km_local,
        "rate_per_min_local": driver.rate_per_min_local,
        "rate_surge_max_local": driver.rate_surge_max_local,
        "rate_base_fare_city": driver.rate_base_fare_city,
        "rate_per_km_city": driver.rate_per_km_city,
        "rate_per_min_city": driver.rate_per_min_city,
        "rate_surge_max_city": driver.rate_surge_max_city,
    }


async def _rates_payload(driver: Driver) -> dict:
    company = await get_company(driver.company_id)
    editable = driver_rates_allowed(driver, company)
    return {
        "vehicle_category": normalize_category(driver.vehicle_category),
        "rates_editable": editable,
        "managed_by": "self" if editable else "company",
        "company_id": driver.company_id,
        "company_name": company.name if company else None,
        "rate_card": driver.rate_card or {},
        "company_rate_card": (company.rate_card or {}) if company else {},
        **_legacy_rates(driver),
    }


def _apply_rate_update(driver: Driver, data: DriverRatesBody) -> None:
    category = normalize_category(driver.vehicle_category)
    if data.rates is not None:
        cleaned = clean_rate_card(data.rates)
        for key, value in cleaned.items():
            if key.startswith(f"{category}_"):
                driver.rate_card[key] = value
    for legacy, category_key, field in (
        ("rate_base_fare_local", "local", "base_fare"),
        ("rate_per_km_local", "local", "per_km"),
        ("rate_per_min_local", "local", "per_minute"),
        ("rate_surge_max_local", "local", "surge_max"),
        ("rate_base_fare_city", "city_to_city", "base_fare"),
        ("rate_per_km_city", "city_to_city", "per_km"),
        ("rate_per_min_city", "city_to_city", "per_minute"),
        ("rate_surge_max_city", "city_to_city", "surge_max"),
    ):
        value = getattr(data, legacy)
        if value is not None:
            setattr(driver, legacy, value)
            key = f"{category}_{category_key}"
            entry = driver.rate_card.get(key) or {}
            entry[field] = max(0.0, float(value))
            driver.rate_card[key] = entry


@router.patch("/me")
async def update_me(
    data: DriverProfileUpdate,
    driver: Driver = Depends(get_current_driver),
):
    driver.profile_picture_url = data.profile_picture_url
    await driver.save()
    return {
        "message": "Profile updated",
        "profile_picture_url": driver.profile_picture_url,
    }


@router.get("/me")
async def get_me(driver: Driver = Depends(get_current_driver)):
    company = await get_company(driver.company_id)
    editable = driver_rates_allowed(driver, company)
    return {
        "id": str(driver.id),
        "name": driver.name,
        "email": driver.email,
        "phone": driver.phone,
        "vehicle_type": driver.vehicle_type,
        "vehicle_category": normalize_category(driver.vehicle_category),
        "vehicle_number": driver.vehicle_number,
        "company_id": driver.company_id,
        "company_name": company.name if company else None,
        "approval_status": driver.approval_status,
        "is_active": driver.is_active,
        "rating": driver.rating,
        "is_available": driver.is_available,
        "wallet_balance": driver.wallet_balance,
        "commission_type": driver.commission_type,
        "commission_value": driver.commission_value,
        "rates_editable": editable,
        "last_lat": driver.last_lat,
        "last_lng": driver.last_lng,
        "last_location_at": driver.last_location_at,
        "profile_picture_url": driver.profile_picture_url,
    }

@router.get("/me/rates")
async def get_me_rates(driver: Driver = Depends(get_current_driver)):
    return await _rates_payload(driver)

@router.patch("/me/rates")
async def update_me_rates(data: DriverRatesBody, driver: Driver = Depends(get_current_driver)):
    company = await get_company(driver.company_id)
    if not driver_rates_allowed(driver, company):
        raise HTTPException(
            status_code=403,
            detail="Your company manages rates for this account",
        )
    _apply_rate_update(driver, data)
    await driver.save()
    return {"message": "Rates updated", "driver_id": str(driver.id)}

@router.get("/{driver_id}/rates")
async def get_driver_rates(driver_id: str, driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    return await _rates_payload(driver)

@router.patch("/{driver_id}/rates")
async def update_driver_rates(driver_id: str, data: DriverRatesBody, driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    company = await get_company(driver.company_id)
    if not driver_rates_allowed(driver, company):
        raise HTTPException(
            status_code=403,
            detail="Your company manages rates for this account",
        )
    _apply_rate_update(driver, data)
    await driver.save()
    return {"message": "Rates updated", "driver_id": driver_id}

@router.get("/")
async def list_drivers(is_available: Optional[bool] = Query(None)):
    conditions = []
    if is_available is not None:
        conditions.append(Driver.is_available == is_available)
    drivers = await Driver.find(*conditions).sort("-created_at").to_list()
    result = []
    for d in drivers:
        completed_rides = await Ride.find(Ride.driver.id == d.id, Ride.status == "completed").to_list()
        total_earnings = sum([r.final_fare for r in completed_rides])
        result.append({
            "id": str(d.id),
            "name": d.name,
            "email": d.email,
            "phone": d.phone,
            "vehicle_type": d.vehicle_type,
            "vehicle_category": d.vehicle_category,
            "vehicle_number": d.vehicle_number,
            "profile_picture_url": d.profile_picture_url,
            "rating": d.rating,
            "is_available": d.is_available,
            "total_rides": len(completed_rides),
            "total_earnings": total_earnings,
            "wallet_balance": d.wallet_balance,
            "last_lat": d.last_lat,
            "last_lng": d.last_lng,
            "last_location_at": d.last_location_at,
        })
    return result


@router.get("/nearby")
async def nearby_drivers(
    pickup_lat: float = Query(...),
    pickup_lng: float = Query(...),
    drop_lat: float = Query(...),
    drop_lng: float = Query(...),
    ride_type: str = Query("local"),
    vehicle_category: str = Query("sedan"),
    _customer=Depends(get_current_customer),
):
    if ride_type not in ("local", "city_to_city"):
        raise HTTPException(status_code=400, detail="Invalid ride type")
    category = normalize_category(vehicle_category)
    route = await route_between(pickup_lat, pickup_lng, drop_lat, drop_lng)
    busy_rides = await Ride.find(
        {"status": {"$in": list(ACTIVE_STATUSES)}, "driver": {"$ne": None}},
        fetch_links=True,
    ).to_list()
    busy = {
        str(ride.driver.id)
        for ride in busy_rides
        if getattr(ride.driver, "id", None) is not None
    }
    drivers = await Driver.find(
        Driver.is_available == True,
        Driver.is_active == True,
        Driver.approval_status == "approved",
        Driver.vehicle_category == category,
    ).to_list()
    result = []
    for driver in drivers:
        driver_id = str(driver.id)
        if driver_id in busy:
            continue
        if driver.last_lat is None or driver.last_lng is None:
            continue
        distance = haversine_km(
            pickup_lat, pickup_lng, driver.last_lat, driver.last_lng
        )
        if distance > 30:
            continue
        company = await get_company(driver.company_id)
        if not driver_rates_complete(driver, company):
            continue
        breakdown = fare_for(
            driver,
            company,
            route["distance_km"],
            route["duration_min"],
            ride_type,
            category,
        )
        result.append(
            {
                "id": driver_id,
                "name": driver.name,
                "rating": driver.rating,
                "total_rides": driver.total_rides,
                "vehicle_type": driver.vehicle_type,
                "vehicle_category": category,
                "vehicle_number": driver.vehicle_number,
                "company_id": driver.company_id,
                "company_name": company.name if company else None,
                "profile_picture_url": driver.profile_picture_url,
                "distance_km": round(distance, 2),
                "eta_minutes": max(1, round(distance / 22 * 60)),
                "last_lat": driver.last_lat,
                "last_lng": driver.last_lng,
                "estimated_fare": breakdown["total_fare"],
                "fare_breakdown": breakdown,
            }
        )
    result.sort(key=lambda item: (item["distance_km"], -item["rating"]))
    return {
        "pickup_lat": pickup_lat,
        "pickup_lng": pickup_lng,
        "drop_lat": drop_lat,
        "drop_lng": drop_lng,
        "ride_type": ride_type,
        "vehicle_category": category,
        "distance_km": route["distance_km"],
        "duration_minutes": route["duration_min"],
        "provider": route["provider"],
        "available_count": len(result),
        "drivers": result[:20],
    }


@router.get("/{driver_id}/wallet")
async def driver_wallet(driver_id: str):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    return await wallet_summary("driver", driver_id, driver.wallet_balance)

@router.get("/{driver_id}/rides")
async def driver_rides(driver_id: str, status_filter: Optional[str] = Query(None), driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    conditions = [Ride.driver.id == PydanticObjectId(driver_id)]
    if status_filter:
        conditions.append(Ride.status == status_filter)
    rides = await Ride.find(*conditions, fetch_links=True).sort("-created_at").to_list()
    return [{
        "id": str(r.id),
        "customer_name": r.customer.name if r.customer else "Unknown",
        "customer_avatar": r.customer.profile_picture_url if r.customer else None,
        "driver_avatar": driver.profile_picture_url,
        "pickup_location": r.pickup_location,
        "drop_location": r.drop_location,
        "pickup_title": r.pickup_title,
        "drop_title": r.drop_title,
        "pickup_lat": r.pickup_lat,
        "pickup_lng": r.pickup_lng,
        "drop_lat": r.drop_lat,
        "drop_lng": r.drop_lng,
        "ride_type": r.ride_type,
        "vehicle_category": r.vehicle_category,
        "company_id": r.company_id,
        "status": r.status,
        "final_fare": r.final_fare,
        "estimated_fare": r.estimated_fare,
        "driver_earning": r.driver_earning,
        "commission_amount": r.commission_amount,
        "commission_type": r.commission_type,
        "commission_value": r.commission_value,
        "offered_fare": r.offered_fare,
        "is_paid": r.is_paid,
        "payment_method": r.payment_method,
        "distance_km": r.distance_km,
        "duration_minutes": r.duration_minutes,
        "driver_rating": r.driver_rating,
        "customer_rating": r.customer_rating,
        "driver_review": r.driver_review,
        "customer_review": r.customer_review,
        "ride_pin": r.ride_pin,
        "pin_verified": r.pin_verified,
        "cancelled_by": r.cancelled_by,
        "cancellation_reason": r.cancellation_reason,
        "created_at": r.created_at,
        "completed_at": r.completed_at.isoformat() if r.completed_at else None,
    } for r in rides]

@router.patch("/{driver_id}/availability")
async def set_availability(driver_id: str, is_available: bool, driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
        driver.is_available = is_available
        await driver.save()
        return {"message": "Availability updated", "driver_id": driver_id, "is_available": is_available}
    except Exception:
        raise HTTPException(status_code=404, detail="Driver not found")

@router.post("/{driver_id}/location")
async def update_location(driver_id: str, data: DriverLocation, driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    try:
        # use the authenticated driver directly
        if driver is None:
            raise HTTPException(status_code=404, detail="Driver not found")
        now = datetime.utcnow()
        driver.last_lat = data.lat
        driver.last_lng = data.lng
        driver.last_location_at = now
        await driver.save()

        active = await Ride.find(
            Ride.driver.id == driver.id,
            {
                "status": {
                    "$in": [
                        RideStatus.ACCEPTED.value,
                        RideStatus.PICKED_UP.value,
                        RideStatus.IN_PROGRESS.value,
                    ]
                }
            },
            fetch_links=True,
        ).to_list()
        for ride in active:
            ride.driver_lat = data.lat
            ride.driver_lng = data.lng
            ride.driver_location_at = now
            ride.updated_at = now
            await ride.save()
            try:
                await manager.broadcast(
                    str(ride.id),
                    {"event": "ride_update", "data": await build_tracking(ride, driver)},
                )
            except Exception:
                pass
        return {
            "message": "Location updated",
            "driver_id": driver_id,
            "updated_rides": len(active),
        }
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(status_code=404, detail="Driver not found")
