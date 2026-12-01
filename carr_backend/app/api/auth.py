from fastapi import APIRouter, HTTPException, status, Depends, Request
from datetime import datetime, timedelta
from typing import Optional
from pydantic import BaseModel
from beanie import PydanticObjectId
from jose import JWTError, jwt
from passlib.context import CryptContext
from fastapi.security import OAuth2PasswordBearer, OAuth2PasswordRequestForm
from app.config import settings
from app.models import (
    Admin,
    Company,
    Customer,
    Driver,
    Ride,
    RideStatus,
    VEHICLE_CATEGORIES,
    vehicle_type_label,
)
from app.services.uploads import save_image_upload

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/auth/token")

router = APIRouter(prefix="/auth", tags=["auth"])

class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"

class CustomerRegister(BaseModel):
    name: str
    email: str
    phone: str
    password: str

class DriverRegister(BaseModel):
    name: str
    email: str
    phone: str
    password: str
    vehicle_type: Optional[str] = None
    vehicle_category: str = "sedan"
    vehicle_number: str
    license_number: str

class AdminLogin(BaseModel):
    email: str
    password: str

class CustomerUpdate(BaseModel):
    name: Optional[str] = None
    phone: Optional[str] = None
    profile_picture_url: Optional[str] = None

async def _register_payload(request: Request):
    content_type = request.headers.get("content-type", "")
    if content_type.startswith("multipart/form-data"):
        form = await request.form()
        fields: dict = {}
        picture = None
        for key, value in form.items():
            if key == "profile_picture" and getattr(value, "filename", None):
                picture = await save_image_upload(value, request)
            else:
                fields[key] = str(value)
        return fields, picture
    payload = await request.json()
    return payload, None


def verify_password(plain, hashed):
    return pwd_context.verify(plain, hashed)

def get_password_hash(password):
    return pwd_context.hash(password)

async def get_current_admin(token: str = Depends(oauth2_scheme)) -> Admin:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid admin authentication",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        email: str = payload.get("sub")
        if email is None or payload.get("type") != "admin":
            raise credentials_exception
        admin = await Admin.find_one(Admin.email == email)
        if admin is None or not admin.is_active:
            raise credentials_exception
        return admin
    except JWTError:
        raise credentials_exception


async def get_super_admin(admin: Admin = Depends(get_current_admin)) -> Admin:
    if (admin.role or "") not in ("super_admin", "admin"):
        raise HTTPException(status_code=403, detail="Super admin access required")
    return admin


async def get_company_admin(admin: Admin = Depends(get_current_admin)) -> Admin:
    if admin.role != "company_admin" or not admin.company_id:
        raise HTTPException(status_code=403, detail="Company admin access required")
    try:
        company = await Company.get(PydanticObjectId(admin.company_id))
    except Exception:
        company = None
    if company is None or not company.is_active:
        raise HTTPException(status_code=403, detail="Company is inactive")
    return admin


async def get_current_driver(token: str = Depends(oauth2_scheme)) -> Driver:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid driver authentication",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        email: str = payload.get("sub")
        if email is None or payload.get("type") != "driver":
            raise credentials_exception
        driver = await Driver.find_one(Driver.email == email)
        if driver is None or not driver.is_active:
            raise credentials_exception
        if (driver.approval_status or "approved") != "approved":
            raise HTTPException(
                status_code=403,
                detail="Driver account is pending approval",
            )
        return driver
    except JWTError:
        raise credentials_exception


async def get_current_customer(token: str = Depends(oauth2_scheme)) -> Customer:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid authentication credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        email: str = payload.get("sub")
        if email is None:
            raise credentials_exception
        customer = await Customer.find_one(Customer.email == email)
        if customer is None:
            raise credentials_exception
        return customer
    except JWTError:
        raise credentials_exception

def create_access_token(data: dict, expires_delta: Optional[timedelta] = None):
    to_encode = data.copy()
    expire = datetime.utcnow() + (expires_delta or timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES))
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)

@router.post("/register/customer")
async def register_customer(request: Request):
    data, picture_url = await _register_payload(request)
    try:
        payload = CustomerRegister(**data)
    except Exception:
        raise HTTPException(status_code=422, detail="Invalid registration data")
    existing = await Customer.find_one(Customer.email == payload.email)
    if existing:
        raise HTTPException(status_code=400, detail="Email already registered")
    customer = Customer(
        name=payload.name,
        email=payload.email,
        phone=payload.phone,
        password_hash=get_password_hash(payload.password),
        profile_picture_url=picture_url,
    )
    await customer.insert()
    return {"message": "Customer registered", "id": str(customer.id), "name": customer.name}

@router.post("/register/driver")
async def register_driver(request: Request):
    data, picture_url = await _register_payload(request)
    try:
        payload = DriverRegister(**data)
    except Exception:
        raise HTTPException(status_code=422, detail="Invalid registration data")
    existing = await Driver.find_one(Driver.email == payload.email)
    if existing:
        raise HTTPException(status_code=400, detail="Email already registered")
    category = (payload.vehicle_category or "sedan").strip().lower()
    if category not in VEHICLE_CATEGORIES:
        raise HTTPException(status_code=400, detail="Invalid vehicle category")
    driver = Driver(
        name=payload.name,
        email=payload.email,
        phone=payload.phone,
        password_hash=get_password_hash(payload.password),
        vehicle_type=payload.vehicle_type or vehicle_type_label(category),
        vehicle_category=category,
        vehicle_number=payload.vehicle_number,
        license_number=payload.license_number,
        approval_status="pending",
        is_active=True,
        is_available=False,
        rating=5.0,
        profile_picture_url=picture_url,
    )
    await driver.insert()
    return {
        "message": "Driver registered. Awaiting admin approval.",
        "id": str(driver.id),
        "name": driver.name,
        "approval_status": driver.approval_status,
    }

@router.post("/token")
async def login_for_access_token(form_data: OAuth2PasswordRequestForm = Depends()):
    customer = await Customer.find_one(Customer.email == form_data.username)
    if customer and verify_password(form_data.password, customer.password_hash):
        token = create_access_token({"sub": customer.email, "type": "customer", "id": str(customer.id)})
        return Token(access_token=token)
    admin = await Admin.find_one(Admin.email == form_data.username)
    if admin and verify_password(form_data.password, admin.password_hash):
        if not admin.is_active:
            raise HTTPException(status_code=403, detail="Admin account is disabled")
        token = create_access_token({"sub": admin.email, "type": "admin", "id": str(admin.id)})
        return Token(access_token=token)
    driver = await Driver.find_one(Driver.email == form_data.username)
    if driver and verify_password(form_data.password, driver.password_hash):
        if not driver.is_active:
            raise HTTPException(status_code=403, detail="Driver account is disabled")
        if (driver.approval_status or "approved") != "approved":
            raise HTTPException(status_code=403, detail="Driver account is pending approval")
        token = create_access_token({"sub": driver.email, "type": "driver", "id": str(driver.id)})
        return Token(access_token=token)
    raise HTTPException(status_code=401, detail="Incorrect credentials")

@router.post("/login/admin")
async def admin_login(data: AdminLogin):
    admin = await Admin.find_one(Admin.email == data.email)
    if not admin or not verify_password(data.password, admin.password_hash):
        raise HTTPException(status_code=401, detail="Invalid admin credentials")
    if not admin.is_active:
        raise HTTPException(status_code=403, detail="Admin account is disabled")
    company = None
    if admin.company_id:
        try:
            company = await Company.get(PydanticObjectId(admin.company_id))
        except Exception:
            company = None
    if admin.role == "company_admin" and (company is None or not company.is_active):
        raise HTTPException(status_code=403, detail="Company is inactive")
    token = create_access_token(
        {
            "sub": admin.email,
            "type": "admin",
            "id": str(admin.id),
            "role": admin.role,
            "company_id": admin.company_id,
        }
    )
    return {
        "access_token": token,
        "token_type": "bearer",
        "admin_id": str(admin.id),
        "role": "super_admin" if admin.role == "admin" else admin.role,
        "name": admin.name,
        "company_id": admin.company_id,
        "company_name": company.name if company else None,
    }


@router.get("/me")
async def auth_me(admin: Admin = Depends(get_current_admin)):
    company = None
    if admin.company_id:
        try:
            company = await Company.get(PydanticObjectId(admin.company_id))
        except Exception:
            company = None
    return {
        "id": str(admin.id),
        "name": admin.name,
        "email": admin.email,
        "role": "super_admin" if admin.role == "admin" else admin.role,
        "company_id": admin.company_id,
        "company_name": company.name if company else None,
        "is_active": admin.is_active,
    }
