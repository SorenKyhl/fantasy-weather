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
if [[ -n $view && ! -s "$out/$view.jpg" ]]; then
  echo "No matching view" >&2
  exit 2
fi
echo "$out"
