import secrets
import time

import httpx
from jose import jwt

from app.config import settings


def is_enabled() -> bool:
    return bool(
        settings.LIVEKIT_ENABLED
        and settings.LIVEKIT_URL
        and settings.LIVEKIT_HTTP_URL
        and settings.LIVEKIT_API_KEY
        and settings.LIVEKIT_API_SECRET
    )


def room_name(ride_id: str) -> str:
    return f"ride-{ride_id}"


def stream_url() -> str:
    return settings.LIVEKIT_URL.rstrip("/")


def _encode(
    video: dict,
    *,
    identity: str,
    name: str,
    ttl: int | None = None,
) -> str:
    now = int(time.time())
    claims = {
        "iss": settings.LIVEKIT_API_KEY,
        "sub": identity,
        "name": name,
        "nbf": now - 10,
        "iat": now - 10,
        "exp": now + (ttl or settings.LIVEKIT_TOKEN_TTL_SECONDS),
        "video": video,
    }
    return jwt.encode(claims, settings.LIVEKIT_API_SECRET, algorithm="HS256")


def publisher_token(ride_id: str, driver_id: str, driver_name: str) -> str:
    return _encode(
        {
            "room": room_name(ride_id),
            "roomJoin": True,
            "canPublish": True,
            "canSubscribe": False,
            "canPublishData": False,
        },
        identity=f"driver-{driver_id}",
        name=driver_name,
    )


def viewer_token(ride_id: str, identity: str, name: str) -> str:
    # LiveKit evicts an existing participant when the same identity joins again,
    # so every viewer connection needs its own identity or a reload (or a second
    # dashboard tab) would kick the first viewer out.
    unique = f"{identity}-{secrets.token_hex(4)}"
    return _encode(
        {
            "room": room_name(ride_id),
            "roomJoin": True,
            "canPublish": False,
            "canSubscribe": True,
            "canPublishData": False,
        },
        identity=unique,
        name=name,
    )


async def delete_room(ride_id: str) -> None:
    if not is_enabled():
        return
    admin_token = _encode(
        {"roomAdmin": True, "room": room_name(ride_id)},
        identity="carr-backend",
        name="Carr backend",
        ttl=60,
    )
    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            await client.post(
                f"{settings.LIVEKIT_HTTP_URL.rstrip('/')}"
                "/twirp/livekit.RoomService/DeleteRoom",
                json={"room": room_name(ride_id)},
                headers={"Authorization": f"Bearer {admin_token}"},
            )
    except Exception:
        pass
