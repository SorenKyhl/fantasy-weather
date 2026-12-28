#!/bin/bash
# The caller supplies the ID of one booted iPhone 18 Pro simulator.
# Both frames use fixed UTC, motion phase, camera and bundled observations.
set -euo pipefail
cd "$(dirname "$0")/.."
sim=${1:?Usage: bash tool/capture-polish.sh SIMULATOR_UDID clouds|light}
out="${GLOBE_MEDIA:-$HOME/orchestrate/fantasy-weather/media}/globe/polish"
mkdir -p "$out"
export SIMCTL_CHILD_GLOBE_QUALITY=full SIMCTL_CHILD_MTL_DEBUG_LAYER=1
pair() {
  local label=$1 pose=$2 utc=$3 flag=$4 on=${5:-} off=${6-radar,lightning} frame side
  for side in a b; do
    export SIMCTL_CHILD_GLOBE_ENABLE="$on" SIMCTL_CHILD_GLOBE_DISABLE="$off"
    if [[ $side == a ]]; then
      export SIMCTL_CHILD_GLOBE_DISABLE="${off:+$off,}$flag"
    fi
    frame=$(bash tool/capture-simulator.sh "$sim" 6 "$pose" "$utc" 0.30 | tail -1)
    grep -q "Metal API Validation Enabled" "$(dirname "$frame")/err"
    grep -q ' 0 unavailable' "$(dirname "$frame")/out"
    printf '%s-%s %s\n' "$label" "$side" "$frame"
    sips -s format jpeg -s formatOptions 96 "$frame" --out "$out/$label-$side.jpg" >/dev/null
  done
}
case ${2:-clouds} in
  clouds)
    pair clouds-orbit 23,-92,0.9 2026-04-28T16:49:00Z fineClouds
    pair clouds-shelf 42,-129,6.33 2026-12-27T18:18:00Z fineClouds
    pair clouds-close 42,-129,22 2026-12-27T18:18:00Z fineClouds
    pair clouds-metro 42,-129,100 2026-12-27T18:18:00Z fineClouds
    pair clouds-gulf 29,-92.6,4.97 2026-12-27T22:15:00Z fineClouds cityBars ''
    ;;
  light)
    pair twilight-fresh 42,-129,9 2026-06-21T12:56:00Z twilight
    pair twilight -4,-113,6.35 2026-09-22T13:26:00Z twilight
    pair twilight-orbit 3,-113,1.05 2026-09-22T13:26:00Z twilight
    pair sunset 50,-47,6.3 2026-05-24T00:42:00Z sunset
    pair sunset-ridge 55,-132,6.8 2026-06-21T10:42:00Z sunset
    ;;
  *) echo "Expected clouds or light" >&2; exit 2 ;;
esac
