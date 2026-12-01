# Carr — Cab at a Reliable Rate

Full local taxi/cab booking system built in `/Users/rasheed/Qifaw Technologies/Carr Project`.
The `Sopzy` project was never modified.

Green light/dark theme across the admin dashboard and both apps, with persisted theme toggles.
## Structure

- `carr_backend/` — FastAPI + MongoDB (Beanie). Auth, rides, drivers, customers, admin, analytics, places search, routing/ETA, live driver locations + WebSocket tracking, demo seed data.
- `carr_admin_management/` — React + Vite + Tailwind v4 + Recharts + Leaflet admin dashboard (green light/dark theme, live map).
- `carr_app/` — Carr customer Flutter app (auth, map location picker/search, fare estimates, booking, live tracking, history, profile).
- `carr_driver_app/` — Carr driver Flutter app (online toggle, live location sharing, accept/complete rides, earnings).
- `dev-backend.ps1` — installs missing Python deps, starts API on `:8000`.
- `dev-frontend.ps1` — installs npm deps if needed, starts dashboard on `:5173`.

No deploy scripts.

## Run locally (two commands, like Sopzy)

1. MongoDB running on `127.0.0.1:27017`.
2. Terminal 1: `pwsh -File dev-backend.ps1`
3. Terminal 2: `pwsh -File dev-frontend.ps1`
4. Open `http://localhost:5173`

Backend auto-seeds on first start (database `carr_db`):
- Admin: `admin@sopzy.local` / `admin123`
- Customers: `john@example.com`, `priya@example.com`, `amit@example.com` — password `customer123`
- 3 drivers, 8 sample rides across the last 7 days; seeded drivers/rides are backfilled with Bengaluru coordinates.

## Flutter apps

```bash
cd carr_app && flutter run          # Carr customer app
cd carr_driver_app && flutter run   # Carr driver app
```

Default API base URL is `http://localhost:8000`.
Android emulator: `flutter run --dart-define=API_URL=http://10.0.2.2:8000`

Location permissions are requested on first use (map picker in the customer app, going online in the driver app). On a simulator, set a mock location so tracking has a start point.

## Verify

- Backend: `curl http://localhost:8000/health`
- Frontend typecheck/build: `cd carr_admin_management && npx tsc --noEmit && npm run build`
- Flutter: `cd carr_app && flutter analyze && flutter test` (same for `carr_driver_app`)
- API docs: `http://localhost:8000/docs`

## Main API

- `POST /auth/register/customer`, `POST /auth/register/driver`, `POST /auth/token`, `POST /auth/login/admin`
- `POST /rides/`, `GET /rides/`, `GET /rides/my-rides`, `GET /rides/{id}`
- `PATCH /rides/{id}/accept|picked-up|complete|cancel|status`
- `GET /drivers/`, `GET /drivers/{id}/rides`, `PATCH /drivers/{id}/availability`, `POST /drivers/{id}/location`
- `GET /customers/me`, `PATCH /customers/me`
- `GET /admin/stats`, `GET /admin/stats/daily`, `GET /admin/customers`, `GET /admin/drivers`
- `GET /places/search?q=`, `GET /places/reverse?lat=&lng=`
- `GET /rides/estimate`, `GET /rides/{id}/tracking`
- `WS /ws/rides/{id}?token=` (customer owner or admin JWT; sends `ride_update` events)

Places use Google Places/Geocoding when `GOOGLE_MAPS_API_KEY` is set and fall back to Nominatim (OpenStreetMap). Routing uses Google Distance Matrix when available, then OSRM, then Haversine. Both are optional and offline-safe via fallbacks. Basemaps use keyless OpenStreetMap tiles (max z19) with a dark-mode CSS filter; no map API key needed.
