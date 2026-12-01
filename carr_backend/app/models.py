from datetime import datetime
from typing import Any, Optional, List, Dict
from beanie import Document, Link
from pydantic import BaseModel, Field
from enum import Enum

VEHICLE_CATEGORIES = ("bike", "auto", "mini", "sedan", "suv")
VEHICLE_CATEGORY_LABELS = {"bike": "Bike", "auto": "Auto", "mini": "Mini", "sedan": "Sedan", "suv": "SUV"}
RIDE_TYPES = ("local", "city_to_city")
APPROVAL_STATUSES = ("pending", "approved", "rejected")
COMMISSION_TYPES = ("percent", "fixed", "none")


def vehicle_type_label(category: str) -> str:
    return VEHICLE_CATEGORY_LABELS.get(category, "Sedan")

class RideStatus(str, Enum):
    SCHEDULED = "scheduled"
    PENDING = "pending"
    ACCEPTED = "accepted"
    PICKED_UP = "picked_up"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    CANCELLED = "cancelled"

class PaymentMethod(str, Enum):
    CASH = "cash"
    UPI = "upi"
    CARD = "card"
    WALLET = "wallet"

class IncidentStatus(str, Enum):
    OPEN = "open"
    RESOLVED = "resolved"

class SavedPlace(BaseModel):
    label: str
    lat: float
    lng: float
    type: str = "other"

class Customer(Document):
    name: str
    email: str
    phone: str
    password_hash: str
    profile_picture_url: Optional[str] = None
    total_rides: int = 0
    total_spent: float = 0.0
    wallet_balance: float = 0.0
    rating: float = 5.0
    is_active: bool = True
    saved_places: List[SavedPlace] = Field(default_factory=list)
    created_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "customers"

class Company(Document):
    name: str
    code: str
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    address: Optional[str] = None
    is_active: bool = True
    allow_driver_rates: bool = True
    rate_card: Dict[str, Dict[str, float]] = Field(default_factory=dict)
    commission_type: str = "percent"
    commission_value: float = 10.0
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "companies"

class Driver(Document):
    name: str
    phone: str
    email: str
    password_hash: Optional[str] = None
    vehicle_type: str = "sedan"
    vehicle_category: str = "sedan"
    vehicle_number: str
    license_number: str
    company_id: Optional[str] = None
    approval_status: str = "approved"
    rejection_reason: Optional[str] = None
    is_active: bool = True
    is_available: bool = True
    rating: float = 5.0
    total_rides: int = 0
    total_earnings: float = 0.0
    wallet_balance: float = 0.0
    profile_picture_url: Optional[str] = None
    last_lat: Optional[float] = None
    last_lng: Optional[float] = None
    last_location_at: Optional[datetime] = None
    # Per-driver rate settings (each driver fixes their own)
    rate_base_fare_local: Optional[float] = None
    rate_per_km_local: Optional[float] = None
    rate_per_min_local: Optional[float] = None
    rate_surge_max_local: Optional[float] = None
    rate_base_fare_city: Optional[float] = None
    rate_per_km_city: Optional[float] = None
    rate_per_min_city: Optional[float] = None
    rate_surge_max_city: Optional[float] = None
    # Effective rate card keyed like "bike_local" / "auto_city_to_city".
    rate_card: Dict[str, Dict[str, float]] = Field(default_factory=dict)
    # Optional commission override for this driver (percent | fixed | none).
    commission_type: Optional[str] = None
    commission_value: Optional[float] = None
    # Tax is admin-controlled (government rate), drivers do not edit
    created_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "drivers"

class Admin(Document):
    name: str
    email: str
    password_hash: str
    role: str = "super_admin"
    company_id: Optional[str] = None
    is_active: bool = True
    created_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "admins"

class SystemConfig(Document):
    key: str = "global"
    commission_type: str = "percent"
    commission_value: float = 15.0
    city_distance_threshold_km: float = 25.0
    auto_classify_ride_type: bool = True
    driver_approval_required: bool = True
    updated_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "system_config"

class Ride(Document):
    customer: Link[Customer]
    driver: Optional[Link[Driver]] = None
    pickup_location: str
    drop_location: str
    pickup_title: Optional[str] = None
    drop_title: Optional[str] = None
    pickup_lat: Optional[float] = None
    pickup_lng: Optional[float] = None
    drop_lat: Optional[float] = None
    drop_lng: Optional[float] = None
    driver_lat: Optional[float] = None
    driver_lng: Optional[float] = None
    driver_location_at: Optional[datetime] = None
    ride_type: str = "local"
    vehicle_category: str = "sedan"
    company_id: Optional[str] = None
    source: str = "carr_app"
    assignment_type: str = "auto"
    rate_source: Optional[str] = None
    rate_snapshot: Optional[Dict[str, Any]] = None
    commission_type: Optional[str] = None
    commission_value: Optional[float] = None
    commission_base: float = 0.0
    commission_amount: float = 0.0
    commission_source: Optional[str] = None
    driver_earning: float = 0.0
    assigned_by: Optional[str] = None
    estimated_fare: float = 0.0
    final_fare: float = 0.0
    base_fare: float = 0.0
    distance_fare: float = 0.0
    time_fare: float = 0.0
    surge_multiplier: float = 1.0
    taxes: float = 0.0
    cancellation_fee: float = 0.0
    cancellation_fee_paid: bool = False
    distance_km: Optional[float] = None
    duration_minutes: Optional[int] = None
    status: RideStatus = RideStatus.PENDING
    payment_method: PaymentMethod = PaymentMethod.CASH
    is_paid: bool = False
    awaiting_payment: bool = False
    ride_pin: Optional[str] = None
    pin_verified: bool = False
    scheduled_for: Optional[datetime] = None
    accepted_at: Optional[datetime] = None
    ride_time: Optional[datetime] = None
    completed_at: Optional[datetime] = None
    cancelled_by: Optional[str] = None
    cancellation_reason: Optional[str] = None
    dispatch_driver_ids: List[str] = Field(default_factory=list)
    declined_driver_ids: List[str] = Field(default_factory=list)
    dispatch_expires_at: Optional[datetime] = None
    dispatch_wave: int = 0
    dispatch_radius_km: Optional[float] = None
    target_driver_id: Optional[str] = None
    offered_fare: Optional[float] = None
    auto_match: Optional[bool] = False
    fare_status: Optional[str] = None
    share_token: Optional[str] = None
    share_token_expires_at: Optional[datetime] = None
    stream_started_at: Optional[datetime] = None
    stream_ended_at: Optional[datetime] = None
    driver_rating: Optional[int] = None
    driver_review: Optional[str] = None
    customer_rating: Optional[int] = None
    customer_review: Optional[str] = None
    notes: Optional[str] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "rides"

class WalletTransaction(Document):
    user_type: str
    user_id: str
    amount: float
    kind: str
    description: str
    balance_after: float
    ride_id: Optional[str] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "wallet_transactions"

class RateConfig(Document):
    ride_type: str = "local"
    vehicle_category: str = "sedan"
    base_fare: float = 50.0
    per_km: float = 14.0
    per_minute: float = 1.0
    tax_rate: float = 0.05
    surge_max: float = 3.0
    updated_at: datetime = Field(default_factory=datetime.utcnow)

    class Settings:
        name = "rate_configs"

class PromoCode(Document):
    code: str
    type: str = "percent"
    value: float = 10.0
    min_fare: float = 0.0
    max_discount: float = 0.0
    usage_limit: int = 0
    per_user_limit: int = 1
    expires_at: Optional[datetime] = None
    active: bool = True
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
    class Settings:
        name = "promo_codes"

class Banner(Document):
    title: Optional[str] = None
    subtitle: Optional[str] = None
    image_url: Optional[str] = None
    show_to_customers: bool = True
    show_to_drivers: bool = True
    order: int = 0
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)
    class Settings:
        name = "banners"

class IncidentReport(Document):
    ride_id: Optional[str] = None
    customer_id: Optional[str] = None
    driver_id: Optional[str] = None
    customer_name: Optional[str] = None
    driver_name: Optional[str] = None
    type: str = "sos"
    description: Optional[str] = None
    lat: Optional[float] = None
    lng: Optional[float] = None
    status: IncidentStatus = IncidentStatus.OPEN
    resolution_notes: Optional[str] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    resolved_at: Optional[datetime] = None

    class Settings:
        name = "incident_reports"
