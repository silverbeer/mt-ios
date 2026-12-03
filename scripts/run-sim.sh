#!/usr/bin/env bash
# Build the app, boot the newest iPhone simulator, install and launch.
# Extra args go to the app, e.g. `scripts/run-sim.sh -MTTab profile` (debug builds).
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
dest="$(scripts/sim-destination.sh)"
udid="${dest#id=}"
xcodebuild build -project MissingTable.xcodeproj -scheme MissingTable \
  -destination "$dest" -derivedDataPath build CODE_SIGN_IDENTITY=- -quiet
xcrun simctl boot "$udid" 2>/dev/null || true
# Show the device window; the device runs either way. Xcode 27 replaced
# Simulator.app with DeviceHub.app, shipped in Xcode's Contents/Applications.
devicehub="$(xcode-select -p)/../Applications/DeviceHub.app"
open -a Simulator 2>/dev/null || open -a "$devicehub" 2>/dev/null ||
  echo "note: no Simulator or DeviceHub app found; device is booted headless (udid $udid)"
xcrun simctl install "$udid" build/Build/Products/Debug-iphonesimulator/MissingTable.app
xcrun simctl launch --terminate-running-process "$udid" com.missingtable "$@"
