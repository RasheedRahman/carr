from fastapi import APIRouter, Depends, Query
from typing import List, Optional
from datetime import datetime
from app.models import Customer, Driver, Ride, Admin, RideStatus, PaymentMethod
from app.api.auth import get_current_customer
from app.services.wallet import wallet_summary
from pydantic import BaseModel

router = APIRouter(prefix="/customers", tags=["customers"])

@router.get("/me")
async def get_me(customer: Customer = Depends(get_current_customer)):
    return {
        "id": str(customer.id),
        "name": customer.name,
        "email": customer.email,
        "phone": customer.phone,
        "total_rides": customer.total_rides,
        "total_spent": customer.total_spent,
        "wallet_balance": customer.wallet_balance,
        "rating": customer.rating,
        "profile_picture_url": customer.profile_picture_url,
        "is_active": customer.is_active,
        "created_at": customer.created_at,
    }


@router.get("/me/wallet")
async def get_my_wallet(customer: Customer = Depends(get_current_customer)):
    return await wallet_summary("customer", str(customer.id), customer.wallet_balance)

@router.patch("/me")
async def update_me(
    name: Optional[str] = None,
    phone: Optional[str] = None,
    profile_picture_url: Optional[str] = None,
    customer: Customer = Depends(get_current_customer),
):
    if name is not None:
        customer.name = name
    if phone is not None:
        customer.phone = phone
    if profile_picture_url is not None:
        customer.profile_picture_url = profile_picture_url
    await customer.save()
    return {"message": "Profile updated", "id": str(customer.id)}

class SavedPlaceCreate(BaseModel):
    label: str
    lat: float
    lng: float
    type: str = "other"

@router.get("/me/saved-places")
async def get_saved_places(customer: Customer = Depends(get_current_customer)):
    return [{"label": p.label, "lat": p.lat, "lng": p.lng, "type": p.type} for p in customer.saved_places]

@router.post("/me/saved-places")
async def add_saved_place(data: SavedPlaceCreate, customer: Customer = Depends(get_current_customer)):
    from app.models import SavedPlace
    customer.saved_places.append(SavedPlace(**data.dict()))
    if len(customer.saved_places) > 5:
        customer.saved_places = customer.saved_places[-5:]
    await customer.save()
    return {"message": "Saved place added", "count": len(customer.saved_places)}
