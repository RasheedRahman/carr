from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    MONGODB_URL: str = "mongodb://127.0.0.1:27017"
    MONGODB_DB: str = "carr_db"
    SECRET_KEY: str = "carr-secret-dev-key-2025"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440
    APP_NAME: str = "Carr API"
    API_VERSION: str = "1.0.0"
    GOOGLE_MAPS_API_KEY: str = ""
    OSRM_BASE_URL: str = "https://router.project-osrm.org"
    ADMIN_BASE_URL: str = "http://localhost:5173"
    PICKUP_START_RADIUS_M: float = 200.0
    PICKUP_START_MAX_LOCATION_AGE: int = 900
    LIVEKIT_URL: str = "ws://localhost:7880"
    LIVEKIT_HTTP_URL: str = "http://localhost:7880"
    LIVEKIT_API_KEY: str = "devkey"
    LIVEKIT_API_SECRET: str = "secret"
    LIVEKIT_ENABLED: bool = True
    LIVEKIT_TOKEN_TTL_SECONDS: int = 3600

    class Config:
        env_file = ".env"

settings = Settings()
