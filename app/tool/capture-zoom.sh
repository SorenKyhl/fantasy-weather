#!/bin/bash
# Pair the exact same lens, sun, weather and frame with streaming off and on.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${1:?Usage: bash tool/capture-zoom.sh SIMULATOR_UDID}"
root="${GLOBE_MEDIA:-$HOME/orchestrate/fantasy-weather/media}/globe/sharpness"
mkdir -p "$root"
capture() {
  local city=$1 pose=$2 date=$3 z side file
  for z in 6.35 30 100; do
    for side in a b; do
      export SIMCTL_CHILD_GLOBE_ENABLE="" SIMCTL_CHILD_GLOBE_DISABLE=""
      if [[ $side == a ]]; then
        export SIMCTL_CHILD_GLOBE_DISABLE=network
      else
        export SIMCTL_CHILD_GLOBE_ENABLE=network
      fi
      file=$(bash tool/capture-simulator.sh "$sim" 6 "$pose,$z" "$date" 1 | tail -1)
      grep 'Earth detail' "$(dirname "$file")/out"
      sips -s format jpeg -s formatOptions 96 "$file" --out "$root/$city-$z-$side.jpg" >/dev/null
    done
  done
}
sim=$1
capture sf '37.77,-122.42' 2026-06-21T17:00:00Z
capture ny '40.735,-73.98' 2026-12-27T03:15:00Z
swift tool/zoom-plates.swift "$root" docs/captures
