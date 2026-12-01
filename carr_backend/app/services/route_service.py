"""Road distance/ETA: Google Distance Matrix, OSRM (OSM), then Haversine."""

import math
import time
from typing import Any

import httpx

from app.config import settings

_CACHE: dict[str, tuple[float, dict[str, Any]]] = {}
_CACHE_TTL = 120.0
_CACHE_CAP = 256
_TIMEOUT = 8.0
_USER_AGENT = "CarrApp/1.0 (local dev)"


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    radius = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lng = math.radians(lng2 - lng1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(d_lng / 2) ** 2
    )
    return 2 * radius * math.asin(math.sqrt(a))


def _cache_get(key: str) -> dict[str, Any] | None:
    hit = _CACHE.get(key)
    if hit is None:
        return None
    expires, value = hit
    if time.monotonic() > expires:
        _CACHE.pop(key, None)
        return None
    return value


def _cache_set(key: str, value: dict[str, Any]) -> None:
    while len(_CACHE) >= _CACHE_CAP:
        _CACHE.pop(next(iter(_CACHE)), None)
    _CACHE[key] = (time.monotonic() + _CACHE_TTL, value)


def _result(distance_km: float, duration_min: float, provider: str) -> dict[str, Any]:
    return {
        "distance_km": round(max(distance_km, 0), 2),
        "duration_min": max(1, int(round(duration_min))),
        "provider": provider,
    }


async def _google_route(
    flat: float, flng: float, tlat: float, tlng: float
) -> dict[str, Any]:
    key = settings.GOOGLE_MAPS_API_KEY or ""
    if not key:
        raise RuntimeError("Google key missing")
    async with httpx.AsyncClient(timeout=_TIMEOUT) as client:
        response = await client.get(
            "https://maps.googleapis.com/maps/api/distancematrix/json",
            params={
                "origins": f"{flat:.6f},{flng:.6f}",
                "destinations": f"{tlat:.6f},{tlng:.6f}",
                "mode": "driving",
                "key": key,
            },
        )
    if response.status_code != 200:
        raise RuntimeError(f"Google {response.status_code}")
    payload = response.json()
    if payload.get("status") != "OK":
        raise RuntimeError(f"Google {payload.get('status')}")
    element = payload["rows"][0]["elements"][0]
    if element.get("status") != "OK":
        raise RuntimeError("Google element not OK")
    distance_km = element["distance"]["value"] / 1000.0
    duration_min = element["duration"]["value"] / 60.0
    return _result(distance_km, duration_min, "google")


async def _osrm_route(
    flat: float, flng: float, tlat: float, tlng: float
) -> dict[str, Any]:
    base = (settings.OSRM_BASE_URL or "").rstrip("/")
    if not base:
        raise RuntimeError("OSRM disabled")
    url = f"{base}/route/v1/driving/{flng:.6f},{flat:.6f};{tlng:.6f},{tlat:.6f}"
    async with httpx.AsyncClient(
        timeout=_TIMEOUT, headers={"User-Agent": _USER_AGENT}
    ) as client:
        response = await client.get(url, params={"overview": "false"})
    if response.status_code != 200:
        raise RuntimeError(f"OSRM {response.status_code}")
    payload = response.json()
    routes = payload.get("routes") or []
    if not routes:
        raise RuntimeError("OSRM no route")
    distance_km = float(routes[0]["distance"]) / 1000.0
    duration_min = float(routes[0]["duration"]) / 60.0
    return _result(distance_km, duration_min, "osrm")


async def _osrm_geometry(
    flat: float, flng: float, tlat: float, tlng: float
) -> dict[str, Any]:
    base = (settings.OSRM_BASE_URL or "").rstrip("/")
    if not base:
        raise RuntimeError("OSRM disabled")
    url = f"{base}/route/v1/driving/{flng:.6f},{flat:.6f};{tlng:.6f},{tlat:.6f}"
    async with httpx.AsyncClient(
        timeout=_TIMEOUT, headers={"User-Agent": _USER_AGENT}
    ) as client:
        response = await client.get(
            url, params={"overview": "full", "geometries": "geojson"}
        )
    if response.status_code != 200:
        raise RuntimeError(f"OSRM {response.status_code}")
    payload = response.json()
    routes = payload.get("routes") or []
    if not routes:
        raise RuntimeError("OSRM no route")
    route = routes[0]
    coords = ((route.get("geometry") or {}).get("coordinates")) or []
    points = [
        [float(item[1]), float(item[0])]
        for item in coords
        if isinstance(item, list) and len(item) >= 2
    ]
    if len(points) < 2:
        raise RuntimeError("OSRM no geometry")
    return {
        "points": points,
        "distance_km": round(float(route["distance"]) / 1000.0, 2),
        "duration_min": max(1, int(round(float(route["duration"]) / 60.0))),
        "provider": "osrm",
    }


async def route_geometry(
    flat: float, flng: float, tlat: float, tlng: float
) -> dict[str, Any]:
    key = f"geom:{flat:.5f},{flng:.5f}->{tlat:.5f},{tlng:.5f}"
    cached = _cache_get(key)
    if cached is not None:
        return cached
    try:
        value = await _osrm_geometry(flat, flng, tlat, tlng)
        _cache_set(key, value)
        return value
    except Exception:
        pass
    km = haversine_km(flat, flng, tlat, tlng)
    value = {
        "points": [[flat, flng], [tlat, tlng]],
        "distance_km": round(max(km, 0), 2),
        "duration_min": max(1, int(round((km / 25.0) * 60.0))),
        "provider": "haversine",
    }
    _cache_set(key, value)
    return value


def split_route_at(
    points: list[list[float]], lat: float, lng: float
) -> tuple[list[list[float]], list[list[float]]]:
    if len(points) < 2:
        return [], points
    index = min(
        range(len(points)),
        key=lambda i: haversine_km(points[i][0], points[i][1], lat, lng),
    )
    travelled = points[: index + 1]
    remaining = points[index:]
    return travelled, remaining



async def route_between(
    flat: float, flng: float, tlat: float, tlng: float
) -> dict[str, Any]:
    key = f"{flat:.5f},{flng:.5f}->{tlat:.5f},{tlng:.5f}"
    cached = _cache_get(key)
    if cached is not None:
        return cached

    if settings.GOOGLE_MAPS_API_KEY:
        try:
            value = await _google_route(flat, flng, tlat, tlng)
            _cache_set(key, value)
            return value
        except Exception:
            pass
    try:
        value = await _osrm_route(flat, flng, tlat, tlng)
        _cache_set(key, value)
        return value
    except Exception:
        pass

    km = haversine_km(flat, flng, tlat, tlng)
    value = _result(km, (km / 25.0) * 60.0, "haversine")
    _cache_set(key, value)
    return value


FARE_CONFIG = {
    "bike": {
        "local": {"base_fare": 20.0, "per_km": 6.0, "per_minute": 0.5},
    },
    "auto": {
        "local": {"base_fare": 30.0, "per_km": 10.0, "per_minute": 0.8},
    },
    "mini": {
        "local": {"base_fare": 40.0, "per_km": 12.0, "per_minute": 0.9},
        "city_to_city": {"base_fare": 120.0, "per_km": 15.0, "per_minute": 1.3},
    },
    "sedan": {
        "local": {"base_fare": 50.0, "per_km": 14.0, "per_minute": 1.0},
        "city_to_city": {"base_fare": 150.0, "per_km": 18.0, "per_minute": 1.5},
    },
    "suv": {
        "local": {"base_fare": 80.0, "per_km": 17.0, "per_minute": 1.3},
        "city_to_city": {"base_fare": 200.0, "per_km": 22.0, "per_minute": 1.8},
    },
}
_TAX_RATE = 0.05
MIN_FARE = 20.0


def _round_money(value: float) -> float:
    return float(round(value, 2))


def fare_breakdown(
    distance_km: float,
    duration_min: float,
    ride_type: str,
    surge_multiplier: float = 1.0,
    custom_base_fare: float | None = None,
    custom_per_km: float | None = None,
    custom_per_minute: float | None = None,
    vehicle_category: str = "sedan",
) -> dict[str, Any]:
    category_config = FARE_CONFIG.get(vehicle_category) or FARE_CONFIG["sedan"]
    config = category_config.get(ride_type) or category_config["local"]
    surge = max(1.0, min(float(surge_multiplier), 3.0))
    distance_km = max(0.0, float(distance_km))
    duration_min = max(0.0, float(duration_min))
    base_fare = (
        float(custom_base_fare)
        if custom_base_fare is not None
        else config["base_fare"]
    )
    per_km = (
        float(custom_per_km) if custom_per_km is not None else config["per_km"]
    )
    per_minute = (
        float(custom_per_minute)
        if custom_per_minute is not None
        else config["per_minute"]
    )
    distance_fare = per_km * distance_km
    time_fare = per_minute * duration_min
    subtotal = (base_fare + distance_fare + time_fare) * surge
    taxes = subtotal * _TAX_RATE
    total = max(MIN_FARE, round((subtotal + taxes) / 5.0) * 5.0)
    return {
        "base_fare": _round_money(base_fare),
        "distance_fare": _round_money(distance_fare),
        "time_fare": _round_money(time_fare),
        "surge_multiplier": surge,
        "taxes": _round_money(taxes),
        "tax_rate": _TAX_RATE,
        "subtotal": _round_money(subtotal),
        "total_fare": float(total),
        "currency": "INR",
        "ride_type": ride_type,
        "vehicle_category": vehicle_category,
        "rate_config": {
            "base_fare": _round_money(base_fare),
            "per_km": _round_money(per_km),
            "per_minute": _round_money(per_minute),
        },
    }


def fare_breakdown_for_driver(
    driver: Any,
    distance_km: float,
    duration_min: float,
    ride_type: str,
    vehicle_category: str = "sedan",
) -> dict[str, Any]:
    city = ride_type == "city_to_city"
    return fare_breakdown(
        distance_km,
        duration_min,
        ride_type,
        custom_base_fare=getattr(
            driver, "rate_base_fare_city" if city else "rate_base_fare_local"
        ),
        custom_per_km=getattr(
            driver, "rate_per_km_city" if city else "rate_per_km_local"
        ),
        custom_per_minute=getattr(
            driver, "rate_per_min_city" if city else "rate_per_min_local"
        ),
        vehicle_category=vehicle_category,
    )


def fare_estimate(
    distance_km: float,
    ride_type: str,
    duration_min: float = 0.0,
    vehicle_category: str = "sedan",
) -> float:
    return fare_breakdown(
        distance_km, duration_min, ride_type, vehicle_category=vehicle_category
    )["total_fare"]
