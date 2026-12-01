from beanie import PydanticObjectId
from fastapi import APIRouter, Depends, HTTPException, Query, UploadFile, File, Request
from typing import List, Optional
from datetime import datetime, timedelta
from pydantic import BaseModel
from app.models import (
    Admin,
    Banner,
    Company,
    Customer,
    Driver,
    IncidentReport,
    IncidentStatus,
    PaymentMethod,
    PromoCode,
    RateConfig,
    Ride,
    RideStatus,
    SystemConfig,
    VEHICLE_CATEGORIES,
    APPROVAL_STATUSES,
    COMMISSION_TYPES,
    vehicle_type_label,
)
from app.api.auth import get_password_hash, get_super_admin
from app.api.drivers import _rates_payload
from app.api.rides import _serialize_ride
from app.services.assignments import AssignmentError, assign_ride_to_driver
from app.services.uploads import save_image_upload
from app.services.pricing import (
    clean_rate_card,
    get_company,
    get_system_config,
    normalize_category,
)
from app.services.wallet import (
    adjust_customer_wallet,
    adjust_driver_wallet,
    wallet_summary,
)
from app.services.rate_config import load_rate_config, save_rate_config
from app.services.pagination import paginated

router = APIRouter(prefix="/admin", tags=["admin"], dependencies=[Depends(get_super_admin)])


class CompanyBody(BaseModel):
    name: Optional[str] = None
    code: Optional[str] = None
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    address: Optional[str] = None
    is_active: Optional[bool] = None
    allow_driver_rates: Optional[bool] = None
    rate_card: Optional[dict] = None
    commission_type: Optional[str] = None
    commission_value: Optional[float] = None
    admin_name: Optional[str] = None
    admin_email: Optional[str] = None
    admin_password: Optional[str] = None


class DriverAdminBody(BaseModel):
    name: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    password: Optional[str] = None
    vehicle_type: Optional[str] = None
    vehicle_category: Optional[str] = None
    vehicle_number: Optional[str] = None
    license_number: Optional[str] = None
    company_id: Optional[str] = None
    approval_status: Optional[str] = None
    rejection_reason: Optional[str] = None
    is_active: Optional[bool] = None
    commission_type: Optional[str] = None
    commission_value: Optional[float] = None
    rate_card: Optional[dict] = None
    profile_picture_url: Optional[str] = None


class DriverApprovalBody(BaseModel):
    status: str = "approved"
    reason: Optional[str] = None


class CommissionConfigBody(BaseModel):
    commission_type: str = "percent"
    commission_value: float = 15.0
    city_distance_threshold_km: Optional[float] = None


class AssignRideBody(BaseModel):
    driver_id: str




async def _company_admin_email(company_id: str) -> Optional[str]:
    admin = await Admin.find_one(
        Admin.company_id == company_id, Admin.role == "company_admin"
    )
    return admin.email if admin else None


async def _serialize_company(company: Company) -> dict:
    return {
        "id": str(company.id),
        "name": company.name,
        "code": company.code,
        "contact_email": company.contact_email,
        "contact_phone": company.contact_phone,
        "address": company.address,
        "is_active": company.is_active,
        "rate_card": company.rate_card or {},
        "commission_type": company.commission_type,
        "commission_value": company.commission_value,
        "admin_email": await _company_admin_email(str(company.id)),
        "drivers_count": await Driver.find(Driver.company_id == str(company.id)).count(),
        "created_at": company.created_at,
    }


async def _serialize_driver(driver: Driver, company: Optional[Company] = None) -> dict:
    rides = await Ride.find(
        Ride.driver.id == driver.id, Ride.status == "completed"
    ).to_list()
    if company is None:
        company = await get_company(driver.company_id)
    return {
        "id": str(driver.id),
        "name": driver.name,
        "email": driver.email,
        "phone": driver.phone,
        "vehicle_type": driver.vehicle_type,
        "vehicle_category": driver.vehicle_category,
        "vehicle_number": driver.vehicle_number,
        "license_number": driver.license_number,
        "company_id": driver.company_id,
        "company_name": company.name if company else None,
        "approval_status": driver.approval_status,
        "rejection_reason": driver.rejection_reason,
        "is_active": driver.is_active,
        "is_available": driver.is_available,
        "rating": driver.rating,
        "total_rides": len(rides),
        "total_earnings": sum(r.final_fare for r in rides),
        "wallet_balance": driver.wallet_balance,
        "commission_type": driver.commission_type,
        "commission_value": driver.commission_value,
        "rate_card": driver.rate_card or {},
        "last_lat": driver.last_lat,
        "last_lng": driver.last_lng,
        "last_location_at": driver.last_location_at,
        "profile_picture_url": driver.profile_picture_url,
        "created_at": driver.created_at,
    }


def _validate_commission(commission_type: str, value: float) -> None:
    if commission_type not in COMMISSION_TYPES:
        raise HTTPException(status_code=400, detail="Invalid commission type")
    if value < 0:
        raise HTTPException(status_code=400, detail="Commission cannot be negative")


def _apply_company_fields(company: Company, data: CompanyBody) -> None:
    if data.name is not None:
        company.name = data.name.strip()
    if data.code is not None:
        company.code = data.code.strip().upper()
    if data.contact_email is not None:
        company.contact_email = data.contact_email
    if data.contact_phone is not None:
        company.contact_phone = data.contact_phone
    if data.address is not None:
        company.address = data.address
    if data.is_active is not None:
        company.is_active = data.is_active
    if data.commission_type is not None:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
        company.commission_type = data.commission_type
    if data.commission_value is not None:
        _validate_commission(company.commission_type, data.commission_value)
        company.commission_value = data.commission_value


async def _upsert_company_admin(company: Company, data: CompanyBody) -> None:
    if not data.admin_email and not data.admin_password and not data.admin_name:
        return
    existing = await Admin.find_one(
        Admin.company_id == str(company.id), Admin.role == "company_admin"
    )
    email = data.admin_email or (existing.email if existing else None)
    if not email:
        return
    conflict = await Admin.find_one(Admin.email == email)
    if conflict is not None and (
        existing is None or str(conflict.id) != str(existing.id)
    ):
        raise HTTPException(status_code=400, detail="Admin email already in use")
    if existing is None:
        if not data.admin_password:
            raise HTTPException(
                status_code=400, detail="Admin password is required"
            )
        await Admin(
            name=data.admin_name or f"{company.name} Admin",
            email=email,
            password_hash=get_password_hash(data.admin_password),
            role="company_admin",
            company_id=str(company.id),
        ).insert()
        return
    if data.admin_email:
        existing.email = email
    if data.admin_name:
        existing.name = data.admin_name
    if data.admin_password:
        existing.password_hash = get_password_hash(data.admin_password)
    existing.is_active = company.is_active
    await existing.save()


def _apply_driver_fields(driver: Driver, data: "DriverAdminBody") -> None:
    if data.name is not None:
        driver.name = data.name
    if data.phone is not None:
        driver.phone = data.phone
    if data.email is not None:
        driver.email = data.email
    if data.vehicle_category is not None:
        driver.vehicle_category = normalize_category(data.vehicle_category)
        driver.vehicle_type = data.vehicle_type or vehicle_type_label(
            driver.vehicle_category
        )
    if data.vehicle_type is not None:
        driver.vehicle_type = data.vehicle_type
    if data.vehicle_number is not None:
        driver.vehicle_number = data.vehicle_number
    if data.license_number is not None:
        driver.license_number = data.license_number
    if data.company_id is not None:
        driver.company_id = data.company_id or None
    if data.is_active is not None:
        driver.is_active = data.is_active
    if data.approval_status is not None:
        driver.approval_status = data.approval_status
        if data.approval_status != "approved":
            driver.is_available = False
    if data.rejection_reason is not None:
        driver.rejection_reason = data.rejection_reason
    if data.commission_type is not None:
        driver.commission_type = (
            None if data.commission_type == "" else data.commission_type
        )
    if data.commission_value is not None:
        driver.commission_value = data.commission_value
    if data.rate_card is not None:
        driver.rate_card = clean_rate_card(data.rate_card)
    if data.profile_picture_url is not None:
        driver.profile_picture_url = data.profile_picture_url


@router.post("/upload")
async def upload_image(request: Request, file: UploadFile = File(...)):
    url = await save_image_upload(file, request)
    return {"url": url}


@router.get("/companies")
async def list_companies(
    search: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if search:
        conditions.append(
            {
                "$or": [
                    {"name": {"$regex": search, "$options": "i"}},
                    {"code": {"$regex": search, "$options": "i"}},
                ]
            }
        )
    query = Company.find(*conditions).sort("-created_at")
    if page is not None:
        return await paginated(query, page, limit, _serialize_company)
    companies = await query.to_list()
    return [await _serialize_company(company) for company in companies]


@router.post("/companies")
async def create_company(data: CompanyBody):
    if not data.name or not data.name.strip():
        raise HTTPException(status_code=400, detail="Company name is required")
    if not data.code or not data.code.strip():
        raise HTTPException(status_code=400, detail="Company code is required")
    existing = await Company.find_one(
        {
            "$or": [
                {"code": data.code.strip().upper()},
                {"name": data.name.strip()},
            ]
        }
    )
    if existing is not None:
        raise HTTPException(status_code=400, detail="Company already exists")
    if data.commission_type is not None:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
    if data.rate_card is not None or data.allow_driver_rates is not None:
        raise HTTPException(
            status_code=400,
            detail="Company rates are managed by the company admin only",
        )
    company = Company(
        name=data.name.strip(),
        code=data.code.strip().upper(),
        contact_email=data.contact_email,
        contact_phone=data.contact_phone,
        address=data.address,
        is_active=data.is_active if data.is_active is not None else True,
        allow_driver_rates=False,
        rate_card={},
        commission_type=data.commission_type or "percent",
        commission_value=(
            data.commission_value if data.commission_value is not None else 10.0
        ),
    )
    await company.insert()
    await _upsert_company_admin(company, data)
    return {
        "message": "Company created",
        "id": str(company.id),
        "company": await _serialize_company(company),
    }


@router.get("/companies/{company_id}")
async def get_company_detail(company_id: str):
    company = await get_company(company_id)
    if company is None:
        raise HTTPException(status_code=404, detail="Company not found")
    data = await _serialize_company(company)
    drivers = (
        await Driver.find(Driver.company_id == str(company.id))
        .sort("-created_at")
        .limit(15)
        .to_list()
    )
    data["drivers"] = [await _serialize_driver(d, company) for d in drivers]
    company_rides = (
        await Ride.find(
            {"company_id": str(company.id)},
            fetch_links=True,
        ).count()
    )
    data["total_rides"] = company_rides
    return data


@router.patch("/companies/{company_id}")
async def update_company(company_id: str, data: CompanyBody):
    company = await get_company(company_id)
    if company is None:
        raise HTTPException(status_code=404, detail="Company not found")
    if data.rate_card is not None or data.allow_driver_rates is not None:
        raise HTTPException(
            status_code=400,
            detail="Company rates are managed by the company admin only",
        )
    _apply_company_fields(company, data)
    company.updated_at = datetime.utcnow()
    await company.save()
    await _upsert_company_admin(company, data)
    return {
        "message": "Company updated",
        "id": str(company.id),
        "company": await _serialize_company(company),
    }


class WalletAdjustment(BaseModel):
    amount: float
    description: str = "Admin wallet adjustment"
    kind: str = "admin_adjustment"


class IncidentResolution(BaseModel):
    status: IncidentStatus = IncidentStatus.RESOLVED
    notes: Optional[str] = None


@router.get("/stats")
async def admin_stats():
    total_customers = await Customer.count()
    total_drivers = await Driver.count()
    total_rides = await Ride.count()
    completed_rides = await Ride.find(Ride.status == "completed").count()
    pending_rides = await Ride.find(Ride.status == "pending").count()
    cancelled_rides = await Ride.find(Ride.status == "cancelled").count()
    completed = await Ride.find(Ride.status == "completed").to_list()
    total_revenue = sum([r.final_fare for r in completed])
    total_commission = sum([r.commission_amount or 0.0 for r in completed])
    open_incidents = await IncidentReport.find(
        IncidentReport.status == IncidentStatus.OPEN
    ).count()
    pending_approvals = await Driver.find(
        Driver.approval_status == "pending"
    ).count()
    return {
        "total_customers": total_customers,
        "total_drivers": total_drivers,
        "total_companies": await Company.count(),
        "pending_approvals": pending_approvals,
        "total_rides": total_rides,
        "completed_rides": completed_rides,
        "pending_rides": pending_rides,
        "cancelled_rides": cancelled_rides,
        "open_incidents": open_incidents,
        "total_revenue": total_revenue,
        "total_commission": total_commission,
    }

@router.get("/stats/daily")
async def daily_stats(days: int = 7):
    start = (datetime.utcnow() - timedelta(days=days - 1)).replace(hour=0, minute=0, second=0, microsecond=0)
    rides = await Ride.find({"created_at": {"$gte": start}}).to_list()
    series = []
    for i in range(days):
        day = (start + timedelta(days=i)).date()
        day_rides = [r for r in rides if r.created_at.date() == day]
        series.append({
            "date": day.isoformat(),
            "label": day.strftime("%a"),
            "rides": len(day_rides),
            "completed": len([r for r in day_rides if r.status == "completed"]),
            "revenue": sum(r.final_fare for r in day_rides if r.status == "completed"),
            "commission": sum(
                r.commission_amount or 0.0
                for r in day_rides
                if r.status == "completed"
            ),
        })
    return {
        "period_days": days,
        "series": series,
        "total_rides": len(rides),
        "completed_rides": len([r for r in rides if r.status == "completed"]),
        "revenue": sum(r.final_fare for r in rides if r.status == "completed"),
        "commission": sum(
            r.commission_amount or 0.0
            for r in rides
            if r.status == "completed"
        ),
    }

@router.get("/rides")
async def list_all_rides(
    status_filter: Optional[str] = None,
    ride_type: Optional[str] = None,
    vehicle_category: Optional[str] = None,
    company_id: Optional[str] = None,
    driver_id: Optional[str] = None,
    source: Optional[str] = None,
    customer_id: Optional[str] = None,
    search: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if status_filter:
        conditions.append(Ride.status == status_filter)
    if ride_type:
        conditions.append(Ride.ride_type == ride_type)
    if vehicle_category:
        conditions.append(Ride.vehicle_category == vehicle_category)
    if company_id:
        conditions.append(Ride.company_id == company_id)
    if driver_id:
        conditions.append(Ride.driver.id == PydanticObjectId(driver_id))
    if customer_id:
        conditions.append(Ride.customer.id == PydanticObjectId(customer_id))
    if source:
        conditions.append(Ride.source == source)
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

    query = Ride.find(*conditions, fetch_links=True).sort("-created_at")
    if page is not None:
        return await paginated(query, page, limit, _serialize_ride)
    rides = await query.to_list()
    return [_serialize_ride(r) for r in rides]


@router.post("/rides/{ride_id}/assign")
async def assign_ride(
    ride_id: str,
    data: AssignRideBody,
    admin: Admin = Depends(get_super_admin),
):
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
    try:
        await assign_ride_to_driver(
            ride, driver, assigned_by=f"admin:{admin.email}", source="admin_manual"
        )
    except AssignmentError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.message)
    return {
        "message": "Ride assigned",
        "ride_id": ride_id,
        "driver_id": str(driver.id),
        "ride": _serialize_ride(ride),
    }


@router.get("/customers")
async def list_customers(
    search: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if search:
        conditions.append({
            "$or": [
                {"name": {"$regex": search, "$options": "i"}},
                {"email": {"$regex": search, "$options": "i"}},
            ]
        })
    query = Customer.find(*conditions).sort("-created_at")

    async def serialize(c):
        rides = await Ride.find(
            Ride.customer.id == c.id, Ride.status == "completed"
        ).to_list()
        return {
            "id": str(c.id),
            "name": c.name,
            "email": c.email,
            "phone": c.phone,
            "total_rides": len(rides),
            "total_spent": sum(r.final_fare for r in rides),
            "wallet_balance": c.wallet_balance,
            "rating": c.rating,
            "is_active": c.is_active,
            "profile_picture_url": c.profile_picture_url,
            "created_at": c.created_at,
        }

    if page is not None:
        return await paginated(query, page, limit, serialize)
    customers = await query.to_list()
    return [await serialize(c) for c in customers]


@router.get("/customers/{customer_id}")
async def get_customer_detail(customer_id: str):
    try:
        customer = await Customer.get(PydanticObjectId(customer_id))
    except Exception:
        customer = None
    if customer is None:
        raise HTTPException(status_code=404, detail="Customer not found")
    rides = (
        await Ride.find(Ride.customer.id == customer.id, fetch_links=True)
        .sort("-created_at")
        .to_list()
    )
    completed = [r for r in rides if r.status == "completed"]
    return {
        "id": str(customer.id),
        "name": customer.name,
        "email": customer.email,
        "phone": customer.phone,
        "profile_picture_url": customer.profile_picture_url,
        "wallet_balance": customer.wallet_balance,
        "rating": customer.rating,
        "is_active": customer.is_active,
        "created_at": customer.created_at,
        "total_rides": len(completed),
        "total_spent": sum(r.final_fare for r in completed),
        "total_cancelled": sum(1 for r in rides if r.status == "cancelled"),
    }


@router.get("/customers/{customer_id}/wallet")
async def customer_wallet(customer_id: str):
    try:
        customer = await Customer.get(PydanticObjectId(customer_id))
    except Exception:
        customer = None
    if customer is None:
        raise HTTPException(status_code=404, detail="Customer not found")
    return await wallet_summary("customer", customer_id, customer.wallet_balance)


@router.post("/customers/{customer_id}/wallet")
async def adjust_customer(
    customer_id: str, data: WalletAdjustment
):
    try:
        customer = await Customer.get(PydanticObjectId(customer_id))
    except Exception:
        customer = None
    if customer is None:
        raise HTTPException(status_code=404, detail="Customer not found")
    if data.amount == 0:
        raise HTTPException(status_code=400, detail="Amount cannot be zero")
    if customer.wallet_balance + data.amount < 0:
        raise HTTPException(status_code=400, detail="Insufficient wallet balance")
    balance = await adjust_customer_wallet(
        customer, data.amount, data.kind, data.description
    )
    return {
        "message": "Wallet updated",
        "customer_id": customer_id,
        "wallet_balance": balance,
    }

@router.get("/drivers")
async def list_drivers(
    search: Optional[str] = None,
    available_only: bool = False,
    company_id: Optional[str] = None,
    vehicle_category: Optional[str] = None,
    approval_status: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if available_only:
        conditions.append(Driver.is_available == True)
    if company_id:
        conditions.append(Driver.company_id == company_id)
    if vehicle_category:
        conditions.append(Driver.vehicle_category == vehicle_category)
    if approval_status:
        conditions.append(Driver.approval_status == approval_status)
    if search:
        conditions.append({
            "$or": [
                {"name": {"$regex": search, "$options": "i"}},
                {"email": {"$regex": search, "$options": "i"}},
                {"phone": {"$regex": search, "$options": "i"}},
            ]
        })
    query = Driver.find(*conditions).sort("-created_at")
    if page is not None:
        return await paginated(query, page, limit, _serialize_driver)
    drivers = await query.to_list()
    return [await _serialize_driver(d) for d in drivers]


@router.post("/drivers")
async def create_driver(data: DriverAdminBody):
    if not data.name or not data.email or not data.phone:
        raise HTTPException(
            status_code=400, detail="Name, email and phone are required"
        )
    if not data.password:
        raise HTTPException(status_code=400, detail="Password is required")
    existing = await Driver.find_one(Driver.email == data.email)
    if existing is not None:
        raise HTTPException(status_code=400, detail="Email already registered")
    category = normalize_category(data.vehicle_category or "sedan")
    if data.company_id and await get_company(data.company_id) is None:
        raise HTTPException(status_code=404, detail="Company not found")
    if data.commission_type:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
    driver = Driver(
        name=data.name,
        email=data.email,
        phone=data.phone,
        password_hash=get_password_hash(data.password),
        vehicle_type=data.vehicle_type or vehicle_type_label(category),
        vehicle_category=category,
        vehicle_number=data.vehicle_number or "PENDING",
        license_number=data.license_number or "PENDING",
        company_id=data.company_id or None,
        approval_status=data.approval_status or "approved",
        is_active=data.is_active if data.is_active is not None else True,
        is_available=False,
        commission_type=data.commission_type or None,
        commission_value=data.commission_value,
        rate_card=clean_rate_card(data.rate_card or {}),
    )
    await driver.insert()
    return {
        "message": "Driver created",
        "id": str(driver.id),
        "driver": await _serialize_driver(driver),
    }


@router.patch("/drivers/{driver_id}")
async def update_driver(driver_id: str, data: DriverAdminBody):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    if data.email and data.email != driver.email:
        conflict = await Driver.find_one(Driver.email == data.email)
        if conflict is not None and str(conflict.id) != str(driver.id):
            raise HTTPException(status_code=400, detail="Email already registered")
    if data.company_id and await get_company(data.company_id) is None:
        raise HTTPException(status_code=404, detail="Company not found")
    if data.approval_status and data.approval_status not in APPROVAL_STATUSES:
        raise HTTPException(status_code=400, detail="Invalid approval status")
    if data.commission_type:
        _validate_commission(
            data.commission_type, float(data.commission_value or 0.0)
        )
    _apply_driver_fields(driver, data)
    if data.password:
        driver.password_hash = get_password_hash(data.password)
    await driver.save()
    return {
        "message": "Driver updated",
        "id": driver_id,
        "driver": await _serialize_driver(driver),
    }


@router.post("/drivers/{driver_id}/approval")
async def approve_driver(driver_id: str, data: DriverApprovalBody):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    if data.status not in APPROVAL_STATUSES:
        raise HTTPException(status_code=400, detail="Invalid approval status")
    driver.approval_status = data.status
    driver.rejection_reason = data.reason
    driver.is_active = data.status == "approved"
    if data.status != "approved":
        driver.is_available = False
    await driver.save()
    return {
        "message": f"Driver {data.status}",
        "id": driver_id,
        "approval_status": driver.approval_status,
    }


@router.get("/drivers/{driver_id}/rates")
async def admin_driver_rates(driver_id: str):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    return await _rates_payload(driver)


@router.get("/drivers/{driver_id}")
async def get_driver_detail(driver_id: str):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    data = await _serialize_driver(driver)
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


@router.get("/drivers/{driver_id}/wallet")
async def driver_wallet(driver_id: str):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    return await wallet_summary("driver", driver_id, driver.wallet_balance)


@router.post("/drivers/{driver_id}/wallet")
async def adjust_driver(driver_id: str, data: WalletAdjustment):
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        raise HTTPException(status_code=404, detail="Driver not found")
    if data.amount == 0:
        raise HTTPException(status_code=400, detail="Amount cannot be zero")
    if driver.wallet_balance + data.amount < 0:
        raise HTTPException(status_code=400, detail="Insufficient wallet balance")
    balance = await adjust_driver_wallet(
        driver, data.amount, data.kind, data.description
    )
    return {
        "message": "Wallet updated",
        "driver_id": driver_id,
        "wallet_balance": balance,
    }


@router.get("/incidents")
async def list_incidents(
    status: Optional[str] = Query(None),
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if status:
        conditions.append(IncidentReport.status == status)
    query = IncidentReport.find(*conditions).sort("-created_at")

    async def serialize(incident):
        ride = None
        if incident.ride_id:
            try:
                ride = await Ride.get(
                    PydanticObjectId(incident.ride_id), fetch_links=True
                )
            except Exception:
                ride = None
        return {
            "id": str(incident.id),
            "ride_id": incident.ride_id,
            "customer_id": incident.customer_id,
            "customer_name": incident.customer_name,
            "driver_id": incident.driver_id,
            "driver_name": incident.driver_name,
            "type": incident.type,
            "description": incident.description,
            "lat": incident.lat,
            "lng": incident.lng,
            "status": incident.status,
            "resolution_notes": incident.resolution_notes,
            "created_at": incident.created_at,
            "resolved_at": incident.resolved_at,
            "ride": _incident_ride(ride),
        }

    if page is not None:
        return await paginated(query, page, limit, serialize)
    incidents = await query.to_list()
    return [await serialize(incident) for incident in incidents]


def _incident_ride(ride: Optional[Ride]) -> Optional[dict]:
    if ride is None:
        return None
    driver = ride.driver if getattr(ride.driver, "name", None) else None
    return {
        "id": str(ride.id),
        "pickup_location": ride.pickup_location,
        "drop_location": ride.drop_location,
        "status": ride.status,
        "driver_name": driver.name if driver else None,
        "driver_phone": driver.phone if driver else None,
        "driver_lat": ride.driver_lat,
        "driver_lng": ride.driver_lng,
    }


@router.patch("/incidents/{incident_id}")
async def resolve_incident(incident_id: str, data: IncidentResolution):
    try:
        incident = await IncidentReport.get(PydanticObjectId(incident_id))
    except Exception:
        incident = None
    if incident is None:
        raise HTTPException(status_code=404, detail="Incident not found")
    incident.status = data.status
    incident.resolution_notes = data.notes
    incident.resolved_at = (
        datetime.utcnow() if data.status == IncidentStatus.RESOLVED else None
    )
    await incident.save()
    return {
        "message": "Incident updated",
        "incident_id": incident_id,
        "status": incident.status,
    }

class RateConfigBody(BaseModel):
    ride_type: str = "local"
    vehicle_category: str = "sedan"
    base_fare: float = 50.0
    per_km: float = 14.0
    per_minute: float = 1.0
    tax_rate: float = 0.05
    surge_max: float = 3.0


@router.get("/rates")
async def get_rates():
    configs = await RateConfig.find().sort("vehicle_category").to_list()
    return [
        {
            "ride_type": c.ride_type,
            "vehicle_category": c.vehicle_category or "sedan",
            "base_fare": c.base_fare,
            "per_km": c.per_km,
            "per_minute": c.per_minute,
            "tax_rate": c.tax_rate,
            "surge_max": c.surge_max,
            "updated_at": c.updated_at,
        }
        for c in configs
    ]


@router.patch("/commission")
async def update_commission_config(data: CommissionConfigBody):
    _validate_commission(data.commission_type, data.commission_value)
    config = await get_system_config()
    config.commission_type = data.commission_type
    config.commission_value = data.commission_value
    if data.city_distance_threshold_km is not None:
        if data.city_distance_threshold_km <= 0:
            raise HTTPException(
                status_code=400, detail="Distance threshold must be positive"
            )
        config.city_distance_threshold_km = data.city_distance_threshold_km
    config.updated_at = datetime.utcnow()
    await config.save()
    return {"message": "Commission settings updated"}


class BannerBody(BaseModel):
    title: Optional[str] = None
    subtitle: Optional[str] = None
    image_url: Optional[str] = None
    show_to_customers: Optional[bool] = None
    show_to_drivers: Optional[bool] = None
    order: Optional[int] = None


@router.get("/banners")
async def list_banners():
    banners = await Banner.find().sort("order").to_list()
    return [
        {
            "id": str(b.id),
            "title": b.title,
            "subtitle": b.subtitle,
            "image_url": b.image_url,
            "show_to_customers": b.show_to_customers,
            "show_to_drivers": b.show_to_drivers,
            "order": b.order,
            "created_at": b.created_at,
        }
        for b in banners
    ]


@router.post("/banners")
async def create_banner(data: BannerBody):
    has_text = bool((data.title or "").strip() or (data.subtitle or "").strip())
    if not has_text and not (data.image_url or "").strip():
        raise HTTPException(
            status_code=400,
            detail="Add a title, subtitle or image for the banner",
        )
    b = Banner(
        title=data.title.strip() if data.title else None,
        subtitle=data.subtitle,
        image_url=data.image_url,
        show_to_customers=(
            data.show_to_customers if data.show_to_customers is not None else True
        ),
        show_to_drivers=(
            data.show_to_drivers if data.show_to_drivers is not None else True
        ),
        order=data.order or 0,
    )
    await b.insert()
    return {"message": "Banner created", "id": str(b.id)}


@router.patch("/banners/{banner_id}")
async def update_banner(banner_id: str, data: BannerBody):
    try:
        b = await Banner.get(PydanticObjectId(banner_id))
    except Exception:
        b = None
    if b is None:
        raise HTTPException(status_code=404, detail="Banner not found")
    if data.title is not None: b.title = data.title
    if data.subtitle is not None: b.subtitle = data.subtitle
    if data.image_url is not None: b.image_url = data.image_url
    if data.show_to_customers is not None: b.show_to_customers = data.show_to_customers
    if data.show_to_drivers is not None: b.show_to_drivers = data.show_to_drivers
    if data.order is not None: b.order = data.order
    b.updated_at = datetime.utcnow()
    await b.save()
    return {"message": "Banner updated", "id": banner_id}

@router.delete("/banners/{banner_id}")
async def delete_banner(banner_id: str):
    try:
        b = await Banner.get(PydanticObjectId(banner_id))
    except Exception:
        b = None
    if b is None:
        raise HTTPException(status_code=404, detail="Banner not found")
    await b.delete()
    return {"message": "Banner deleted", "id": banner_id}


class PromoBody(BaseModel):
    code: str
    type: str = "percent"
    value: float = 10.0
    min_fare: float = 0.0
    max_discount: float = 0.0
    usage_limit: int = 0
    per_user_limit: int = 1
    expires_at: Optional[datetime] = None
    active: bool = True

@router.get("/promos")
async def list_promos(
    search: Optional[str] = None,
    page: Optional[int] = None,
    limit: Optional[int] = None,
):
    conditions = []
    if search:
        conditions.append(
            {"code": {"$regex": search, "$options": "i"}}
        )

    def serialize(p):
        return {
            "id": str(p.id),
            "code": p.code,
            "type": p.type,
            "value": p.value,
            "min_fare": p.min_fare,
            "max_discount": p.max_discount,
            "usage_limit": p.usage_limit,
            "per_user_limit": p.per_user_limit,
            "expires_at": p.expires_at,
            "active": p.active,
            "created_at": p.created_at,
        }

    query = PromoCode.find(*conditions).sort("-created_at")
    if page is not None:
        return await paginated(query, page, limit, serialize)
    promos = await query.to_list()
    return [serialize(p) for p in promos]

@router.post("/promos")
async def create_promo(data: PromoBody):
    code = data.code.strip().upper()
    existing = await PromoCode.find_one(PromoCode.code == code)
    if existing:
        raise HTTPException(status_code=400, detail="Promo code already exists")
    p = PromoCode(**{**data.model_dump(), "code": code})
    await p.insert()
    return {"message": "Promo created", "id": str(p.id)}

@router.patch("/promos/{promo_id}")
async def update_promo(promo_id: str, data: PromoBody):
    try:
        p = await PromoCode.get(PydanticObjectId(promo_id))
    except Exception:
        p = None
    if p is None:
        raise HTTPException(status_code=404, detail="Promo not found")
    for k, v in data.model_dump(exclude_unset=True).items():
        if hasattr(p, k):
            setattr(p, k, v)
    p.code = p.code.strip().upper()
    p.updated_at = datetime.utcnow()
    await p.save()
    return {"message": "Promo updated", "id": promo_id}

@router.delete("/promos/{promo_id}")
async def delete_promo(promo_id: str):
    try:
        p = await PromoCode.get(PydanticObjectId(promo_id))
    except Exception:
        p = None
    if p is None:
        raise HTTPException(status_code=404, detail="Promo not found")
    await p.delete()
    return {"message": "Promo deleted", "id": promo_id}

@router.post("/seed-admin")
async def seed_admin():
    existing = await Admin.find_one(Admin.email == "admin@sopzy.local")
    if not existing:
        admin = Admin(
            name="Admin",
            email="admin@sopzy.local",
            password_hash=get_password_hash("admin123"),
            role="super_admin",
        )
        await admin.insert()
        return {"message": "Admin created: admin@sopzy.local / admin123"}
    return {"message": "Admin already exists"}
