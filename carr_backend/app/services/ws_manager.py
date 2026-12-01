from fastapi import WebSocket


class RideConnectionManager:
    def __init__(self) -> None:
        self._rooms: dict[str, set[WebSocket]] = {}
        self._driver_rooms: dict[str, set[WebSocket]] = {}
        self._share_rooms: dict[str, set[WebSocket]] = {}

    async def connect(self, ride_id: str, websocket: WebSocket) -> None:
        await websocket.accept()
        self._rooms.setdefault(ride_id, set()).add(websocket)

    def disconnect(self, ride_id: str, websocket: WebSocket) -> None:
        room = self._rooms.get(ride_id)
        if room is None:
            return
        room.discard(websocket)
        if not room:
            self._rooms.pop(ride_id, None)

    def sanitize_for_share(self, message: dict) -> dict:
        clean = dict(message)
        data = message.get("data")
        if isinstance(data, dict):
            d = dict(data)
            d.pop("ride_pin", None)
            d.pop("share_token", None)
            d.pop("share_token_expires_at", None)
            driver = d.get("driver")
            if isinstance(driver, dict):
                drv = dict(driver)
                drv.pop("phone", None)
                d["driver"] = drv
            d["shared"] = True
            clean["data"] = d
        return clean

    async def connect_share(self, ride_id: str, websocket: WebSocket) -> None:
        await websocket.accept()
        self._share_rooms.setdefault(ride_id, set()).add(websocket)

    def disconnect_share(self, ride_id: str, websocket: WebSocket) -> None:
        room = self._share_rooms.get(ride_id)
        if room is None:
            return
        room.discard(websocket)
        if not room:
            self._share_rooms.pop(ride_id, None)

    async def broadcast(self, ride_id: str, message: dict) -> None:
        for websocket in list(self._rooms.get(ride_id, set())):
            try:
                await websocket.send_json(message)
            except Exception:
                self.disconnect(ride_id, websocket)
        share_message = self.sanitize_for_share(message)
        for websocket in list(self._share_rooms.get(ride_id, set())):
            try:
                await websocket.send_json(share_message)
            except Exception:
                self.disconnect_share(ride_id, websocket)

    async def connect_driver(self, driver_id: str, websocket: WebSocket) -> None:
        await websocket.accept()
        self._driver_rooms.setdefault(driver_id, set()).add(websocket)

    def disconnect_driver(self, driver_id: str, websocket: WebSocket) -> None:
        room = self._driver_rooms.get(driver_id)
        if room is None:
            return
        room.discard(websocket)
        if not room:
            self._driver_rooms.pop(driver_id, None)

    def driver_connected(self, driver_id: str) -> bool:
        return bool(self._driver_rooms.get(driver_id))

    async def send_driver(self, driver_id: str, message: dict) -> None:
        for websocket in list(self._driver_rooms.get(driver_id, set())):
            try:
                await websocket.send_json(message)
            except Exception:
                self.disconnect_driver(driver_id, websocket)

    async def broadcast_drivers(self, driver_ids: list[str], message: dict) -> None:
        for driver_id in set(driver_ids):
            await self.send_driver(driver_id, message)


manager = RideConnectionManager()
