#!/usr/bin/env bash
# Makes a real Android device able to reach the Carr backend.
#
# Why this exists: the Flutter apps default to http://localhost:8000, which on a
# phone means the phone itself. Android Studio's Run does not pass
# --dart-define, so the host has to come from somewhere else.
#
# This script does two things:
#   1. Bakes --dart-define=API_URL=<Wi-Fi IP> into each app's run configuration,
#      so pressing Run in Android Studio just works (and video works too).
#   2. Sets up `adb reverse` for the API port over USB as a fallback, in case a
#      run configuration gets recreated and loses the define.
#
# Usage: ./dev-android.sh
# Re-run whenever your Wi-Fi IP changes or after replugging the device.
set -euo pipefail

HOST_IP="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)"
if [ -z "$HOST_IP" ]; then
  echo "Could not detect a LAN IP (is Wi-Fi connected?)" >&2
  exit 1
fi

API_URL="http://${HOST_IP}:8000"
echo "Using API_URL=${API_URL}"

for app in carr_driver_app carr_app; do
  cfg="${app}/.idea/runConfigurations/main_dart.xml"
  mkdir -p "$(dirname "$cfg")"
  cat > "$cfg" <<XML
<component name="ProjectRunConfigurationManager">
  <configuration default="false" name="main.dart" type="FlutterRunConfigurationType" factoryName="Flutter">
    <option name="filePath" value="\$PROJECT_DIR\$/lib/main.dart" />
    <option name="additionalArgs" value="--dart-define=API_URL=${API_URL}" />
    <method v="2" />
  </configuration>
</component>
XML
  echo "  updated ${cfg}"
done

if adb get-state >/dev/null 2>&1; then
  adb reverse tcp:8000 tcp:8000 >/dev/null
  echo "  adb reverse: device localhost:8000 -> host :8000 (login fallback)"
else
  echo "  no device attached; skipping adb reverse (re-run this after plugging in)"
fi

cat <<EOF

Next:
  1. Press Run in Android Studio (no extra flags needed).
  2. Log in as thamizh@independentdriver.com

Both the backend and LiveKit must listen on ${HOST_IP}, and LiveKit must
advertise it so the camera video can flow:

  livekit-server --dev --bind 0.0.0.0 --node-ip ${HOST_IP}

Video travels over UDP 7882 on the local network, which adb reverse cannot
carry, so the phone and this machine must be on the same Wi-Fi.
EOF
