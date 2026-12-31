#!/bin/bash
# The caller chooses a booted simulator with this app installed. Never
# address "booted" implicitly on a shared Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ ]]; then
  echo "Usage: $0 SIMULATOR_UDID [benchmark|motion|metro|bars|sustained|costs|weather|weatherCost|weatherViews|gestures|cast] [gesture-driver]" >&2
  exit 2
fi
sim="$1"
mode=${2:-benchmark}
if [[ ${SIMCTL_CHILD_GLOBE_WARM_CHECK:-} == 1 && ( $mode != sustained || ${SIMCTL_CHILD_GLOBE_COOL_START:-} == 1 ) ]]; then
  echo "Use SIMCTL_CHILD_GLOBE_WARM_CHECK=1 with sustained and no cool start." >&2
  exit 2
fi
case $mode in
  cast)
    export SIMCTL_CHILD_GLOBE_UTC=2026-12-27T17:36:00Z SIMCTL_CHILD_GLOBE_POSE=29,-88,1
    export SIMCTL_CHILD_GLOBE_ENABLE=cityBars SIMCTL_CHILD_GLOBE_DISABLE=rotation,network,cities
    export SIMCTL_CHILD_GLOBE_CAST_DEMO="${SIMCTL_CHILD_GLOBE_CAST_DEMO:-on}" ;;
  benchmark) export SIMCTL_CHILD_GLOBE_UTC=2026-12-27T22:36:00Z ;;
  metro) export SIMCTL_CHILD_GLOBE_UTC="${SIMCTL_CHILD_GLOBE_UTC:-2026-06-21T17:00:00Z}" ;;
  weather|weatherCost|weatherViews) export SIMCTL_CHILD_GLOBE_UTC=2026-05-24T00:46:00Z ;;
  gestures|motion|bars|sustained|costs) export SIMCTL_CHILD_GLOBE_UTC="" ;;
  *) echo "Expected benchmark, motion, metro, bars, sustained, costs, weather, weatherCost, weatherViews, gestures or cast" >&2; exit 2 ;;
esac
mkdir -p .cache
run=$(mktemp -d "$PWD/.cache/frames.XXXXXXXX")
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
export SIMCTL_CHILD_NSUnbufferedIO=YES SIMCTL_CHILD_GLOBE_MODE="$mode"
xcrun simctl launch --terminate-running-process --stdout="$run/out" --stderr="$run/err" "$sim" "$app"
wait_for() {
  for _ in {1..320}; do
    if grep -Eq 'Earth frame failed|MTLCommandBufferErrorDomain|failed assertion|^Validation Error' \
        "$run/out" "$run/err" 2>/dev/null; then
      echo "Rendering failed. See $run/out and $run/err" >&2
      exit 1
    fi
    if grep -q "$1" "$run/out" 2>/dev/null; then return; fi
    sleep 0.1
  done
  echo "Missing $1. See $run" >&2
  exit 1
}
wait_for "Earth measurement started"
if [[ $mode == gestures ]]; then
  echo "Exercise the camera for 16 seconds after a 1.5 second warm-up."
  if [[ $# == 3 ]]; then
    sleep 1.45
    IDB_TARGET="$sim" "$3"
  fi
fi
if [[ $mode == sustained ]]; then
  if [[ ${SIMCTL_CHILD_GLOBE_WARM_CHECK:-} == 1 ]]; then sleep 60; else sleep 300; fi
fi
wait_for "Earth measurement saved"
if [[ ,${SIMCTL_CHILD_GLOBE_ENABLE:-}, == *,wind,* ]] && ! grep -q 'Updated wind' "$run/out"; then
  echo "Wind was requested but its texture never arrived. See $run/out" >&2
  exit 1
fi
if [[ ${SIMCTL_CHILD_MTL_DEBUG_LAYER:-} == 1 ]] && ! grep -q 'Metal API Validation Enabled' "$run/err" "$run/out"; then
  echo "Metal validation did not start. See $run/err" >&2
  exit 1
fi
container=$(xcrun simctl get_app_container "$sim" "$app" data)
cp "$container/Library/Caches/globe-benchmark.json" "$run/metrics.json"
cp "$container/Library/Caches/globe-frames.csv" "$run/frames.csv"
for stage in before after ground-before ground-after; do
  if python3 -c 'import json,sys; sys.exit(sys.argv[2] not in json.load(open(sys.argv[1])).get("skyCaptures", []))' \
      "$run/metrics.json" "globe-sky-$stage.jpg"; then
    cp "$container/Library/Caches/globe-sky-$stage.jpg" "$run/sky-$stage.jpg"
  fi
done
echo "Results saved in $run/metrics.json"
plutil -extract totals json -o - "$run/metrics.json"
printf '\n'
