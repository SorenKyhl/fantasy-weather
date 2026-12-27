#!/bin/bash
# Make a fresh, synchronized A/B sequence in the ignored cache. Point at one
# booted iPhone 18 Pro simulator with the current build installed.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ ]]; then
  echo "Usage: $0 SIMULATOR_UDID" >&2
  exit 2
fi
sim=$1
mkdir -p .cache
out=$(mktemp -d "$PWD/.cache/comparisons.XXXXXXXX")
echo "$out"
capture() {
  local name=$1 stage=$2 pose=$3 time=$4 elapsed=$5 disable=${6:-} enable=${7:-}
  local frame
  frame=$(SIMCTL_CHILD_GLOBE_ENABLE="$enable" SIMCTL_CHILD_GLOBE_DISABLE="$disable" \
    SIMCTL_CHILD_GLOBE_METRIC=rain SIMCTL_CHILD_GLOBE_PERIOD=week \
    tool/capture-simulator.sh "$sim" "$stage" "$pose" "2026-12-27T${time}Z" "$elapsed" | tail -1)
  sips -s format jpeg -s formatOptions 91 "$frame" --out "$out/$name.jpg" >/dev/null
  echo "$name"
}
capture 01-surface-a 1 25,-73,1 19:50:00 1.10 terrain,water
capture 01-surface-b 1 25,-73,1 19:50:00 1.10
capture 02-lights-a 1 35,-88,1.6 05:02:00 0.05
capture 02-lights-b 2 35,-88,1.6 05:02:00 0.05
dusk=(24,-81,1 22:36:00 3.19)
capture 03-atmosphere-a 2 "${dusk[@]}"
capture 03-atmosphere-b 3 "${dusk[@]}"
cp "$out/03-atmosphere-b.jpg" "$out/04-clouds-a.jpg"
capture 04-clouds-b 4 "${dusk[@]}"
cp "$out/04-clouds-b.jpg" "$out/05-overlays-a.jpg"
capture 05-overlays-b 5 "${dusk[@]}"
cp "$out/05-overlays-b.jpg" "$out/06-post-a.jpg"
capture 06-post-b 6 "${dusk[@]}"
skyline=(29,-92.6,4.97 22:15:00 1)
capture 07-city-bars-a 6 "${skyline[@]}" cityBars
capture 07-city-bars-b 6 "${skyline[@]}" "" cityBars
