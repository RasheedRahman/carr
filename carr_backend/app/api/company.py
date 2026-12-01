from datetime import datetime, timedelta
from typing import Optional

from beanie import PydanticObjectId
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from app.api.admin import (
    DriverAdminBody,
    _apply_driver_fields,
    _serialize_company,
    _serialize_driver,
    _validate_commission,
)
from app.api.auth import get_company_admin, get_password_hash
from app.api.rides import _serialize_ride
from app.services.pagination import paginated
from app.models import (
    Admin,
    Company,
    Customer,
    Driver,
    Ride,
    RideStatus,
    vehicle_type_label,
)
from app.services.assignments import AssignmentError, assign_ride_to_driver
from app.services.pricing import clean_rate_card, get_company, get_system_config, normalize_category

router = APIRouter(
    prefix="/company", tags=["company"], dependencies=[Depends(get_company_admin)]
)


class CompanyRateBody(BaseModel):
    rate_card: Optional[dict] = None


class CompanyCommissionBody(BaseModel):
    commission_type: str = "percent"
    commission_value: float = 10.0


class CompanyDriverBody(BaseModel):
    name: str
    email: str
    phone: str
    password: str
    vehicle_category: str = "sedan"
    vehicle_number: Optional[str] = None
    license_number: Optional[str] = None
    commission_type: Optional[str] = None
    commission_value: Optional[float] = None
    rate_card: Optional[dict] = None


class AssignBody(BaseModel):
    driver_id: str


async def _require_company(admin: Admin) -> Company:
    company = await get_company(admin.company_id)
    if company is None:
        raise HTTPException(status_code=404, detail="Company not found")
    return company


async def _company_driver_ids(company: Company) -> list[PydanticObjectId]:
    drivers = await Driver.find(Driver.company_id == str(company.id)).to_list()
    return [driver.id for driver in drivers]


@router.get("/me")
async def company_me(admin: Admin = Depends(get_company_admin)):
    company = await _require_company(admin)
    return {
        "admin": {
            "id": str(admin.id),
            "name": admin.name,
            "email": admin.email,
            "role": admin.role,
            "company_id": admin.company_id,
        },
        "company": await _serialize_company(company),
    }


@router.get("/drivers")
async def company_drivers(
    search: Optional[str] = None,
    vehicle_category: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    conditions = [Driver.company_id == str(company.id)]
    if vehicle_category:
        conditions.append(Driver.vehicle_category == vehicle_category)
    if search:
        conditions.append(
            {
                "$or": [
                    {"name": {"$regex": search, "$options": "i"}},
                    {"email": {"$regex": search, "$options": "i"}},
                    {"phone": {"$regex": search, "$options": "i"}},
                ]
            }
        )
    query = Driver.find(*conditions).sort("-created_at")

    async def serialize(driver):
        return await _serialize_driver(driver, company)

    if page is not None:
        return await paginated(query, page, limit, serialize)
    drivers = await query.to_list()
    return [await _serialize_driver(driver, company) for driver in drivers]


@router.get("/drivers/{driver_id}")
async def company_driver_detail(
    driver_id: str,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None or driver.company_id != str(company.id):
        raise HTTPException(status_code=404, detail="Driver not found")
    data = await _serialize_driver(driver, company)
    rides = (
        await Ride.find(Ride.driver.id == driver.id, fetch_links=True)
        .sort("-created_at")
        .to_list()
    )
    completed = [r for r in rides if r.status == "completed"]
    data["license_number"] = driver.license_number
    data["total_cancelled"] = sum(1 for r in rides if r.status == "cancelled")
    data["completed_rides"] = len(completed)
    return data


@router.get("/drivers/{driver_id}/rates")
async def company_driver_rates(
    driver_id: str,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None or driver.company_id != str(company.id):
        raise HTTPException(status_code=404, detail="Driver not found")
    from app.api.drivers import _rates_payload

    return await _rates_payload(driver)


@router.post("/drivers")
async def create_company_driver(
    data: CompanyDriverBody, admin: Admin = Depends(get_company_admin)
):
    company = await _require_company(admin)
    existing = await Driver.find_one(Driver.email == data.email)
    if existing is not None:
        raise HTTPException(status_code=400, detail="Email already registered")
    if not data.password or len(data.password) < 6:
        raise HTTPException(
            status_code=400, detail="Password must be at least 6 characters"
        )
    category = normalize_category(data.vehicle_category)
    if data.commission_type:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
    driver = Driver(
        name=data.name,
        email=data.email,
        phone=data.phone,
        password_hash=get_password_hash(data.password),
        vehicle_type=vehicle_type_label(category),
        vehicle_category=category,
        vehicle_number=data.vehicle_number or "PENDING",
        license_number=data.license_number or "PENDING",
        company_id=str(company.id),
        approval_status="pending",
        is_active=True,
        is_available=False,
        commission_type=data.commission_type or None,
        commission_value=data.commission_value,
        rate_card=clean_rate_card(data.rate_card or {}),
    )
    await driver.insert()
    return {
        "message": "Driver created",
        "id": str(driver.id),
        "driver": await _serialize_driver(driver, company),
    }


@router.patch("/drivers/{driver_id}")
async def update_company_driver(
    driver_id: str,
    data: DriverAdminBody,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None or driver.company_id != str(company.id):
        raise HTTPException(status_code=404, detail="Driver not found")
    if data.email and data.email != driver.email:
        conflict = await Driver.find_one(Driver.email == data.email)
        if conflict is not None and str(conflict.id) != str(driver.id):
            raise HTTPException(status_code=400, detail="Email already registered")
    if data.company_id and data.company_id != str(company.id):
        raise HTTPException(
            status_code=403, detail="Cannot move driver to another company"
        )
    if data.commission_type:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
    _apply_driver_fields(driver, data)
    driver.company_id = str(company.id)
    if data.password:
        driver.password_hash = get_password_hash(data.password)
    await driver.save()
    return {
        "message": "Driver updated",
        "id": driver_id,
        "driver": await _serialize_driver(driver, company),
    }


@router.get("/rates")
async def company_rates(admin: Admin = Depends(get_company_admin)):
    company = await _require_company(admin)
    return {
        "rate_card": company.rate_card or {},
        "company_name": company.name,
    }


@router.patch("/rates")
async def update_company_rates(
    data: CompanyRateBody, admin: Admin = Depends(get_company_admin)
):
    company = await _require_company(admin)
    if data.rate_card is not None:
        company.rate_card = clean_rate_card(data.rate_card)
    company.updated_at = datetime.utcnow()
    await company.save()
    return {
        "message": "Company rates updated",
        "rate_card": company.rate_card,
    }


@router.get("/commission")
async def company_commission(admin: Admin = Depends(get_company_admin)):
    company = await _require_company(admin)
    config = await get_system_config()
    return {
        "commission_type": company.commission_type,
        "commission_value": company.commission_value,
        "global_commission_type": config.commission_type,
        "global_commission_value": config.commission_value,
    }


@router.patch("/commission")
async def update_company_commission(
    data: CompanyCommissionBody, admin: Admin = Depends(get_company_admin)
):
    _validate_commission(data.commission_type, data.commission_value)
    company = await _require_company(admin)
    company.commission_type = data.commission_type
    company.commission_value = data.commission_value
    company.updated_at = datetime.utcnow()
    await company.save()
    return {"message": "Commission updated"}


@router.get("/rides")
async def company_rides(
    status_filter: Optional[str] = None,
    vehicle_category: Optional[str] = None,
    search: Optional[str] = None,
    driver_id: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    driver_ids = await _company_driver_ids(company)
    drivers = await Driver.find(Driver.company_id == str(company.id)).to_list()
    categories = sorted({driver.vehicle_category for driver in drivers})

    merged_or: list = [
        {
            "$or": [
                {"company_id": str(company.id)},
                {"driver.$id": {"$in": driver_ids}},
            ]
        }
    ]
    if categories:
        merged_or.append(
            {
                "status": {
                    "$in": [RideStatus.PENDING.value, RideStatus.SCHEDULED.value]
                },
                "driver": None,
                "vehicle_category": {"$in": categories},
            }
        )

    if driver_id:
        target_ids = [str(d) for d in driver_ids]
        if driver_id not in target_ids:
            raise HTTPException(status_code=404, detail="Driver not found")
        try:
            target_oid = PydanticObjectId(driver_id)
        except Exception:
            raise HTTPException(status_code=404, detail="Driver not found")
        merged_or = [{"driver.$id": target_oid}]

    conditions: list = [{"$or": merged_or}]
    if status_filter:
        conditions.append({"status": status_filter})
    if vehicle_category:
        conditions.append({"vehicle_category": vehicle_category})
    if search:
        term = {"$regex": search, "$options": "i"}
        customers = await Customer.find(
            {"$or": [{"name": term}, {"phone": term}]}
        ).to_list()
        or_clauses = [
            {"pickup_location": term},
            {"drop_location": term},
        ]
        customer_ids = [c.id for c in customers]
        if customer_ids:
            or_clauses.append({"customer.$id": {"$in": customer_ids}})
        conditions.append({"$or": or_clauses})
    rides_query = (
        Ride.find({"$and": conditions}, fetch_links=True).sort("-created_at")
    )
    if page is not None:
        return await paginated(rides_query, page, limit, _serialize_ride)
    rides = await rides_query.to_list()
    return [_serialize_ride(ride) for ride in rides]


@router.get("/pending-rides")
async def company_pending_rides(admin: Admin = Depends(get_company_admin)):
    company = await _require_company(admin)
    drivers = await Driver.find(Driver.company_id == str(company.id)).to_list()
    categories = sorted({driver.vehicle_category for driver in drivers})
    if not categories:
        return []
    rides = (
        await Ride.find(
            {
                "status": {
                    "$in": [RideStatus.PENDING.value, RideStatus.SCHEDULED.value]
                },
                "driver": None,
                "vehicle_category": {"$in": categories},
            },
            fetch_links=True,
        )
        .sort("created_at")
        .to_list()
    )
    return [_serialize_ride(ride) for ride in rides]


@router.post("/rides/{ride_id}/assign")
async def assign_company_ride(
    ride_id: str,
    data: AssignBody,
    admin: Admin = Depends(get_company_admin),
):
    company = await _require_company(admin)
    try:
        ride = await Ride.get(PydanticObjectId(ride_id), fetch_links=True)
    except Exception:
        ride = None
    if ride is None:
        raise HTTPException(status_code=404, detail="Ride not found")
    try:
        driver = await Driver.get(PydanticObjectId(data.driver_id))
    except Exception:
        driver = None
    if driver is None or driver.company_id != str(company.id):
        raise HTTPException(status_code=404, detail="Driver not found")
    try:
        await assign_ride_to_driver(
            ride,
            driver,
            assigned_by=f"company:{admin.email}",
            source="company",
        )
    except AssignmentError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.message)
    return {
        "message": "Ride assigned",
        "ride_id": ride_id,
        "driver_id": str(driver.id),
        "ride": _serialize_ride(ride),
    }


@router.get("/stats")
async def company_stats(admin: Admin = Depends(get_company_admin)):
    company = await _require_company(admin)
    driver_ids = await _company_driver_ids(company)
    drivers = await Driver.find(Driver.company_id == str(company.id)).to_list()
    conditions: list = [
        {
            "$or": [
                {"company_id": str(company.id)},
                {"driver.$id": {"$in": driver_ids}},
            ]
        }
    ]
    rides = await Ride.find({"$and": conditions}).to_list()
    completed = [ride for ride in rides if ride.status == RideStatus.COMPLETED.value]
    start = (datetime.utcnow() - timedelta(days=6)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    series = []
    for i in range(7):
        day = (start + timedelta(days=i)).date()
        day_rides = [ride for ride in rides if ride.created_at.date() == day]
        series.append(
            {
                "date": day.isoformat(),
                "label": day.strftime("%a"),
                "rides": len(day_rides),
                "completed": len(
                    [
                        ride
                        for ride in day_rides
                        if ride.status == RideStatus.COMPLETED.value
                    ]
                ),
                "revenue": sum(
                    ride.final_fare
                    for ride in day_rides
                    if ride.status == RideStatus.COMPLETED.value
                ),
                "commission": sum(
                    ride.commission_amount or 0.0
                    for ride in day_rides
                    if ride.status == RideStatus.COMPLETED.value
                ),
            }
        )
    return {
        "company_id": str(company.id),
        "company_name": company.name,
        "total_drivers": len(drivers),
        "available_drivers": len([d for d in drivers if d.is_available]),
        "active_drivers": len([d for d in drivers if d.is_active]),
        "total_rides": len(rides),
        "completed_rides": len(completed),
        "pending_rides": len(
            [
                ride
                for ride in rides
                if ride.status in (RideStatus.PENDING.value, RideStatus.SCHEDULED.value)
            ]
        ),
        "total_revenue": sum(ride.final_fare for ride in completed),
        "total_commission": sum(ride.commission_amount or 0.0 for ride in completed),
        "series": series,
    }
