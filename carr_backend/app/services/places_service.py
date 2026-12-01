"""Google Places/Geocoding lookups with a Nominatim (OpenStreetMap) fallback."""

from typing import Any

import httpx

from app.config import settings

_GOOGLE_PLACES_URL = "https://places.googleapis.com/v1/places:searchText"
_GOOGLE_GEOCODE_URL = "https://maps.googleapis.com/maps/api/geocode/json"
_NOMINATIM_SEARCH_URL = "https://nominatim.openstreetmap.org/search"
_NOMINATIM_REVERSE_URL = "https://nominatim.openstreetmap.org/reverse"
_TIMEOUT = 8.0
_USER_AGENT = "CarrApp/1.0 (local dev)"


def _key() -> str:
    return settings.GOOGLE_MAPS_API_KEY or ""


def _place_rows(payload: dict[str, Any]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for place in payload.get("places") or []:
        location = place.get("location") or {}
        lat = location.get("latitude")
        lng = location.get("longitude")
        if lat is None or lng is None:
            continue
        subtitle = (place.get("formattedAddress") or "").strip()
        label = ((place.get("displayName") or {}).get("text") or "").strip()
        if not label and subtitle:
            label = subtitle.split(",")[0].strip()
        rows.append(
            {
                "label": label or subtitle,
                "subtitle": subtitle or label,
                "lat": float(lat),
                "lng": float(lng),
            }
        )
    return rows


def _geocode_row(payload: dict[str, Any], lat: float, lng: float) -> dict[str, Any]:
    results = payload.get("results") or []
    if not results:
        return {"label": "", "subtitle": "", "lat": lat, "lng": lng}
    result = results[0]
    components: dict[str, str] = {}
    for component in result.get("address_components") or []:
        name = (component.get("long_name") or "").strip()
        for kind in component.get("types") or []:
            if name and kind not in components:
                components[kind] = name
    label = ""
    for kind in (
        "sublocality_level_1",
        "sublocality",
        "neighborhood",
        "locality",
        "administrative_area_level_2",
        "route",
    ):
        if components.get(kind):
            label = components[kind]
            break
    subtitle = (result.get("formatted_address") or "").strip()
    if not label and subtitle:
        label = subtitle.split(",")[0].strip()
    return {"label": label, "subtitle": subtitle or label, "lat": lat, "lng": lng}


async def _google_search(q: str) -> list[dict[str, Any]]:
    key = _key()
    if not key:
        raise RuntimeError("Google key missing")
    async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
        response = await client.post(
            _GOOGLE_PLACES_URL,
            headers={
                "Content-Type": "application/json",
                "X-Goog-Api-Key": key,
                "X-Goog-FieldMask": (
                    "places.displayName,places.formattedAddress,places.location"
                ),
            },
            json={
                "textQuery": q,
                "maxResultCount": 5,
                "languageCode": "en",
                "regionCode": "IN",
            },
        )
    if response.status_code != 200:
        raise RuntimeError(f"Google Places {response.status_code}")
    return _place_rows(response.json())


async def _google_reverse(lat: float, lng: float) -> dict[str, Any]:
    key = _key()
    if not key:
        raise RuntimeError("Google key missing")
    async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
        response = await client.get(
            _GOOGLE_GEOCODE_URL,
            params={
                "latlng": f"{lat:.6f},{lng:.6f}",
                "key": key,
                "language": "en",
                "region": "in",
            },
        )
    if response.status_code != 200:
        raise RuntimeError(f"Google Geocoding {response.status_code}")
    payload = response.json()
    if payload.get("status") != "OK":
        raise RuntimeError(f"Google Geocoding {payload.get('status')}")
    return _geocode_row(payload, lat, lng)


async def _nominatim_search(q: str) -> list[dict[str, Any]]:
    async with httpx.AsyncClient(
        timeout=_TIMEOUT, headers={"User-Agent": _USER_AGENT}
    ) as client:
        response = await client.get(
            _NOMINATIM_SEARCH_URL,
            params={"q": q, "format": "json", "limit": 5, "addressdetails": 1},
        )
    if response.status_code != 200:
        return []
    rows: list[dict[str, Any]] = []
    for item in response.json():
        rows.append(
            {
                "label": item.get("name") or item.get("display_name"),
                "subtitle": item.get("display_name"),
                "lat": float(item.get("lat", 0) or 0),
                "lng": float(item.get("lon", 0) or 0),
            }
        )
    return rows


async def _nominatim_reverse(lat: float, lng: float) -> dict[str, Any]:
    async with httpx.AsyncClient(
        timeout=_TIMEOUT, headers={"User-Agent": _USER_AGENT}
    ) as client:
        response = await client.get(
            _NOMINATIM_REVERSE_URL,
            params={
                "lat": lat,
                "lon": lng,
                "format": "json",
                "zoom": 18,
                "addressdetails": 1,
            },
        )
    if response.status_code != 200:
        return {"label": "", "subtitle": "", "lat": lat, "lng": lng}
    data = response.json()
    address = data.get("address") or {}
    display = (data.get("display_name") or "").strip()
    parts = [
        address.get("road"),
        address.get("suburb") or address.get("neighbourhood"),
        address.get("city") or address.get("town") or address.get("village"),
        address.get("state"),
        address.get("country"),
    ]
    full = ", ".join([part for part in parts if part])
    label = (
        address.get("suburb")
        or address.get("neighbourhood")
        or address.get("city")
        or address.get("town")
        or address.get("village")
        or address.get("road")
        or (display.split(",")[0].strip() if display else "")
    )
    return {"label": label, "subtitle": full or display, "lat": lat, "lng": lng}


async def search_places(q: str) -> list[dict[str, Any]]:
    if not q.strip():
        return []
    try:
        rows = await _google_search(q)
        if rows:
            return rows
    except Exception:
        pass
    try:
        return await _nominatim_search(q)
    except Exception:
        return []


async def reverse_geocode(lat: float, lng: float) -> dict[str, Any]:
    try:
        row = await _google_reverse(lat, lng)
        if row["label"]:
            return row
    except Exception:
        pass
    try:
        return await _nominatim_reverse(lat, lng)
    except Exception:
        return {"label": "", "subtitle": "", "lat": lat, "lng": lng}
