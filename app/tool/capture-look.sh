#!/bin/bash
# Capture the installed shader in each comparison view, or name one view.
# See docs/captures/look for the changes between the two sides of each pair.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ ]]; then
  echo "Usage: $0 SIMULATOR_UDID [VIEW]" >&2
  exit 2
fi
sim=$1
view=${2:-}
mkdir -p .cache
out=$(mktemp -d "$PWD/.cache/look.XXXXXXXX")
capture() {
  [[ -z $view || $view == "$1" ]] || return 0
  local frame
  frame=$(SIMCTL_CHILD_GLOBE_DISABLE="$5" SIMCTL_CHILD_GLOBE_ENABLE="$6" \
    tool/capture-simulator.sh "$sim" 6 "$2" "$3" "$4" | tail -1)
  sips -s format jpeg -s formatOptions 91 "$frame" --out "$out/$1.jpg" >/dev/null
}
capture 06-twilight 3,-113,1.05 2026-09-22T13:26:00Z .30 "radar,lightning" ""
capture 06-cloudtops 28,-141,6.35 2026-12-27T16:48:00Z 0.30 "radar,lightning" ""
capture 07-clouds 42,-129,6.33 2026-12-27T18:18:00Z 0.30 "radar,lightning" ""
capture 07-orbit 23,-92,0.9 2026-04-28T16:49:00Z 0.30 "radar,lightning" ""
capture 07-gulf 29,-92.6,4.97 2026-12-27T22:15:00Z 1 "" "cityBars"
capture 06-falloff 3,-113,1.05 2026-09-22T13:26:00Z 0.30 "radar,lightning,clouds,night,stars,water" ""
capture 06-close -4,-113,6.35 2026-09-22T13:26:00Z .30 "radar,lightning" ""
capture 08-glint -19,-113,4.35 2026-12-27T19:06:00Z 0.30 "radar,lightning" ""
capture 08-ocean 5,-85,1.25 2026-03-19T18:20:00Z .30 "radar,lightning" ""
capture 09-land 35.8,-113.8,6.28 2026-12-27T18:20:00Z 1 "radar,lightning,clouds" ""
capture 09-terrain 39,-111,5.9 2026-12-27T23:26:00Z .30 "radar,lightning" ""
capture 09-alps 47,9,5.8 2026-07-02T13:30:00Z 1 "radar,lightning,clouds" ""
capture 10-orbit 41,16,1.03 2026-12-27T23:06:00Z .30 "radar,lightning" ""
capture 10-atmosphere 50,8.8,6.22 2026-12-27T21:25:00Z .30 "radar,lightning" ""
capture 10-crescent 14,-88,0.87 2026-10-28T06:58:00Z 0.30 "radar,lightning" ""
capture 11-gulf 29,-92.6,4.97 2026-12-27T01:46:00Z 1 "" "cityBars"
capture 11-cities 49.5,7.2,6.24 2026-12-27T23:00:00Z .30 "radar,lightning" ""
capture 11-lights 38.5,34,6.35 2026-12-27T21:46:00Z 0.30 "radar,lightning" ""
if [[ -n $view && ! -s "$out/$view.jpg" ]]; then
  echo "No matching view" >&2
  exit 2
fi
echo "$out"
