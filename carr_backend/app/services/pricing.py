from typing import Any, Optional

from beanie import PydanticObjectId

from app.models import (
    COMMISSION_TYPES,
    RIDE_TYPES,
    VEHICLE_CATEGORIES,
    Company,
    Driver,
    SystemConfig,
)
from app.services import route_service

LOCAL_ONLY_CATEGORIES = frozenset({"bike", "auto"})

RATE_FIELDS = ("base_fare", "per_km", "per_minute", "surge_max")
ALLOWED_RATE_KEYS = {
    f"{category}_{ride_type}"
    for category in VEHICLE_CATEGORIES
    for ride_type in RIDE_TYPES
    if not (category in LOCAL_ONLY_CATEGORIES and ride_type == "city_to_city")
}


def normalize_category(value: Optional[str], default: str = "sedan") -> str:
    value = (value or "").strip().lower()
    return value if value in VEHICLE_CATEGORIES else default


def normalize_ride_type(value: Optional[str]) -> Optional[str]:
    value = (value or "").strip().lower()
    if value in RIDE_TYPES:
        return value
    return None


def rate_key(category: str, ride_type: str) -> str:
    return f"{normalize_category(category)}_{normalize_ride_type(ride_type) or 'local'}"


def clean_rate_card(raw: Any) -> dict:
    if not isinstance(raw, dict):
        return {}
    result: dict = {}
    for key, value in raw.items():
        if key not in ALLOWED_RATE_KEYS or not isinstance(value, dict):
            continue
        entry = {}
        for field in RATE_FIELDS:
            try:
                entry[field] = max(0.0, round(float(value.get(field, 0)), 2))
            except (TypeError, ValueError):
                entry[field] = 0.0
        if entry["base_fare"] > 0 and (entry["per_km"] > 0 or entry["per_minute"] > 0):
            result[key] = entry
    return result


def _card_entry(card: Optional[dict], category: str, ride_type: str) -> Optional[dict]:
    if not card:
        return None
    entry = card.get(rate_key(category, ride_type))
    if not isinstance(entry, dict):
        return None
    if entry.get("base_fare") is None:
        return None
    return entry


async def get_system_config() -> SystemConfig:
    config = await SystemConfig.find_one(SystemConfig.key == "global")
    if config is None:
        config = SystemConfig()
        await config.insert()
    return config


async def get_company(company_id: Optional[str]) -> Optional[Company]:
    if not company_id:
        return None
    try:
        return await Company.get(PydanticObjectId(company_id))
    except Exception:
        return None


def driver_rates_allowed(driver: Optional[Driver], company: Optional[Company]) -> bool:
    if driver is None:
        return False
    return not bool(driver.company_id)


def _entry_complete(entry) -> bool:
    if not isinstance(entry, dict):
        return False
    for field in ("base_fare", "per_km", "per_minute", "surge_max"):
        try:
            if float(entry.get(field, 0) or 0) <= 0:
                return False
        except (TypeError, ValueError):
            return False
    return True


def _legacy_complete(driver: Driver, ride_type: str) -> bool:
    prefix = "local" if ride_type == "local" else "city"
    try:
        values = [
            float(getattr(driver, f"rate_base_fare_{prefix}") or 0),
            float(getattr(driver, f"rate_per_km_{prefix}") or 0),
            float(getattr(driver, f"rate_per_min_{prefix}") or 0),
            float(getattr(driver, f"rate_surge_max_{prefix}") or 0),
        ]
    except (TypeError, ValueError):
        return False
    return all(value > 0 for value in values)


def driver_rates_complete(driver: Optional[Driver], company: Optional[Company] = None) -> bool:
    if driver is None:
        return False
    if driver.company_id:
        # Company drivers go live on the company card or Carr global rates.
        return True
    category = normalize_category(driver.vehicle_category)
    card = driver.rate_card or {}

    def card_entry(ride_type: str):
        return card.get(f"{category}_{ride_type}")

    if not (_entry_complete(card_entry("local")) or _legacy_complete(driver, "local")):
        return False
    if category not in LOCAL_ONLY_CATEGORIES:
        return _entry_complete(card_entry("city_to_city")) or _legacy_complete(
            driver, "city_to_city"
        )
    return True


def resolve_rate(
    driver: Optional[Driver],
    company: Optional[Company],
    category: str,
    ride_type: str,
) -> tuple[Optional[dict], str]:
    if driver_rates_allowed(driver, company):
        entry = _card_entry(driver.rate_card, category, ride_type)
        if entry is not None:
            return entry, "driver"
    entry = _card_entry(company.rate_card if company else None, category, ride_type)
    if entry is not None:
        return entry, "company"
    return None, "global"


def fare_for(
    driver: Optional[Driver],
    company: Optional[Company],
    distance_km: float,
    duration_min: float,
    ride_type: str,
    vehicle_category: str = "sedan",
) -> dict:
    category = normalize_category(vehicle_category)
    entry, source = resolve_rate(driver, company, category, ride_type)
    if entry is not None:
        breakdown = route_service.fare_breakdown(
            distance_km,
            duration_min,
            ride_type,
            custom_base_fare=entry.get("base_fare"),
            custom_per_km=entry.get("per_km"),
            custom_per_minute=entry.get("per_minute"),
            vehicle_category=category,
        )
    else:
        breakdown = route_service.fare_breakdown(
            distance_km,
            duration_min,
            ride_type,
            vehicle_category=category,
        )
    breakdown["rate_source"] = source
    breakdown["vehicle_category"] = category
    breakdown["rate_snapshot"] = {
        "source": source,
        "vehicle_category": category,
        "ride_type": ride_type,
        "base_fare": breakdown["rate_config"]["base_fare"],
        "per_km": breakdown["rate_config"]["per_km"],
        "per_minute": breakdown["rate_config"]["per_minute"],
    }
    return breakdown


async def classify_ride_type(
    requested: Optional[str],
    distance_km: float,
    category: Optional[str] = None,
) -> tuple[str, bool]:
    if category and normalize_category(category) in LOCAL_ONLY_CATEGORIES:
        # Bike and auto are local-only; outstation is a car product.
        normalized = normalize_ride_type(requested)
        return "local", bool(normalized and normalized != "local")
    normalized = normalize_ride_type(requested)
    if normalized is not None:
        return normalized, False
    config = await get_system_config()
    threshold = float(config.city_distance_threshold_km or 25.0)
    if distance_km > threshold:
        return "city_to_city", True
    return "local", True


def validate_ride_type_for_distance(
    ride_type: str,
    distance_km: float,
    threshold: float,
    category: Optional[str] = None,
) -> None:
    if category and normalize_category(category) in LOCAL_ONLY_CATEGORIES:
        return
    if ride_type == "local" and threshold > 0 and distance_km > threshold:
        raise ValueError(
            f"Trips over {threshold:.0f} km must be booked as City to City"
        )


async def resolve_commission(
    driver: Driver,
    company: Optional[Company] = None,
    manual_assignment: bool = False,
) -> dict:
    if manual_assignment:
        return {"type": "none", "value": 0.0, "source": "manual"}
    if (
        driver.commission_type in COMMISSION_TYPES
        and driver.commission_value is not None
    ):
        return {
            "type": driver.commission_type,
            "value": float(driver.commission_value),
            "source": "driver",
        }
    if company is None:
        company = await get_company(driver.company_id)
    if company is not None and company.commission_type in COMMISSION_TYPES:
        return {
            "type": company.commission_type,
            "value": float(company.commission_value or 0.0),
            "source": "company",
        }
    config = await get_system_config()
    return {
        "type": config.commission_type,
        "value": float(config.commission_value or 0.0),
        "source": "global",
    }


def calculate_commission(base: float, commission_type: str, value: float) -> float:
    base = max(0.0, float(base))
    if commission_type == "fixed":
        return round(min(base, max(0.0, float(value))), 2)
    if commission_type == "percent":
        percent = max(0.0, float(value))
        return round(min(base, base * percent / 100.0), 2)
    return 0.0
