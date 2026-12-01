from pathlib import Path
from typing import Optional

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from app.database import database, init_db
from app.api import auth, rides, admin, company, customers, drivers, places, ws, uploads
from app.models import (
    Banner,
    RateConfig,
    SystemConfig,
)
from app.services.dispatch import start_dispatch_loop, stop_dispatch_loop
from app.services.rate_config import DEFAULT_GLOBAL_RATES, load_rate_config

app = FastAPI(title="Carr API", description="Comfortable at rides and rate", version="1.0.0")

_UPLOAD_DIR = Path(__file__).resolve().parent.parent / "uploads"
_UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=str(_UPLOAD_DIR)), name="uploads")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


async def ensure_config():
    for (category, ride_type), values in DEFAULT_GLOBAL_RATES.items():
        existing = await RateConfig.find_one(
            RateConfig.vehicle_category == category,
            RateConfig.ride_type == ride_type,
        )
        if existing is None:
            base, per_km, per_minute, surge_max = values
            await RateConfig(
                vehicle_category=category,
                ride_type=ride_type,
                base_fare=base,
                per_km=per_km,
                per_minute=per_minute,
                tax_rate=0.05,
                surge_max=surge_max,
            ).insert()
    if await SystemConfig.find_one(SystemConfig.key == "global") is None:
        await SystemConfig().insert()


async def migrate_legacy_data():
    await database["admins"].update_many(
        {"role": {"$nin": ["super_admin", "company_admin"]}},
        {"$set": {"role": "super_admin"}},
    )
    await database["admins"].update_many(
        {"is_active": {"$exists": False}}, {"$set": {"is_active": True}}
    )
    await database["drivers"].update_many(
        {"vehicle_category": {"$exists": False}},
        {"$set": {"vehicle_category": "sedan", "approval_status": "approved", "is_active": True}},
    )
    await database["drivers"].update_many(
        {"approval_status": {"$exists": False}},
        {"$set": {"approval_status": "approved"}},
    )
    await database["drivers"].update_many(
        {"is_active": {"$exists": False}}, {"$set": {"is_active": True}}
    )
    await database["drivers"].update_many(
        {"vehicle_category": "cab"}, {"$set": {"vehicle_category": "sedan"}}
    )
    await database["drivers"].update_many(
        {"vehicle_type": "Cab"}, {"$set": {"vehicle_type": "Sedan"}}
    )
    await database["rides"].update_many(
        {"vehicle_category": "cab"}, {"$set": {"vehicle_category": "sedan"}}
    )
    await database["rate_configs"].update_many(
        {"vehicle_category": "cab"}, {"$set": {"vehicle_category": "sedan"}}
    )
    for name in ("drivers", "companies"):
        async for doc in database[name].find({}):
            rate_card = doc.get("rate_card") or {}
            updated = {
                ("sedan_" + key[4:]) if key.startswith("cab_") else key: value
                for key, value in rate_card.items()
            }
            if updated != rate_card:
                await database[name].update_one(
                    {"_id": doc["_id"]}, {"$set": {"rate_card": updated}}
                )
    async for doc in database["rides"].find({"rate_snapshot.vehicle_category": "cab"}):
        snapshot = doc.get("rate_snapshot") or {}
        snapshot["vehicle_category"] = "sedan"
        await database["rides"].update_one(
            {"_id": doc["_id"]}, {"$set": {"rate_snapshot": snapshot}}
        )
    await database["rate_configs"].update_many(
        {"vehicle_category": {"$exists": False}},
        {"$set": {"vehicle_category": "sedan"}},
    )
    await database["rides"].update_many(
        {"vehicle_category": {"$exists": False}},
        {
            "$set": {
                "vehicle_category": "sedan",
                "source": "carr_app",
                "assignment_type": "auto",
            }
        },
    )


@app.on_event("startup")
async def on_startup():
    await init_db()
    await migrate_legacy_data()
    await ensure_config()
    await load_rate_config()
    start_dispatch_loop()


@app.on_event("shutdown")
async def on_shutdown():
    await stop_dispatch_loop()


app.include_router(auth.router)
app.include_router(rides.router)
app.include_router(admin.router)
app.include_router(company.router)
app.include_router(customers.router)
app.include_router(drivers.router)
app.include_router(places.router)
app.include_router(uploads.router)
app.include_router(ws.router)


@app.get("/")
async def root():
    return {"message": "Carr API is running", "docs": "/docs"}


@app.get("/banners")
async def public_banners(audience: Optional[str] = None):
    banners = await Banner.find().sort("order").to_list()

    def visible(b) -> bool:
        if audience == "customer":
            return b.show_to_customers
        if audience == "driver":
            return b.show_to_drivers
        return b.show_to_customers or b.show_to_drivers

    return [
        {
            "id": str(b.id),
            "title": b.title,
            "subtitle": b.subtitle,
            "image_url": b.image_url,
            "show_to_customers": b.show_to_customers,
            "show_to_drivers": b.show_to_drivers,
            "order": b.order,
        }
        for b in banners
        if visible(b)
    ]


@app.get("/health")
async def health():
    return {"status": "ok", "service": "carr-backend"}
