#!/bin/bash
# Compare the two paths on the same native drawable. The distant pair
# exercises the combined pass. The metro pair forces native terrain.
set -euo pipefail
cd "$(dirname "$0")/.."
sim=${1:?Usage: bash tool/capture-quality.sh SIMULATOR_UDID}
out="${GLOBE_MEDIA:-$HOME/orchestrate/fantasy-weather/media}/globe/quality"
mkdir -p "$out"
pair() {
  local name=$1 pose=$2 sun=$3 enable=$4 disable=$5 mode frame
  for mode in full efficient; do
    export SIMCTL_CHILD_GLOBE_QUALITY="$mode" SIMCTL_CHILD_GLOBE_ENABLE="$enable"
    export SIMCTL_CHILD_GLOBE_DISABLE="$disable"
    frame=$(bash tool/capture-simulator.sh "$sim" 6 "$pose" "$sun" 1 | tail -1)
    printf '%s %s %s\n' "$name" "$mode" "$frame"
    grep 'Earth detail' "$(dirname "$frame")/out"
    sips -s format jpeg -s formatOptions 96 "$frame" --out "$out/$name-$mode.jpg" >/dev/null
  done
}
pair sf '37.77,-122.42,100' 2026-06-21T17:00:00Z network ''
pair ny '40.735,-73.98,100' 2026-12-27T03:15:00Z network ''
pair orbit '24,-81,1' 2026-12-27T22:36:00Z '' network
pair ground '37.77,-122.42,100' 2026-06-21T17:00:00Z network 'atmosphere,clouds'
pair day-bars '32,-99,4.9' 2026-06-21T17:00:00Z cityBars,network ''
pair night-bars '35,-92,5.4' 2026-12-27T03:15:00Z cityBars,network ''
