#!/bin/bash
# Capture one reproducible still without changing the bundled weather maps.
# Provide an explicit simulator UDID. This script never boots or erases one.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ || ! ${2:-6} =~ ^[1-6]$ ]]; then
  echo "Usage: $0 SIMULATOR_UDID [stage] [lat,lon,zoom] [UTC] [elapsed_seconds]" >&2
  exit 2
fi
sim="$1"
mkdir -p .cache
run=$(mktemp -d "$PWD/.cache/still.XXXXXXXX")
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
export SIMCTL_CHILD_NSUnbufferedIO=YES SIMCTL_CHILD_GLOBE_MODE=capture
export SIMCTL_CHILD_GLOBE_STAGE="${2:-6}" SIMCTL_CHILD_GLOBE_POSE="${3:-24,-81,1}"
export SIMCTL_CHILD_GLOBE_UTC="${4:-2026-12-27T22:36:00Z}" SIMCTL_CHILD_GLOBE_FRAME="${5:-0.05}"
xcrun simctl launch --terminate-running-process --stdout="$run/out" --stderr="$run/err" "$sim" "$app"
# A cold metro view can request multiple levels and up to three products.
for _ in {1..600}; do
  if grep -q "Earth ready" "$run/out" 2>/dev/null &&
     grep -q "Earth capture settled" "$run/out"; then
    # The GPU has finished a frame with all visible pages at full weight.
    # Leave a few display intervals for the simulator compositor.
    sleep 0.3
    xcrun simctl io "$sim" screenshot "$run/frame.png"
    echo "$run/frame.png"
    exit 0
  fi
  sleep 0.1
done
echo "Capture did not settle. Check the simulator build and $run" >&2
exit 1
