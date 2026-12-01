from datetime import datetime
from app.models import RateConfig, VEHICLE_CATEGORIES, RIDE_TYPES
from app.services import route_service


DEFAULT_GLOBAL_RATES = {
    ("bike", "local"): (20.0, 6.0, 0.5, 2.0),
    ("auto", "local"): (30.0, 10.0, 0.8, 2.5),
    ("mini", "local"): (40.0, 12.0, 0.9, 3.0),
    ("mini", "city_to_city"): (120.0, 15.0, 1.3, 3.0),
    ("sedan", "local"): (50.0, 14.0, 1.0, 3.0),
    ("sedan", "city_to_city"): (150.0, 18.0, 1.5, 3.0),
    ("suv", "local"): (80.0, 17.0, 1.3, 3.0),
    ("suv", "city_to_city"): (200.0, 22.0, 1.8, 3.0),
}


async def load_rate_config():
    try:
        configs = await RateConfig.find_all().to_list()
        for cfg in configs:
            category = cfg.vehicle_category or "sedan"
            if category not in VEHICLE_CATEGORIES:
                category = "sedan"
            ride_type = cfg.ride_type or "local"
            if ride_type not in RIDE_TYPES:
                ride_type = "local"
            route_service.FARE_CONFIG.setdefault(category, {})[ride_type] = {
                "base_fare": cfg.base_fare,
                "per_km": cfg.per_km,
                "per_minute": cfg.per_minute,
            }
        if configs:
            first = configs[0]
            route_service._TAX_RATE = first.tax_rate
    except Exception:
        pass


async def save_rate_config(data: dict):
    ride_type = data.get("ride_type", "local")
    category = data.get("vehicle_category", "sedan")
    if ride_type not in RIDE_TYPES:
        ride_type = "local"
    if category not in VEHICLE_CATEGORIES:
        category = "sedan"
    existing = await RateConfig.find_one(
        RateConfig.ride_type == ride_type,
        RateConfig.vehicle_category == category,
    )
    if existing is None:
        existing = await RateConfig.find_one(
            RateConfig.ride_type == ride_type,
            {"vehicle_category": {"$in": [None, ""]}},
        )
        if existing is not None and (existing.vehicle_category or "sedan") != "sedan":
            existing = None
    if existing is not None:
        existing.ride_type = ride_type
        existing.vehicle_category = category
        existing.base_fare = float(data.get("base_fare", existing.base_fare))
        existing.per_km = float(data.get("per_km", existing.per_km))
        existing.per_minute = float(data.get("per_minute", existing.per_minute))
        existing.tax_rate = float(data.get("tax_rate", existing.tax_rate))
        existing.surge_max = float(data.get("surge_max", existing.surge_max))
        existing.updated_at = datetime.utcnow()
        await existing.save()
    else:
        cfg = RateConfig(
            ride_type=ride_type,
            vehicle_category=category,
            base_fare=float(data.get("base_fare", 50.0)),
            per_km=float(data.get("per_km", 14.0)),
            per_minute=float(data.get("per_minute", 1.0)),
            tax_rate=float(data.get("tax_rate", 0.05)),
            surge_max=float(data.get("surge_max", 3.0)),
        )
        await cfg.insert()
    tax_rate = float(data.get("tax_rate", 0.05))
    await RateConfig.update_many(
        {"tax_rate": {"$ne": tax_rate}}, {"$set": {"tax_rate": tax_rate}}
    )
    await load_rate_config()
