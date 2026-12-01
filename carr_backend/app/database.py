from motor.motor_asyncio import AsyncIOMotorClient
from beanie import init_beanie
from app.config import settings
from app.models import (
    Admin,
    Banner,
    Company,
    Customer,
    Driver,
    IncidentReport,
    PromoCode,
    RateConfig,
    Ride,
    SystemConfig,
    WalletTransaction,
)

client = AsyncIOMotorClient(settings.MONGODB_URL)
database = client[settings.MONGODB_DB]

async def init_db():
    await init_beanie(
        database=database,
        document_models=[
            Customer,
            Driver,
            Company,
            Ride,
            Admin,
            SystemConfig,
            WalletTransaction,
            IncidentReport,
            RateConfig,
            Banner,
            PromoCode,
        ],
    )
