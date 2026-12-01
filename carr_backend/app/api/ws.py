from datetime import datetime

from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from beanie import PydanticObjectId
from jose import JWTError, jwt

from app.config import settings
from app.models import Driver, Ride
from app.services.offers import active_rides, pending_offers
from app.services.tracking import build_tracking
from app.services.ws_manager import manager

router = APIRouter()


@router.websocket("/ws/rides/{ride_id}")
async def ride_socket(websocket: WebSocket, ride_id: str, token: str = ""):
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError:
        await websocket.close(code=4401)
        return
    if not payload:
        await websocket.close(code=4401)
        return

    try:
        ride = await Ride.get(PydanticObjectId(ride_id), fetch_links=True)
    except Exception:
        ride = None
    if ride is None:
        await websocket.close(code=4404)
        return

    role = payload.get("type")
    if role == "customer":
        if ride.customer is None or str(ride.customer.id) != str(payload.get("id")):
            await websocket.close(code=4403)
            return
    elif role != "admin":
        await websocket.close(code=4403)
        return

    await manager.connect(ride_id, websocket)
    try:
        await websocket.send_json(
            {"event": "ride_update", "data": await build_tracking(ride)}
        )
        while True:
            message = await websocket.receive_text()
            if message == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        manager.disconnect(ride_id, websocket)


@router.websocket("/ws/share/{token}")
async def share_socket(websocket: WebSocket, token: str):
    try:
        ride = await Ride.find_one(Ride.share_token == token, fetch_links=True)
    except Exception:
        ride = None
    if (
        ride is None
        or ride.share_token_expires_at is None
        or ride.share_token_expires_at < datetime.utcnow()
    ):
        await websocket.close(code=4404)
        return

    ride_id = str(ride.id)
    await manager.connect_share(ride_id, websocket)
    try:
        snapshot = manager.sanitize_for_share(
            {"event": "ride_update", "data": await build_tracking(ride)}
        )
        await websocket.send_json(snapshot)
        while True:
            message = await websocket.receive_text()
            if message == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        manager.disconnect_share(ride_id, websocket)


@router.websocket("/ws/drivers/{driver_id}")
async def driver_socket(websocket: WebSocket, driver_id: str, token: str = ""):
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError:
        await websocket.close(code=4401)
        return
    if payload.get("type") != "driver" or str(payload.get("id")) != driver_id:
        await websocket.close(code=4403)
        return
    try:
        driver = await Driver.get(PydanticObjectId(driver_id))
    except Exception:
        driver = None
    if driver is None:
        await websocket.close(code=4404)
        return

    await manager.connect_driver(driver_id, websocket)
    try:
        offers = await pending_offers(driver) if driver.is_available else []
        await websocket.send_json(
            {
                "event": "snapshot",
                "data": {
                    "offers": offers,
                    "active_rides": await active_rides(driver),
                    "is_available": driver.is_available,
                },
            }
        )
        while True:
            message = await websocket.receive_text()
            if message == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        manager.disconnect_driver(driver_id, websocket)
