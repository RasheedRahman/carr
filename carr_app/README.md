# carr_app

Carr customer app — Comfortable at rides and rate.

Flutter app for booking local and city-to-city rides, viewing ride history, and managing your profile.

Features: map-based pickup/drop picker with search and current location, live fare estimates, ride booking, real-time ride tracking (WebSocket + polling), light/dark theme.

## Run

```bash
flutter pub get
flutter run
```

Android emulator (backend on host machine):

```bash
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```

Default API base URL: `http://localhost:8000`.

Location permission is requested when you open the map picker. On an emulator, set a mock location under Extended Controls > Location.
