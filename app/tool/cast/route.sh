#!/bin/bash
# Run on an explicitly chosen simulator with Runner already installed.
# Keep recordings, intermediate models and timings outside the app bundle.
set -euo pipefail
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ || -z ${2:-} ]]; then
  echo "Usage: $0 SIMULATOR_UDID EMPTY_OUTPUT_DIRECTORY" >&2
  exit 2
fi
mkdir -p "$2"
target=$(cd "$2" && pwd)
cd "$(dirname "$0")/../.."
sim=$1
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
cache=$(xcrun simctl get_app_container "$sim" "$app" data)/Library/Caches
mkdir -p .cache "$cache"
run=$(mktemp -d "$PWD/.cache/cast-route.XXXXXXXX")
python3 -B tool/cast/study.py "$run/cast-study.glb"
cp "$run/cast-study.glb" "$cache/cast-study.glb"
export SIMCTL_CHILD_NSUnbufferedIO=YES SIMCTL_CHILD_MTL_DEBUG_LAYER=0
export SIMCTL_CHILD_GLOBE_UTC=2026-12-27T17:36:00Z SIMCTL_CHILD_GLOBE_POSE=29,-88,1
export SIMCTL_CHILD_GLOBE_ENABLE=cityBars SIMCTL_CHILD_GLOBE_DISABLE=rotation,network,cities

launch() {
  local route=$1 folder=$2 marker=$3
  mkdir "$folder"
  SIMCTL_CHILD_GLOBE_CAST_ROUTE="$route" xcrun simctl launch --terminate-running-process \
    --stdout="$folder/out" --stderr="$folder/err" "$sim" "$app"
  for _ in {1..420}; do
    if grep -Eq 'Earth startup:|Earth frame failed|MTLCommandBufferErrorDomain|failed assertion|Fatal error' \
        "$folder/out" "$folder/err" 2>/dev/null; then break; fi
    if grep -q "$marker" "$folder/out" 2>/dev/null && grep -q "Cast route $route" "$folder/out"; then
      echo "$folder complete"
      return
    fi
    sleep 0.1
  done
  echo "Missing route $route or $marker. See $folder" >&2
  exit 1
}
# Separate the fixed-pose stills from all measured intervals.
export SIMCTL_CHILD_GLOBE_MODE=capture SIMCTL_CHILD_GLOBE_CAST_TIME=0.10 SIMCTL_CHILD_GLOBE_FRAME=2.1
for r in off skin scene vat; do
  launch "$r" "$target/$r" "Earth capture settled"
  sleep 0.3
  xcrun simctl io "$sim" screenshot "$target/$r.png"
done
unset SIMCTL_CHILD_GLOBE_CAST_TIME SIMCTL_CHILD_GLOBE_FRAME
export SIMCTL_CHILD_GLOBE_MODE=cast
for name in off-1 skin-1 scene-1 vat-1 vat-2 scene-2 skin-2 off-2; do
  launch "${name%-*}" "$target/$name" "Earth measurement saved"
  cp "$cache/globe-benchmark.json" "$target/$name/"
  cp "$cache/globe-frames.csv" "$target/$name/"
done
python3 tool/cast/route_report.py "$target"
