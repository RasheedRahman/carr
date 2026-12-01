import secrets
from datetime import datetime, timedelta, timezone
from typing import Optional

from beanie import PydanticObjectId
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.security import OAuth2PasswordBearer
from jose import jwt
from pydantic import BaseModel, Field

from app.api.auth import get_current_customer, get_current_driver, oauth2_scheme
from app.config import settings
from app.models import (
    Admin,
    Customer,
    Driver,
    IncidentReport,
    IncidentStatus,
    PaymentMethod,
    Ride,
    RideStatus,
    VEHICLE_CATEGORIES,
)
from app.services.dispatch import ACTIVE_RIDE_STATUSES, dispatch_ride, discard_ride, reassign_expired
from app.services import livekit as live_stream
from app.services.offers import driver_active_ride, pending_offers
from app.services.pricing import (
    LOCAL_ONLY_CATEGORIES,
    calculate_commission,
    classify_ride_type,
    fare_for,
    get_company,
    get_system_config,
    normalize_category,
    resolve_commission,
)
from app.services.route_service import (
    fare_breakdown,
    fare_breakdown_for_driver,
    haversine_km,
    route_between,
    route_geometry,
    split_route_at,
)
from app.services.tracking import build_tracking
from app.services.wallet import (
    adjust_customer_wallet,
    adjust_driver_wallet,
    debit_customer_wallet,
    record_driver_commission_due,
    wallet_summary,
)
from app.services.ws_manager import manager

router = APIRouter(prefix="/rides", tags=["rides"])
optional_oauth = OAuth2PasswordBearer(tokenUrl="/auth/token", auto_error=False)


class RideCreate(BaseModel):
    pickup_location: str
    drop_location: str
    pickup_title: Optional[str] = None
    drop_title: Optional[str] = None
    pickup_lat: Optional[float] = None
    pickup_lng: Optional[float] = None
    drop_lat: Optional[float] = None
    drop_lng: Optional[float] = None
    ride_type: str = "auto"
    vehicle_category: str = "sedan"
    estimated_fare: float = 0.0
    distance_km: Optional[float] = None
    duration_minutes: Optional[int] = None
    payment_method: PaymentMethod = PaymentMethod.CASH
    notes: Optional[str] = None
    scheduled_for: Optional[datetime] = None
    promo_code: Optional[str] = None
    target_driver_id: Optional[str] = None
    offered_fare: Optional[float] = None
    auto_match: bool = False


class DriverActionBody(BaseModel):
    driver_id: Optional[str] = None


class RideUpdate(BaseModel):
    status: Optional[RideStatus] = None
    final_fare: Optional[float] = None
    is_paid: Optional[bool] = None
    notes: Optional[str] = None


class RidePinVerify(BaseModel):
    driver_id: str
    pin: str


class RatingCreate(BaseModel):
    rating: int = Field(ge=1, le=5)
    comment: Optional[str] = None


class DriverRatingCreate(BaseModel):
    driver_id: str
    rating: int = Field(ge=1, le=5)
    comment: Optional[str] = None


class IncidentCreate(BaseModel):
    type: str = "sos"
    description: Optional[str] = None
    lat: Optional[float] = None
    lng: Optional[float] = None


class DriverIncidentCreate(IncidentCreate):
    driver_id: str


class AccidentReport(BaseModel):
    """Crash telemetry captured by the rider's phone."""

    lat: Optional[float] = None
    lng: Optional[float] = None
    speed_before_kmh: Optional[float] = None
    speed_after_kmh: Optional[float] = None
    impact_g: Optional[float] = None
    description: Optional[str] = None


def _naive_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value
    return value.astimezone(timezone.utc).replace(tzinfo=None)


def _decode_optional(token: Optional[str]) -> Optional[dict]:
    if not token:
        return None
    try:
        return jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except Exception:
        return None


async def _customer_of(ride: Ride) -> Optional[Customer]:
    if ride.customer is None:
        return None
    if getattr(ride.customer, "name", None):
        return ride.customer
    try:
        return await ride.customer.fetch()
    except Exception:
        return None


async def _driver_of(ride: Ride) -> Optional[Driver]:
    if ride.driver is None:
        return None
    if getattr(ride.driver, "name", None):
        return ride.driver
    try:
        return await ride.driver.fetch()
    except Exception:
        return None


def _breakdown_for(ride: Ride) -> dict:
    if ride.base_fare or ride.distance_fare or ride.time_fare:
        total = ride.final_fare if ride.final_fare > 0 else ride.estimated_fare
        subtotal = ride.base_fare + ride.distance_fare + ride.time_fare
        return {
            "base_fare": ride.base_fare,
            "distance_fare": ride.distance_fare,
            "time_fare": ride.time_fare,
            "surge_multiplier": ride.surge_multiplier,
            "taxes": ride.taxes,
            "subtotal": round(subtotal * ride.surge_multiplier, 2),
            "total_fare": total,
            "currency": "INR",
            "ride_type": ride.ride_type,
            "vehicle_category": ride.vehicle_category,
            "rate_source": ride.rate_source,
        }
    payload = fare_breakdown(
        ride.distance_km or 0.0,
        ride.duration_minutes or 0.0,
        ride.ride_type,
        ride.surge_multiplier or 1.0,
        vehicle_category=ride.vehicle_category,
    )
    if ride.estimated_fare > 0:
        payload["total_fare"] = ride.estimated_fare
    return payload


def _serialize_ride(ride: Ride, pickup_distance_km: Optional[float] = None) -> dict:
    driver = ride.driver if getattr(ride.driver, "name", None) else None
    customer = ride.customer if getattr(ride.customer, "name", None) else None
    return {
        "id": str(ride.id),
        "customer_id": str(customer.id) if customer else None,
        "customer_name": customer.name if customer else "Unknown",
        "customer_phone": customer.phone if customer else "",
        "driver_id": str(driver.id) if driver else None,
        "driver_name": driver.name if driver else None,
        "driver_phone": driver.phone if driver else None,
        "driver_vehicle_number": driver.vehicle_number if driver else None,
        "driver_avatar": driver.profile_picture_url if driver else None,
        "customer_avatar": customer.profile_picture_url if customer else None,
        "driver_rating": driver.rating if driver else None,
        "pickup_location": ride.pickup_location,
        "drop_location": ride.drop_location,
        "pickup_title": ride.pickup_title,
        "drop_title": ride.drop_title,
        "pickup_lat": ride.pickup_lat,
        "pickup_lng": ride.pickup_lng,
        "drop_lat": ride.drop_lat,
        "drop_lng": ride.drop_lng,
        "driver_lat": ride.driver_lat,
        "driver_lng": ride.driver_lng,
        "ride_type": ride.ride_type,
        "vehicle_category": ride.vehicle_category,
        "company_id": ride.company_id,
        "source": ride.source,
        "assignment_type": ride.assignment_type,
        "rate_source": ride.rate_source,
        "rate_snapshot": ride.rate_snapshot,
        "commission_type": ride.commission_type,
        "commission_value": ride.commission_value,
        "commission_base": ride.commission_base,
        "commission_amount": ride.commission_amount,
        "commission_source": ride.commission_source,
        "driver_earning": ride.driver_earning,
        "distance_km": ride.distance_km,
        "duration_minutes": ride.duration_minutes,
        "status": ride.status,
        "estimated_fare": ride.estimated_fare,
        "final_fare": ride.final_fare,
        "fare_breakdown": _breakdown_for(ride),
        "payment_method": ride.payment_method,
        "is_paid": ride.is_paid,
        "awaiting_payment": ride.awaiting_payment,
        "pin_verified": ride.pin_verified,
        "scheduled_for": ride.scheduled_for,
        "accepted_at": ride.accepted_at,
        "cancellation_fee": ride.cancellation_fee,
        "cancellation_fee_paid": ride.cancellation_fee_paid,
        "cancelled_by": ride.cancelled_by,
        "cancellation_reason": ride.cancellation_reason,
        "driver_rating_given": ride.driver_rating,
        "driver_review": ride.driver_review,
        "customer_rating_given": ride.customer_rating,
        "customer_review": ride.customer_review,
        "dispatch_expires_at": ride.dispatch_expires_at,
        "target_driver_id": ride.target_driver_id,
        "offered_fare": ride.offered_fare,
        "fare_status": ride.fare_status,
        "created_at": ride.created_at,
        "completed_at": ride.completed_at,
        "pickup_distance_km": pickup_distance_km,
    }


async def _require_ride(ride_id: str, fetch_links: bool = False) -> Ride:
    try:
        ride = await Ride.get(PydanticObjectId(ride_id), fetch_links=fetch_links)
    except Exception:
        ride = None
    if ride is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    return ride


async def _ensure_customer_owns(ride: Ride, customer: Customer) -> None:
    customer_of_ride = await _customer_of(ride)
    if customer_of_ride is None or str(customer_of_ride.id) != str(customer.id):
        raise HTTPException(status_code=403, detail="Not your ride")


async def _broadcast_ride_update(ride: Ride) -> None:
    try:
        await manager.broadcast(
            str(ride.id),
            {"event": "ride_update", "data": await build_tracking(ride)},
        )
    except Exception:
        pass


def _stream_is_live(ride: Ride) -> bool:
    return (
        ride.stream_started_at is not None
        and ride.stream_ended_at is None
        and ride.status in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS)
    )


async def _close_stream(ride: Ride) -> None:
    if ride.stream_started_at is None or ride.stream_ended_at is not None:
        return
    ride.stream_ended_at = datetime.utcnow()
    ride.updated_at = datetime.utcnow()
    await ride.save()
    await live_stream.delete_room(str(ride.id))
    try:
        await manager.broadcast(
            str(ride.id),
            {"event": "ride_update", "data": await build_tracking(ride)},
        )
    except Exception:
        pass


def _check_offer_driver(ride: Ride, driver: Driver) -> None:
    driver_id = str(driver.id)
    if driver_id not in (ride.dispatch_driver_ids or []):
        raise HTTPException(status_code=409, detail="Ride is not offered to this driver")


@router.post("/")
async def create_ride(data: RideCreate, customer: Customer = Depends(get_current_customer)):
    category = normalize_category(data.vehicle_category)
    if data.vehicle_category not in VEHICLE_CATEGORIES:
        raise HTTPException(status_code=400, detail="Invalid vehicle category")
    if data.ride_type not in ("auto", "local", "city_to_city"):
        raise HTTPException(status_code=400, detail="Invalid ride type")

    now = datetime.utcnow()
    scheduled_for = _naive_utc(data.scheduled_for) if data.scheduled_for else None
    if scheduled_for is not None and scheduled_for < now + timedelta(minutes=15):
        raise HTTPException(
            status_code=400,
            detail="Scheduled rides must be at least 15 minutes ahead",
        )

    target_driver = None
    requested_fare = None
    if data.target_driver_id:
        if scheduled_for is not None:
            raise HTTPException(
                status_code=400,
                detail="Scheduled rides use auto-match, not a specific driver",
            )
        try:
            target_driver = await Driver.get(PydanticObjectId(data.target_driver_id))
        except Exception:
            target_driver = None
        if target_driver is None:
            raise HTTPException(status_code=404, detail="Driver not found")
        if normalize_category(target_driver.vehicle_category) != category:
            raise HTTPException(
                status_code=409,
                detail="Driver does not serve this vehicle category",
            )
        if not target_driver.is_available:
            raise HTTPException(status_code=409, detail="Driver is offline")
        busy = await driver_active_ride(target_driver.id)
        if busy is not None:
            raise HTTPException(status_code=409, detail="Driver is on another ride")
        if data.offered_fare is not None and data.offered_fare <= 0:
            raise HTTPException(status_code=400, detail="Invalid offered fare")

    distance = data.distance_km
    duration = data.duration_minutes
    if (
        (distance is None or duration is None)
        and data.pickup_lat is not None
        and data.pickup_lng is not None
        and data.drop_lat is not None
        and data.drop_lng is not None
    ):
        route = await route_between(
            data.pickup_lat, data.pickup_lng, data.drop_lat, data.drop_lng
        )
        distance = route["distance_km"]
        duration = route["duration_min"]
    distance = float(distance or 0)
    duration = int(duration or 0)

    config = await get_system_config()
    threshold = float(config.city_distance_threshold_km or 25.0)
    ride_type, auto_classified = await classify_ride_type(
        data.ride_type, distance, category
    )
    local_only = category in LOCAL_ONLY_CATEGORIES
    if (
        not local_only
        and ride_type == "local"
        and threshold > 0
        and distance > threshold
    ):
        raise HTTPException(
            status_code=400,
            detail=f"Trips over {threshold:.0f} km must be booked as City to City",
        )

    target_company = None
    if target_driver is not None:
        target_company = await get_company(target_driver.company_id)
        breakdown = fare_for(
            target_driver,
            target_company,
            distance,
            duration,
            ride_type,
            category,
        )
        if data.offered_fare is not None:
            requested_fare = round(float(data.offered_fare), 2)
            floor = round(breakdown["total_fare"] * 0.5, 2)
            ceiling = round(breakdown["total_fare"] * 2.0, 2)
            if requested_fare < floor or requested_fare > ceiling:
                raise HTTPException(
                    status_code=400,
                    detail=(
                        f"Offer must be between ₹{floor:.0f} and ₹{ceiling:.0f}"
                    ),
                )
            breakdown["total_fare"] = requested_fare
    else:
        breakdown = fare_for(
            None, None, distance, duration, ride_type, category
        )
    discount = 0.0
    if data.promo_code:
        from app.models import PromoCode
        promo = await PromoCode.find_one(PromoCode.code == data.promo_code.upper(), PromoCode.active == True)
        if promo is None or (promo.expires_at and promo.expires_at < datetime.utcnow()):
            raise HTTPException(status_code=400, detail="Invalid or expired promo code")
        # usage tracking skipped for local demo
        subtotal = breakdown["total_fare"]
        if promo.type == "percent":
            discount = min(subtotal * promo.value / 100, promo.max_discount or subtotal)
        else:
            discount = min(promo.value, promo.max_discount or subtotal)
        if discount > 0 and breakdown["total_fare"] >= promo.min_fare:
            breakdown["total_fare"] = round(breakdown["total_fare"] - discount, 2)
            breakdown["subtotal"] = round(breakdown.get("subtotal", breakdown["total_fare"]) - discount, 2)

    commission_base = round(max(0.0, breakdown["total_fare"] - breakdown["taxes"]), 2)
    ride = Ride(
        customer=customer,
        pickup_location=data.pickup_location,
        drop_location=data.drop_location,
        pickup_title=data.pickup_title,
        drop_title=data.drop_title,
        pickup_lat=data.pickup_lat,
        pickup_lng=data.pickup_lng,
        drop_lat=data.drop_lat,
        drop_lng=data.drop_lng,
        ride_type=ride_type,
        vehicle_category=category,
        company_id=target_driver.company_id if target_driver else None,
        source="carr_app",
        assignment_type="auto",
        rate_source=breakdown.get("rate_source"),
        rate_snapshot=breakdown.get("rate_snapshot"),
        commission_base=commission_base,
        driver_earning=breakdown["total_fare"],
        estimated_fare=breakdown["total_fare"],
        base_fare=breakdown["base_fare"],
        distance_fare=breakdown["distance_fare"],
        time_fare=breakdown["time_fare"],
        surge_multiplier=breakdown["surge_multiplier"],
        taxes=breakdown["taxes"],
        distance_km=distance,
        duration_minutes=duration,
        payment_method=data.payment_method,
        notes=data.notes,
        scheduled_for=scheduled_for,
        status=RideStatus.SCHEDULED if scheduled_for else RideStatus.PENDING,
        target_driver_id=str(target_driver.id) if target_driver else None,
        offered_fare=requested_fare,
        auto_match=data.auto_match and target_driver is not None,
        fare_status="offered" if target_driver else None,
    )
    await ride.insert()
    if ride.status == RideStatus.PENDING:
        await dispatch_ride(ride)
    return {
        "message": "Ride booked",
        "ride_id": str(ride.id),
        "status": ride.status,
        "pickup_location": ride.pickup_location,
        "drop_location": ride.drop_location,
        "pickup_title": ride.pickup_title,
        "drop_title": ride.drop_title,
        "ride_type": ride.ride_type,
        "vehicle_category": ride.vehicle_category,
        "auto_classified": auto_classified,
        "estimated_fare": ride.estimated_fare,
        "fare_breakdown": breakdown,
        "scheduled_for": ride.scheduled_for,
        "dispatch_expires_at": ride.dispatch_expires_at,
        "target_driver_id": ride.target_driver_id,
        "offered_fare": ride.offered_fare,
        "fare_status": ride.fare_status,
    }


@router.get("/my-rides")
async def my_rides(
    customer: Customer = Depends(get_current_customer),
    status_filter: Optional[str] = Query(None),
    ride_type: Optional[str] = Query(None),
):
    conditions = [Ride.customer.id == customer.id]
    if status_filter:
        conditions.append(Ride.status == status_filter)
    if ride_type:
        conditions.append(Ride.ride_type == ride_type)
    rides = await Ride.find(*conditions, fetch_links=True).sort("-created_at").to_list()
    return [
        {
            "id": str(r.id),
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
            "status": r.status,
            "estimated_fare": r.estimated_fare,
            "final_fare": r.final_fare,
            "driver_earning": r.driver_earning,
            "fare_breakdown": _breakdown_for(r),
            "is_paid": r.is_paid,
            "payment_method": r.payment_method,
            "driver": {
                "id": str(r.driver.id),
                "name": r.driver.name,
                "vehicle_type": r.driver.vehicle_type,
                "vehicle_number": r.driver.vehicle_number,
                "rating": r.driver.rating,
                "profile_picture_url": r.driver.profile_picture_url,
            }
            if getattr(r.driver, "name", None)
            else None,
            "ride_pin": r.ride_pin
            if r.status in (
                RideStatus.ACCEPTED.value,
                RideStatus.PICKED_UP.value,
                RideStatus.IN_PROGRESS.value,
            )
            and not r.pin_verified
            else None,
            "pin_verified": r.pin_verified,
            "driver_rating_given": r.driver_rating,
            "customer_rating_given": r.customer_rating,
            "driver_review": r.driver_review,
            "customer_review": r.customer_review,
            "driver_comment": r.driver_review,
            "customer_heading": r.customer_review,
            "distance_km": r.distance_km,
            "duration_minutes": r.duration_minutes,
            "cancellation_fee": r.cancellation_fee,
            "scheduled_for": r.scheduled_for,
            "created_at": r.created_at,
            "completed_at": r.completed_at,
        }
        for r in rides
    ]


@router.get("/")
async def list_rides(
    status_filter: Optional[str] = Query(None),
    ride_type: Optional[str] = Query(None),
    customer_id: Optional[str] = Query(None),
    driver_id: Optional[str] = Query(None),
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
):
    conditions = []
    if status_filter:
        conditions.append(Ride.status == status_filter)
    if ride_type:
        conditions.append(Ride.ride_type == ride_type)
    if customer_id:
        conditions.append(Ride.customer.id == PydanticObjectId(customer_id))
    if driver_id:
        conditions.append(Ride.driver.id == PydanticObjectId(driver_id))
    if from_date:
        conditions.append(Ride.created_at >= datetime.fromisoformat(from_date))
    if to_date:
        conditions.append(Ride.created_at <= datetime.fromisoformat(to_date))
    rides = await Ride.find(*conditions, fetch_links=True).sort("-created_at").to_list()
    return [_serialize_ride(r) for r in rides]


@router.get("/pending")
async def pending_rides(driver_id: str = Query(...)):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    return await pending_offers(driver)


@router.get("/estimate")
async def estimate_ride(
    pickup_lat: float,
    pickup_lng: float,
    drop_lat: float,
    drop_lng: float,
    ride_type: str = "auto",
    vehicle_category: str = "sedan",
    customer: Customer = Depends(get_current_customer),
):
    if ride_type not in ("auto", "local", "city_to_city"):
        raise HTTPException(status_code=400, detail="Invalid ride type")
    if vehicle_category not in VEHICLE_CATEGORIES:
        raise HTTPException(status_code=400, detail="Invalid vehicle category")
    route = await route_between(pickup_lat, pickup_lng, drop_lat, drop_lng)
    category = normalize_category(vehicle_category)
    config = await get_system_config()
    threshold = float(config.city_distance_threshold_km or 25.0)
    classified, auto_classified = await classify_ride_type(
        ride_type, route["distance_km"], category
    )
    if (
        category not in LOCAL_ONLY_CATEGORIES
        and classified == "local"
        and route["distance_km"] > threshold
    ):
        raise HTTPException(
            status_code=400,
            detail=f"Trips over {threshold:.0f} km must be booked as City to City",
        )
    breakdown = fare_for(
        None,
        None,
        route["distance_km"],
        route["duration_min"],
        classified,
        vehicle_category,
    )
    return {
        "distance_km": route["distance_km"],
        "duration_minutes": route["duration_min"],
        "ride_type": classified,
        "vehicle_category": vehicle_category,
        "auto_classified": auto_classified,
        "city_distance_threshold_km": threshold,
        "estimated_fare": breakdown["total_fare"],
        "fare_breakdown": breakdown,
        "provider": route["provider"],
    }


@router.get("/shared/{token}")
async def shared_ride(token: str):
    ride = await Ride.find_one(Ride.share_token == token, fetch_links=True)
    if ride is None or ride.share_token_expires_at is None:
        raise HTTPException(status_code=404, detail="Share link not found")
    if ride.share_token_expires_at < datetime.utcnow():
        raise HTTPException(status_code=410, detail="Share link expired")
    data = await build_tracking(ride)
    data.pop("ride_pin", None)
    if data.get("driver"):
        data["driver"].pop("phone", None)
    data["shared"] = True
    data["scheduled_for"] = ride.scheduled_for
    data["cancellation_fee"] = ride.cancellation_fee
    return data


@router.get("/shared/{token}/stream")
async def shared_ride_stream(token: str):
    if not live_stream.is_enabled():
        raise HTTPException(status_code=503, detail="Live video is not configured")
    ride = await Ride.find_one(Ride.share_token == token, fetch_links=True)
    if ride is None or ride.share_token_expires_at is None:
        raise HTTPException(status_code=404, detail="Share link not found")
    if ride.share_token_expires_at < datetime.utcnow():
        raise HTTPException(status_code=410, detail="Share link expired")
    if not _stream_is_live(ride):
        raise HTTPException(status_code=409, detail="Driver camera is not live")
    viewer = live_stream.viewer_token(
        str(ride.id), f"guest-{token[:12]}", "Shared viewer"
    )
    return _stream_response(ride, viewer)


@router.get("/shared/{token}/route")
async def shared_ride_route(token: str):
    ride = await Ride.find_one(Ride.share_token == token, fetch_links=True)
    if ride is None or ride.share_token_expires_at is None:
        raise HTTPException(status_code=404, detail="Share link not found")
    if ride.share_token_expires_at < datetime.utcnow():
        raise HTTPException(status_code=410, detail="Share link expired")

    driver = await _driver_of(ride)
    driver_lat = getattr(driver, "last_lat", None) if driver else None
    if driver_lat is None:
        driver_lat = ride.driver_lat
    driver_lng = getattr(driver, "last_lng", None) if driver else None
    if driver_lng is None:
        driver_lng = ride.driver_lng

    points: list[list[float]] = []
    travelled: list[list[float]] = []
    approach: list[list[float]] = []
    provider = None

    if (
        ride.pickup_lat is not None
        and ride.pickup_lng is not None
        and ride.drop_lat is not None
        and ride.drop_lng is not None
    ):
        geometry = await route_geometry(
            ride.pickup_lat, ride.pickup_lng, ride.drop_lat, ride.drop_lng
        )
        provider = geometry["provider"]
        full = geometry["points"]
        if ride.status == RideStatus.COMPLETED:
            travelled = full
        elif (
            ride.status in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS)
            and driver_lat is not None
            and driver_lng is not None
        ):
            travelled, points = split_route_at(full, driver_lat, driver_lng)
        else:
            points = full
        if (
            ride.status == RideStatus.ACCEPTED
            and driver_lat is not None
            and driver_lng is not None
        ):
            approach_geometry = await route_geometry(
                driver_lat, driver_lng, ride.pickup_lat, ride.pickup_lng
            )
            approach = approach_geometry["points"]

    return {
        "ride_id": str(ride.id),
        "status": ride.status,
        "points": points,
        "travelled": travelled,
        "approach": approach,
        "provider": provider,
        "driver_lat": driver_lat,
        "driver_lng": driver_lng,
    }


@router.get("/{ride_id}/tracking")
async def ride_tracking(ride_id: str, token: str = Depends(oauth2_scheme)):
    payload = _decode_optional(token)
    if payload is None:
        raise HTTPException(status_code=401, detail="Invalid token")
    ride = await _require_ride(ride_id, fetch_links=True)
    role = payload.get("type")
    if role == "customer":
        customer = await _customer_of(ride)
        if customer is None or str(customer.id) != str(payload.get("id")):
            raise HTTPException(status_code=403, detail="Not your ride")
    elif role != "admin":
        raise HTTPException(status_code=403, detail="Not allowed")
    return await build_tracking(ride)


@router.get("/{ride_id}/route")
async def ride_route(ride_id: str, token: str = Depends(oauth2_scheme)):
    payload = _decode_optional(token)
    if payload is None:
        raise HTTPException(status_code=401, detail="Invalid token")
    ride = await _require_ride(ride_id, fetch_links=True)
    role = payload.get("type")
    driver = await _driver_of(ride)
    if role == "customer":
        customer = await _customer_of(ride)
        if customer is None or str(customer.id) != str(payload.get("id")):
            raise HTTPException(status_code=403, detail="Not your ride")
    elif role == "driver":
        if driver is None or str(driver.id) != str(payload.get("id")):
            raise HTTPException(status_code=403, detail="Not your ride")
    elif role != "admin":
        raise HTTPException(status_code=403, detail="Not allowed")

    driver_lat = getattr(driver, "last_lat", None)
    if driver_lat is None:
        driver_lat = ride.driver_lat
    driver_lng = getattr(driver, "last_lng", None)
    if driver_lng is None:
        driver_lng = ride.driver_lng
    points: list[list[float]] = []
    travelled: list[list[float]] = []
    approach: list[list[float]] = []
    provider = None

    if (
        ride.pickup_lat is not None
        and ride.pickup_lng is not None
        and ride.drop_lat is not None
        and ride.drop_lng is not None
    ):
        geometry = await route_geometry(
            ride.pickup_lat, ride.pickup_lng, ride.drop_lat, ride.drop_lng
        )
        provider = geometry["provider"]
        full = geometry["points"]
        if ride.status == RideStatus.COMPLETED:
            travelled = full
        elif (
            ride.status in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS)
            and driver_lat is not None
            and driver_lng is not None
        ):
            travelled, points = split_route_at(full, driver_lat, driver_lng)
        else:
            points = full
        if (
            ride.status == RideStatus.ACCEPTED
            and driver_lat is not None
            and driver_lng is not None
        ):
            geometry = await route_geometry(
                driver_lat,
                driver_lng,
                ride.pickup_lat,
                ride.pickup_lng,
            )
            approach = geometry["points"]

    return {
        "ride_id": ride_id,
        "status": ride.status,
        "points": points,
        "travelled": travelled,
        "approach": approach,
        "provider": provider,
        "driver_lat": driver_lat,
        "driver_lng": driver_lng,
    }



@router.get("/{ride_id}")
async def get_ride(ride_id: str):
    ride = await _require_ride(ride_id, fetch_links=True)
    return _serialize_ride(ride)


@router.patch("/{ride_id}/status")
async def update_ride_status(ride_id: str, data: RideUpdate):
    ride = await _require_ride(ride_id, fetch_links=True)
    if data.status is not None:
        ride.status = data.status
    if data.final_fare is not None:
        ride.final_fare = data.final_fare
    if data.is_paid is not None:
        ride.is_paid = data.is_paid
    if data.notes is not None:
        ride.notes = data.notes
    ride.updated_at = datetime.utcnow()
    if ride.status == RideStatus.COMPLETED and ride.completed_at is None:
        ride.completed_at = datetime.utcnow()
    await ride.save()
    try:
        await manager.broadcast(
            ride_id, {"event": "ride_update", "data": await build_tracking(ride)}
        )
    except Exception:
        pass
    return {"message": "Ride updated", "ride_id": ride_id, "status": ride.status}


@router.patch("/{ride_id}/accept")
async def accept_ride(ride_id: str, driver_id: str = Query(...), driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your profile")
    ride = await _require_ride(ride_id, fetch_links=True)
    if ride.status != RideStatus.PENDING:
        raise HTTPException(status_code=409, detail="Ride is no longer available")
    if not driver.is_available:
        raise HTTPException(status_code=409, detail="Go online to accept rides")
    if normalize_category(driver.vehicle_category) != normalize_category(
        ride.vehicle_category
    ):
        raise HTTPException(
            status_code=409, detail="This ride is for a different vehicle category"
        )
    # driver already verified by dependency
    active = await Ride.find(
        {"status": {"$in": list(ACTIVE_RIDE_STATUSES)}, "driver": {"$ne": None}},
        fetch_links=True,
    ).to_list()
    if any(
        getattr(r.driver, "id", None) is not None
        and str(r.driver.id) == str(driver.id)
        for r in active
    ):
        raise HTTPException(status_code=409, detail="Complete your active ride first")

    now = datetime.utcnow()
    if ride.dispatch_expires_at is not None and ride.dispatch_expires_at < now:
        await reassign_expired(ride)
        raise HTTPException(status_code=409, detail="Ride offer expired")
    _check_offer_driver(ride, driver)

    other_drivers = [
        offered for offered in (ride.dispatch_driver_ids or []) if offered != driver_id
    ]
    ride.driver = driver
    if driver.last_lat is not None and driver.last_lng is not None:
        ride.driver_lat = driver.last_lat
        ride.driver_lng = driver.last_lng
        ride.driver_location_at = driver.last_location_at or now
    ride.ride_pin = f"{secrets.randbelow(9000) + 1000}"
    ride.status = RideStatus.ACCEPTED
    ride.accepted_at = now
    ride.dispatch_driver_ids = []
    ride.dispatch_expires_at = None
    ride.fare_status = "accepted"
    ride.updated_at = now
    await ride.save()
    try:
        await manager.broadcast(
            ride_id, {"event": "ride_update", "data": await build_tracking(ride)}
        )
        await manager.broadcast_drivers(
            other_drivers, {"event": "ride_taken", "data": {"ride_id": ride_id}}
        )
        assigned = await build_tracking(ride, driver)
        assigned.pop("ride_pin", None)
        await manager.send_driver(
            driver_id,
            {"event": "ride_assigned", "data": assigned},
        )
    except Exception:
        pass
    return {
        "message": "Ride accepted",
        "ride_id": ride_id,
        "status": ride.status,
        "pin_required": True,
        "estimated_fare": ride.estimated_fare,
    }


@router.post("/{ride_id}/decline")
async def decline_ride(
    ride_id: str,
    data: DriverActionBody,
    driver: Driver = Depends(get_current_driver),
):
    if data.driver_id and data.driver_id != str(driver.id):
        raise HTTPException(status_code=403, detail="Not your profile")
    ride = await _require_ride(ride_id, fetch_links=True)
    if ride.status != RideStatus.PENDING:
        raise HTTPException(status_code=409, detail="Ride is no longer available")
    _check_offer_driver(ride, driver)
    driver_id = str(driver.id)
    now = datetime.utcnow()

    if ride.target_driver_id == driver_id:
        if ride.auto_match:
            ride.declined_driver_ids = list(
                dict.fromkeys(list(ride.declined_driver_ids or []) + [driver_id])
            )
            ride.target_driver_id = None
            ride.dispatch_driver_ids = []
            ride.dispatch_expires_at = None
            ride.dispatch_wave = 0
            ride.fare_status = None
            ride.updated_at = now
            await ride.save()
            await dispatch_ride(ride)
            return {"message": "Ride declined", "ride_id": ride_id, "status": ride.status}
        # Direct booking declined before acceptance: remove the booking
        # instead of recording a cancelled ride.
        await discard_ride(ride, "Driver declined the ride")
        return {"message": "Ride declined", "ride_id": ride_id, "status": "cancelled"}

    ride.declined_driver_ids = list(
        dict.fromkeys(list(ride.declined_driver_ids or []) + [driver_id])
    )
    ride.dispatch_driver_ids = [
        offered for offered in (ride.dispatch_driver_ids or []) if offered != driver_id
    ]
    ride.updated_at = now
    await ride.save()
    return {"message": "Offer declined", "ride_id": ride_id, "status": ride.status}


PICKUP_START_RADIUS_M = float(getattr(settings, "PICKUP_START_RADIUS_M", 200.0) or 0.0)
PICKUP_START_MAX_LOCATION_AGE = int(getattr(settings, "PICKUP_START_MAX_LOCATION_AGE", 900) or 0)


@router.post("/{ride_id}/verify-pin")
async def verify_ride_pin(ride_id: str, data: RidePinVerify, driver: Driver = Depends(get_current_driver)):
    if str(driver.id) != data.driver_id:
        raise HTTPException(status_code=403, detail="Not your ride")
    ride = await _require_ride(ride_id, fetch_links=True)
    driver = await _driver_of(ride)
    if driver is None or str(driver.id) != data.driver_id:
        raise HTTPException(status_code=403, detail="Not your ride")
    if ride.status not in (RideStatus.ACCEPTED, RideStatus.PICKED_UP):
        raise HTTPException(status_code=409, detail="Ride cannot be started now")
    if ride.pin_verified:
        return {"message": "PIN already verified", "status": ride.status}
    if not ride.ride_pin or data.pin.strip() != ride.ride_pin:
        raise HTTPException(status_code=400, detail="Incorrect ride PIN")
    now = datetime.utcnow()
    if (
        PICKUP_START_RADIUS_M > 0
        and ride.pickup_lat is not None
        and ride.pickup_lng is not None
    ):
        if (
            driver is None
            or driver.last_lat is None
            or driver.last_lng is None
        ):
            raise HTTPException(
                status_code=409,
                detail="Turn on your location and try again",
            )
        dist_km = haversine_km(
            driver.last_lat, driver.last_lng, ride.pickup_lat, ride.pickup_lng
        )
        if dist_km * 1000 > PICKUP_START_RADIUS_M:
            raise HTTPException(
                status_code=409,
                detail=f"You are {dist_km:.1f} km from the pickup. Move within {PICKUP_START_RADIUS_M:.0f} m to start the ride.",
            )
        if (
            PICKUP_START_MAX_LOCATION_AGE > 0
            and driver.last_location_at is not None
        ):
            age = (now - driver.last_location_at).total_seconds()
            if age > PICKUP_START_MAX_LOCATION_AGE:
                raise HTTPException(
                    status_code=409,
                    detail="Your location is stale. Enable location and try again.",
                )

    ride.pin_verified = True
    ride.status = RideStatus.PICKED_UP
    ride.ride_time = now
    ride.updated_at = now
    await ride.save()
    tracking = await build_tracking(ride, driver)
    try:
        await manager.broadcast(ride_id, {"event": "ride_update", "data": tracking})
    except Exception:
        pass
    try:
        tracking.pop("ride_pin", None)
        await manager.send_driver(
            str(driver.id), {"event": "ride_update", "data": tracking}
        )
    except Exception:
        pass
    return {"message": "PIN verified", "status": ride.status}


def _stream_response(ride: Ride, token: str) -> dict:
    return {
        "enabled": True,
        "room": live_stream.room_name(str(ride.id)),
        "url": live_stream.stream_url(),
        "token": token,
        "expires_in": settings.LIVEKIT_TOKEN_TTL_SECONDS,
        "ride_id": str(ride.id),
    }


@router.post("/{ride_id}/stream/start")
async def start_ride_stream(
    ride_id: str, driver: Driver = Depends(get_current_driver)
):
    if not live_stream.is_enabled():
        raise HTTPException(status_code=503, detail="Live video is not configured")
    ride = await _require_ride(ride_id, fetch_links=True)
    assigned = await _driver_of(ride)
    if assigned is None or str(assigned.id) != str(driver.id):
        raise HTTPException(status_code=403, detail="Not your ride")
    if not ride.pin_verified or ride.status not in (
        RideStatus.PICKED_UP,
        RideStatus.IN_PROGRESS,
    ):
        raise HTTPException(
            status_code=409, detail="Start the ride before going live"
        )
    now = datetime.utcnow()
    ride.stream_started_at = ride.stream_started_at or now
    ride.stream_ended_at = None
    ride.updated_at = now
    await ride.save()
    try:
        await manager.broadcast(
            ride_id,
            {"event": "ride_update", "data": await build_tracking(ride, driver)},
        )
    except Exception:
        pass
    token = live_stream.publisher_token(
        str(ride.id), str(driver.id), driver.name or "Carr driver"
    )
    return _stream_response(ride, token)


@router.post("/{ride_id}/stream/stop")
async def stop_ride_stream(
    ride_id: str, driver: Driver = Depends(get_current_driver)
):
    ride = await _require_ride(ride_id, fetch_links=True)
    assigned = await _driver_of(ride)
    if assigned is None or str(assigned.id) != str(driver.id):
        raise HTTPException(status_code=403, detail="Not your ride")
    await _close_stream(ride)
    return {"message": "Live video stopped", "ride_id": ride_id}


@router.get("/{ride_id}/stream")
async def ride_stream(ride_id: str, token: str = Depends(oauth2_scheme)):
    if not live_stream.is_enabled():
        raise HTTPException(status_code=503, detail="Live video is not configured")
    payload = _decode_optional(token)
    if payload is None:
        raise HTTPException(status_code=401, detail="Invalid token")
    ride = await _require_ride(ride_id, fetch_links=True)
    role = payload.get("type")
    if role == "customer":
        customer = await _customer_of(ride)
        if customer is None or str(customer.id) != str(payload.get("id")):
            raise HTTPException(status_code=403, detail="Not your ride")
        identity = f"customer-{payload.get('id')}"
        name = customer.name or "Customer"
    elif role == "admin":
        identity = f"admin-{payload.get('id')}"
        name = payload.get("sub") or "Admin"
    else:
        raise HTTPException(status_code=403, detail="Not allowed")
    if not _stream_is_live(ride):
        raise HTTPException(status_code=409, detail="Driver camera is not live")
    token_out = live_stream.viewer_token(str(ride.id), identity, name)
    return _stream_response(ride, token_out)


@router.patch("/{ride_id}/picked-up")
async def picked_up_ride(ride_id: str):
    ride = await _require_ride(ride_id)
    ride.status = RideStatus.PICKED_UP
    ride.pin_verified = True
    ride.ride_time = datetime.utcnow()
    ride.updated_at = datetime.utcnow()
    await ride.save()
    try:
        await manager.broadcast(
            ride_id, {"event": "ride_update", "data": await build_tracking(ride)}
        )
    except Exception:
        pass
    return {"message": "Ride picked up", "ride_id": ride_id}


async def _commission_details(
    ride: Ride, driver: Optional[Driver], fare: float
):
    company = await get_company(driver.company_id) if driver is not None else None
    if driver is not None:
        commission_info = await resolve_commission(
            driver,
            company,
            manual_assignment=ride.assignment_type == "manual",
        )
    else:
        commission_info = {"type": "none", "value": 0.0, "source": "none"}
    commission_base = round(max(0.0, float(fare) - (ride.taxes or 0.0)), 2)
    commission_amount = calculate_commission(
        commission_base,
        commission_info["type"],
        commission_info["value"],
    )
    driver_earning = round(max(0.0, float(fare) - commission_amount), 2)
    return commission_info, commission_base, commission_amount, driver_earning


async def _finalize_ride(
    ride: Ride,
    driver: Optional[Driver],
    customer: Optional[Customer],
    fare: float,
    paid: bool,
    notes: Optional[str] = None,
) -> dict:
    now = datetime.utcnow()
    commission_info, commission_base, commission_amount, driver_earning = (
        await _commission_details(ride, driver, fare)
    )
    ride.status = RideStatus.COMPLETED
    ride.final_fare = fare
    ride.is_paid = paid
    ride.awaiting_payment = False
    ride.company_id = ride.company_id or (driver.company_id if driver else None)
    ride.commission_type = commission_info["type"]
    ride.commission_value = commission_info["value"]
    ride.commission_source = commission_info["source"]
    ride.commission_base = commission_base
    ride.commission_amount = commission_amount
    ride.driver_earning = driver_earning
    ride.completed_at = now
    if notes:
        ride.notes = notes
    ride.updated_at = now
    await ride.save()
    await _close_stream(ride)
    if driver is not None:
        driver.total_rides += 1
        driver.total_earnings += driver_earning
        await driver.save()
    if customer is not None:
        customer.total_rides += 1
        customer.total_spent += ride.final_fare
        await customer.save()
    try:
        await manager.broadcast(
            str(ride.id),
            {"event": "ride_update", "data": await build_tracking(ride, driver)},
        )
    except Exception:
        pass
    return {
        "message": "Ride completed",
        "ride_id": str(ride.id),
        "final_fare": ride.final_fare,
        "commission_type": ride.commission_type,
        "commission_value": ride.commission_value,
        "commission_amount": ride.commission_amount,
        "driver_earning": ride.driver_earning,
        "wallet_balance": customer.wallet_balance if customer else None,
    }


@router.patch("/{ride_id}/complete")
async def complete_ride(
    ride_id: str,
    final_fare: float = 0.0,
    notes: Optional[str] = None,
    driver_id: Optional[str] = None,
    driver: Driver = Depends(get_current_driver),
):
    ride = await _require_ride(ride_id, fetch_links=True)
    if driver_id is not None and str(driver.id) != driver_id:
        raise HTTPException(status_code=403, detail="Not your ride")
    if ride.status == RideStatus.COMPLETED:
        raise HTTPException(status_code=409, detail="Ride already completed")
    if ride.status == RideStatus.CANCELLED:
        raise HTTPException(status_code=409, detail="Ride was cancelled")
    driver = await _driver_of(ride)
    if driver_id is not None and (driver is None or str(driver.id) != driver_id):
        raise HTTPException(status_code=403, detail="Not your ride")
    if driver_id is not None:
        if not ride.pin_verified:
            raise HTTPException(status_code=409, detail="Verify the ride PIN first")
        if ride.status not in (RideStatus.PICKED_UP, RideStatus.IN_PROGRESS):
            raise HTTPException(status_code=409, detail="Ride has not started")

    fare = final_fare if final_fare > 0 else ride.estimated_fare

    if ride.payment_method == PaymentMethod.UPI and driver_id is not None:
        ride.awaiting_payment = True
        ride.final_fare = fare
        ride.updated_at = datetime.utcnow()
        await ride.save()
        await _close_stream(ride)
        try:
            await manager.broadcast(
                ride_id,
                {
                    "event": "ride_update",
                    "data": await build_tracking(ride, driver),
                },
            )
        except Exception:
            pass
        return {
            "message": "Payment requested",
            "ride_id": ride_id,
            "awaiting_payment": True,
            "final_fare": fare,
        }

    paid = True
    customer = await _customer_of(ride)
    if ride.payment_method == PaymentMethod.WALLET and customer is not None:
        _, _, commission_amount, driver_earning = await _commission_details(
            ride, driver, fare
        )
        paid = await debit_customer_wallet(
            customer,
            fare,
            "ride_payment",
            f"Wallet payment for ride {ride_id}",
            ride_id,
        )
        if not paid:
            raise HTTPException(status_code=409, detail="Insufficient wallet balance")
        if driver is not None:
            await adjust_driver_wallet(
                driver,
                driver_earning,
                "ride_earning",
                f"Earnings for ride {ride_id}"
                + (
                    f" (after ₹{commission_amount:.0f} commission)"
                    if commission_amount > 0
                    else ""
                ),
                ride_id,
            )
    else:
        _, _, commission_amount, _ = await _commission_details(ride, driver, fare)
        if driver is not None and commission_amount > 0:
            await record_driver_commission_due(driver, commission_amount, ride_id)

    return await _finalize_ride(ride, driver, customer, fare, paid, notes)


@router.post("/{ride_id}/pay")
async def pay_ride(ride_id: str, customer: Customer = Depends(get_current_customer)):
    ride = await _require_ride(ride_id, fetch_links=True)
    if ride.status == RideStatus.COMPLETED:
        raise HTTPException(status_code=409, detail="Ride already completed")
    if ride.status == RideStatus.CANCELLED:
        raise HTTPException(status_code=409, detail="Ride was cancelled")
    owner = await _customer_of(ride)
    if owner is None or str(owner.id) != str(customer.id):
        raise HTTPException(status_code=403, detail="Not your ride")
    if not ride.awaiting_payment:
        raise HTTPException(status_code=409, detail="Payment was not requested")
    if ride.payment_method != PaymentMethod.UPI:
        raise HTTPException(status_code=409, detail="Ride is not awaiting UPI payment")

    driver = await _driver_of(ride)
    fare = ride.final_fare if ride.final_fare > 0 else ride.estimated_fare
    if driver is not None:
        _, _, commission_amount, _ = await _commission_details(ride, driver, fare)
        if commission_amount > 0:
            await record_driver_commission_due(driver, commission_amount, ride_id)

    result = await _finalize_ride(ride, driver, customer, fare, True)
    if driver is not None:
        try:
            await manager.send_driver(
                str(driver.id),
                {
                    "event": "payment_received",
                    "data": {
                        "ride_id": str(ride.id),
                        "final_fare": ride.final_fare,
                        "payment_method": ride.payment_method,
                    },
                },
            )
        except Exception:
            pass
    result["message"] = "Payment successful"
    return result


@router.patch("/{ride_id}/cancel")
async def cancel_ride(
    ride_id: str,
    reason: Optional[str] = None,
    token: Optional[str] = Depends(optional_oauth),
):
    ride = await _require_ride(ride_id, fetch_links=True)
    if ride.status == RideStatus.COMPLETED:
        raise HTTPException(status_code=409, detail="Completed rides cannot be cancelled")
    if ride.status == RideStatus.CANCELLED:
        return {
            "message": "Ride already cancelled",
            "ride_id": ride_id,
            "cancellation_fee": ride.cancellation_fee,
            "cancellation_fee_paid": ride.cancellation_fee_paid,
        }

    payload = _decode_optional(token)
    actor = payload.get("type") if payload else "admin"
    customer = await _customer_of(ride)
    if actor == "customer":
        if customer is None or str(customer.id) != str(payload.get("id")):
            raise HTTPException(status_code=403, detail="Not your ride")
    elif actor != "admin":
        raise HTTPException(status_code=403, detail="Not allowed")

    if ride.status in (RideStatus.PENDING, RideStatus.SCHEDULED):
        # The booking died before a driver accepted: remove it entirely
        # instead of recording a cancelled ride.
        await discard_ride(ride, reason or "No reason provided")
        return {
            "message": "Ride cancelled",
            "ride_id": ride_id,
            "cancellation_fee": 0.0,
            "cancellation_fee_paid": False,
            "wallet_balance": customer.wallet_balance if customer else None,
        }

    fee = 0.0
    if actor == "customer":
        if ride.status == RideStatus.PICKED_UP or ride.status == RideStatus.IN_PROGRESS:
            fee = 100.0
        elif (
            ride.status == RideStatus.ACCEPTED
            and ride.accepted_at is not None
            and datetime.utcnow() - ride.accepted_at > timedelta(minutes=5)
        ):
            fee = 50.0

    fee_paid = False
    if fee > 0 and customer is not None:
        fee_paid = await debit_customer_wallet(
            customer,
            fee,
            "cancellation_fee",
            f"Cancellation fee for ride {ride_id}",
            ride_id,
        )
        driver = await _driver_of(ride)
        if fee_paid and driver is not None:
            await adjust_driver_wallet(
                driver,
                fee,
                "cancellation_compensation",
                f"Driver compensation for cancelled ride {ride_id}",
                ride_id,
            )

    ride.status = RideStatus.CANCELLED
    ride.cancellation_reason = reason or "No reason provided"
    ride.cancelled_by = actor
    ride.cancellation_fee = fee
    ride.cancellation_fee_paid = fee_paid
    ride.fare_status = "cancelled"
    ride.dispatch_driver_ids = []
    ride.dispatch_expires_at = None
    ride.updated_at = datetime.utcnow()
    await ride.save()
    await _close_stream(ride)
    try:
        await manager.broadcast(
            ride_id, {"event": "ride_update", "data": await build_tracking(ride)}
        )
    except Exception:
        pass
    notify_driver_id = ride.target_driver_id
    assigned_driver = await _driver_of(ride)
    if assigned_driver is not None:
        notify_driver_id = str(assigned_driver.id)
    if notify_driver_id:
        try:
            await manager.send_driver(
                notify_driver_id,
                {"event": "ride_cancelled", "data": {"ride_id": ride_id}},
            )
        except Exception:
            pass
    return {
        "message": "Ride cancelled",
        "ride_id": ride_id,
        "cancellation_fee": fee,
        "cancellation_fee_paid": fee_paid,
        "wallet_balance": customer.wallet_balance if customer else None,
    }


@router.post("/{ride_id}/share")
async def create_share_link(
    ride_id: str, customer: Customer = Depends(get_current_customer)
):
    ride = await _require_ride(ride_id, fetch_links=True)
    await _ensure_customer_owns(ride, customer)
    now = datetime.utcnow()
    if (
        ride.share_token is None
        or ride.share_token_expires_at is None
        or ride.share_token_expires_at <= now
    ):
        ride.share_token = secrets.token_urlsafe(24)
        ride.share_token_expires_at = now + timedelta(hours=24)
        ride.updated_at = now
        await ride.save()
    return {
        "token": ride.share_token,
        "share_path": f"/share/{ride.share_token}",
        "share_url": f"{settings.ADMIN_BASE_URL.rstrip('/')}/share/{ride.share_token}",
        "expires_at": ride.share_token_expires_at,
    }


@router.post("/{ride_id}/rate")
async def rate_driver(
    ride_id: str,
    data: RatingCreate,
    customer: Customer = Depends(get_current_customer),
):
    ride = await _require_ride(ride_id, fetch_links=True)
    await _ensure_customer_owns(ride, customer)
    if ride.status != RideStatus.COMPLETED:
        raise HTTPException(status_code=409, detail="Ride is not completed")
    if ride.driver_rating is not None:
        raise HTTPException(status_code=409, detail="Ride already rated")
    driver = await _driver_of(ride)
    if driver is None:
        raise HTTPException(status_code=400, detail="Ride has no driver")
    ride.driver_rating = data.rating
    ride.driver_review = data.comment
    await ride.save()
    rides = await Ride.find(
        Ride.driver.id == driver.id, Ride.status == RideStatus.COMPLETED
    ).to_list()
    ratings = [r.driver_rating for r in rides if r.driver_rating is not None]
    if ratings:
        driver.rating = round(sum(ratings) / len(ratings), 2)
        await driver.save()
    return {
        "message": "Rating submitted",
        "rating": data.rating,
        "driver_rating": driver.rating,
    }


@router.post("/{ride_id}/rate-customer")
async def rate_customer(ride_id: str, data: DriverRatingCreate):
    ride = await _require_ride(ride_id, fetch_links=True)
    driver = await _driver_of(ride)
    if driver is None or str(driver.id) != data.driver_id:
        raise HTTPException(status_code=403, detail="Not your ride")
    if ride.status != RideStatus.COMPLETED:
        raise HTTPException(status_code=409, detail="Ride is not completed")
    if ride.customer_rating is not None:
        raise HTTPException(status_code=409, detail="Rider already rated")
    customer = await _customer_of(ride)
    if customer is None:
        raise HTTPException(status_code=400, detail="Ride has no customer")
    ride.customer_rating = data.rating
    ride.customer_review = data.comment
    await ride.save()
    rides = await Ride.find(
        Ride.customer.id == customer.id, Ride.status == RideStatus.COMPLETED
    ).to_list()
    ratings = [r.customer_rating for r in rides if r.customer_rating is not None]
    if ratings:
        customer.rating = round(sum(ratings) / len(ratings), 2)
        await customer.save()
    return {
        "message": "Rider rating submitted",
        "rating": data.rating,
        "customer_rating": customer.rating,
    }


async def _create_incident(
    ride: Ride,
    incident_type: str,
    description: Optional[str],
    lat: Optional[float],
    lng: Optional[float],
) -> IncidentReport:
    if incident_type not in ("sos", "safety", "lost_item", "other", "accident"):
        raise HTTPException(status_code=400, detail="Invalid incident type")
    customer = await _customer_of(ride)
    driver = await _driver_of(ride)
    incident = IncidentReport(
        ride_id=str(ride.id),
        customer_id=str(customer.id) if customer else None,
        driver_id=str(driver.id) if driver else None,
        customer_name=customer.name if customer else None,
        driver_name=driver.name if driver else None,
        type=incident_type,
        description=description,
        lat=lat,
        lng=lng,
    )
    await incident.insert()
    try:
        await manager.broadcast(
            str(ride.id),
            {
                "event": "sos_alert",
                "data": {
                    "incident_id": str(incident.id),
                    "ride_id": str(ride.id),
                    "type": incident.type,
                    "status": incident.status,
                },
            },
        )
    except Exception:
        pass
    return incident


@router.post("/{ride_id}/sos")
async def raise_sos(
    ride_id: str,
    data: IncidentCreate,
    customer: Customer = Depends(get_current_customer),
):
    ride = await _require_ride(ride_id, fetch_links=True)
    await _ensure_customer_owns(ride, customer)
    incident = await _create_incident(
        ride, data.type, data.description, data.lat, data.lng
    )
    return {
        "message": "Incident reported",
        "incident_id": str(incident.id),
        "status": incident.status,
    }


@router.post("/{ride_id}/accident")
async def report_accident(
    ride_id: str,
    data: AccidentReport,
    customer: Customer = Depends(get_current_customer),
):
    """Raised by the rider app when its sensors suggest a crash.

    Only valid while the ride is active. One accident incident is recorded per
    ride so retries from a flaky connection cannot spam the dashboard.
    """
    ride = await _require_ride(ride_id, fetch_links=True)
    await _ensure_customer_owns(ride, customer)
    if ride.status not in (
        RideStatus.ACCEPTED,
        RideStatus.PICKED_UP,
        RideStatus.IN_PROGRESS,
    ):
        raise HTTPException(status_code=400, detail="Ride is not active")

    existing = await IncidentReport.find(
        IncidentReport.ride_id == str(ride.id),
        IncidentReport.type == "accident",
    ).first_or_none()
    if existing is not None:
        return {
            "message": "Accident already reported",
            "incident_id": str(existing.id),
            "status": existing.status,
        }

    bits = ["Possible crash detected by the rider's phone"]
    if data.impact_g is not None:
        bits.append(f"impact {data.impact_g:.1f}g")
    if data.speed_before_kmh is not None and data.speed_after_kmh is not None:
        if data.speed_before_kmh < 2 and data.speed_after_kmh < 2:
            bits.append("vehicle appears to have been stationary")
        else:
            bits.append(
                f"speed {data.speed_before_kmh:.0f} -> "
                f"{data.speed_after_kmh:.0f} km/h"
            )
    if data.description:
        bits.append(data.description.strip())
    incident = await _create_incident(
        ride, "accident", " | ".join(bits), data.lat, data.lng
    )
    try:
        await manager.broadcast(
            str(ride.id),
            {
                "event": "accident_alert",
                "data": {
                    "incident_id": str(incident.id),
                    "ride_id": str(ride.id),
                    "type": "accident",
                    "status": incident.status,
                    "lat": data.lat,
                    "lng": data.lng,
                },
            },
        )
    except Exception:
        pass
    return {
        "message": "Accident reported",
        "incident_id": str(incident.id),
        "status": incident.status,
    }


@router.post("/{ride_id}/driver-sos")
async def raise_driver_sos(ride_id: str, data: DriverIncidentCreate):
    ride = await _require_ride(ride_id, fetch_links=True)
    driver = await _driver_of(ride)
    if driver is None or str(driver.id) != data.driver_id:
        raise HTTPException(status_code=403, detail="Not your ride")
    incident = await _create_incident(
        ride, data.type, data.description, data.lat, data.lng
    )
    return {
        "message": "Incident reported",
        "incident_id": str(incident.id),
        "status": incident.status,
    }
