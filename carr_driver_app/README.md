# carr_driver_app

Carr Driver app — accept rides, complete trips, and track earnings.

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

Location permission is required to go online. On an emulator, set a mock location under Extended Controls > Location.
