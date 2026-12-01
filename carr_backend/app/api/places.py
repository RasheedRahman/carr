from fastapi import APIRouter, Depends, Query

from app.api.auth import get_current_customer
from app.models import Customer
from app.services.places_service import reverse_geocode, search_places

router = APIRouter(prefix="/places", tags=["places"])


@router.get("/search")
async def places_search(
    q: str = Query(..., min_length=2),
    customer: Customer = Depends(get_current_customer),
):
    return {"results": await search_places(q)}


@router.get("/reverse")
async def places_reverse(
    lat: float,
    lng: float,
    customer: Customer = Depends(get_current_customer),
):
    return await reverse_geocode(lat, lng)
