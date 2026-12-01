# Carr Project — Taxi/Cab Booking System

Carr = Comfortable at rides and rate. Built in `/Users/rasheed/Qifaw Technologies/Carr Project`. Sopzy folder untouched.

## Structure

- `carr_backend/` — FastAPI + MongoDB (rides, drivers, customers, admin, auth, analytics, places/routing, live location + WebSocket tracking)
- `carr_admin_management/` — React + Vite + Tailwind v4 + Recharts + Leaflet (green light/dark theme, live map)
- `carr_app/` — Carr customer Flutter app (auth, map picker/search, fare estimates + breakdown, booking, live tracking with PIN, share trip link, SOS, ratings, wallet, schedule ride, history, profile)
- `carr_driver_app/` — Carr driver Flutter app (online toggle, live location sharing, pending/active rides, verify ride PIN, complete ride, earnings, rate rider)
- `dev-backend.ps1` — auto-installs deps, starts API on `:8000`
- `dev-frontend.ps1` — auto-installs deps, starts dashboard on `:5173`

No deploy scripts (as requested).

## Local run order (two commands, like Sopzy)

1. MongoDB running on `127.0.0.1:27017`
2. `pwsh -File dev-backend.ps1` (port 8000)
3. `pwsh -File dev-frontend.ps1` (port 5173)
4. Open `http://localhost:5173`

Test login: `admin@sopzy.local` / `admin123` (auto-seeded on backend startup).
Demo customers: `john@example.com` / `customer123` (also `priya@example.com`, `amit@example.com`).
Drivers/customers can register via `/auth/register/driver` and `/auth/register/customer`.

## Flutter apps

- `cd carr_app && flutter run`
- `cd carr_driver_app && flutter run`
- Android emulator API: `flutter run --dart-define=API_URL=http://10.0.2.2:8000`
- Location permissions: map picker (customer), going online (driver). Set simulator mock location for tracking.
- Architecture (both apps): Clean Architecture layers — `core/` (GetIt locator, theme), `domain/` (entities, repositories, use cases), `data/` (repository impls wrapping `ApiService`/`DriverApiService`), `presentation/` (Bloc/Cubit + `SkeletonWrapper`), `screens/` UI, `routes.dart` GoRouter with ShellRoute.
- Customer state: `AuthCubit`, `BookingBloc` (scheduled rides + wallet), `TrackingBloc` (PIN, share, SOS, rating events, cancel with fee), `ProfileCubit` (wallet balance), `HistoryCubit`. Wallet uses `WalletCubit` (`/wallet`).
- Driver state: `DriverBloc`, `EarningsCubit`, PIN verification (`verifyRidePin` endpoint), SOS (`SendRideSos`), rider rating (`CreateRideShareLink`).
- `location_picker_screen.dart` still calls `ApiService` directly (known follow-up); `routes.dart` uses `ApiService.token` for auth redirect (intended data source). Everything else goes through blocs/repositories.

## Verification

- `curl http://localhost:8000/health`
- `cd carr_admin_management && npx tsc --noEmit && npm run build`
- `cd carr_app && flutter analyze && flutter test`
- `cd carr_driver_app && flutter analyze && flutter test`

## Notes

- Database: `carr_db` on `127.0.0.1:27017`.
- Python: uses `python3` (3.14 compatible). `bcrypt==4.0.1` is pinned because passlib breaks on bcrypt 5.
- Emails are plain `str` (not `EmailStr`) so local-style addresses like `admin@sopzy.local` work.
- Backend seeds admin + demo customers/drivers/rides only when collections are empty; coords/backfill run on startup.
- Admin theme tokens live in `carr_admin_management/src/index.css`; toggle stored at `localStorage` key `carr-theme`.
- Flutter app themes in `carr_app/lib/core/theme.dart` and `carr_driver_app/lib/core/theme.dart`; persisted via `shared_preferences`.
- Location APIs: `GET /places/search`, `GET /places/reverse` (customer JWT), `GET /rides/estimate`, `GET /rides/{id}/tracking`, `POST /drivers/{id}/location`, `WS /ws/rides/{id}?token=`.
- Places/routing keys: optional `GOOGLE_MAPS_API_KEY`; OSRM default `https://router.project-osrm.org`; Nominatim + Haversine fallbacks. `httpx` and `websockets` are required backend deps.
- Professional features added without external API keys: geo-aware nearest-driver dispatch (`app/services/dispatch.py` with expanding radius + timeout/reassign), ride PIN (`ride_pin`), fare breakdown (`fare_breakdown` in `route_service`), cancellation fees (`cancellation_fee`), wallet ledger (`WalletTransaction` + wallet adjustments), SOS + incident tracking, trip share links (`share_token`), ratings (driver/customer), scheduled rides (`scheduled_for` + dispatch loop).
- Backend health: `/health`. Admin stats include `open_incidents`. Admin wallet adjustments via `POST /admin/customers/{id}/wallet`. Admin incidents list/resolve at `/admin/incidents`.
- Demo coordinates are Bengaluru-based; WebSocket auth accepts the ride owner (customer JWT) or an admin JWT.
- Basemaps: keyless OpenStreetMap standard tiles (max z19) in light; dark applies an invert/hue-rotate CSS filter. No map API key needed.
- Auth hardening: `/admin/*` requires admin JWT (router dependency); `/drivers/me`, `/drivers/me/rates`, availability/location, and ride accept/verify-PIN/complete require driver JWT. Admin login: `POST /auth/login/admin`.
- Promo codes: `PromoCode` document (must stay registered in `init_beanie`); admin CRUD at `/admin/promos`, applied at booking via `promo_code` on `POST /rides/`.
- Saved places: `GET/POST /customers/me/saved-places` (max 5 per customer).
- Per-driver rates: `GET/PATCH /drivers/me/rates` and `/{driver_id}/rates` with local + city base/per-km/per-min/surge. Taxes stay admin-controlled via `RateConfig`; drivers cannot edit tax.
- Admin UI wallet/promo pages at `/wallet` and `/promos`; axios adds the stored admin token automatically. Customer home banners come from public `GET /banners`.
- Driver iOS Live Activities: `ios/RideActivityWidget` extension + `ios/Runner/RideActivityPlugin.swift` channel `carr/live_activity` (`lib/services/live_activity_service.dart`), started/ended by `RideAlertService` on each offer. Shows Lock Screen card with system countdown (`expiresAt`); needs `NSSupportsLiveActivities`, ActivityKit iOS 16.2+, and a one-time "Allow Live Activities" prompt on first offer. Verify via `flutter build ios --simulator`, `xcrun simctl install booted build/ios/iphonesimulator/Runner.app`; active activities are listed in the simulator's `liveactivitiesd.sql` DB.
- Live ride camera (LiveKit): self-hosted `livekit-server` (`docker-compose.livekit.yml`, `dev-live.ps1`; keyless dev creds `devkey`/`secret`). Backend `app/services/livekit.py` signs publisher/viewer JWTs; room `ride-{id}`. Endpoints: `POST /rides/{id}/stream/start` (driver JWT, requires PIN verified + picked_up/in_progress), `POST /rides/{id}/stream/stop`, `GET /rides/{id}/stream` (customer owner or admin JWT), `GET /rides/shared/{token}/stream` (public). Stream auto-closes on complete/cancel/UPI-payment; `tracking.stream_active` drives every viewer. Driver publisher `lib/services/live_stream_service.dart` + `_RideLiveCamera` in `driver_home.dart` (front camera, flip, lifecycle pause); customer `lib/widgets/driver_live_video.dart` via "Driver live" chip; admin `src/components/LiveRideVideo.tsx` in `RideDetailPage.tsx` + `ShareTripPage.tsx`. Camera-only, no recording. iOS simulator has no camera, so publishing needs a real device; Android emulator needs `LIVEKIT_NODE_IP` set to the host LAN IP. Viewer identities are randomized (`viewer_token` appends a token) because LiveKit evicts duplicate identities, and BOTH APIs call `/stream/start` before the camera opens — if the camera fails the driver app calls `/stream/stop` so viewers see "Camera offline" instead of a dead live badge.
- Real Android device: the apps default to `http://localhost:8000`, which on a phone means the phone itself. Android Studio's Run does not pass `--dart-define`, so each app's run configuration in `.idea/runConfigurations/main_dart.xml` carries `--dart-define=API_URL=<LAN IP>`. Run `./dev-android.sh` to rewrite both configs with the current Wi-Fi IP. LiveKit must advertise the same IP (`--node-ip <LAN IP>`) and video needs UDP 7882 over Wi-Fi, which `adb reverse` cannot carry.
- Login on a real device: both apps keep the backend address in `SharedPreferences` (`carr_api_base_url`) and expose a collapsible "Server" field on the sign-in screen, because Android Studio's Run does not pass `--dart-define` and `localhost` on a phone is the phone itself. Connection failures now surface the host they could not reach instead of a generic error.
- Accident alerts: the customer app arms `lib/services/crash_detector.dart` only while the ride is `picked_up`/`in_progress`. Two signatures count: a moving crash (accelerometer spike >=3.2g AND GPS speed dropping from >=15 km/h to <=6 km/h within 7s) and a stationary hit (>=5g while speed is <=8 km/h, e.g. rear-ended at a signal; no speed drop exists to confirm it, hence the higher threshold). GPS uses `distanceFilter: 0` so speed updates keep arriving after the vehicle stops. The UI shows a 15s "I'm okay?" countdown (haptic + system alert sound) before `POST /rides/{id}/accident`, which creates one `IncidentReport(type="accident")` per ride (idempotent) carrying impact/speed telemetry in the description ("vehicle appears to have been stationary" when both speeds are ~0). No emergency-contact messaging yet (deferred). Debug builds show a "Simulate crash (debug)" button in the tracking sheet because simulators have no usable accelerometer. Admin has no new endpoint: `AccidentAlert.tsx` in `Layout.tsx` polls open incidents every 15s, primes on mount to avoid re-alerting old ones, then shows a red banner + Web Audio alarm + browser notification; `IncidentsPage` shows accident rows in red with the telemetry line. Local note: Homebrew's `python3` is now 3.15 (deps not installed); run the backend with `/usr/local/bin/python3.14`.
