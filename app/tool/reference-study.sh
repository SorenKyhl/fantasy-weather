#!/bin/bash
# Reproduce the eight NASA comparisons on one already installed simulator.
# Keep source pixels and any intermediate frames in the local cache.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ ]]; then
  echo "Usage: $0 SIMULATOR_UDID [OUTPUT_FOLDER]" >&2
  exit 2
fi
sim=$1
mkdir -p .cache
run=$(mktemp -d "$PWD/.cache/reference.XXXXXXXX")
out=${2:-$run/compare}
export SIMCTL_CHILD_GLOBE_DISABLE=radar,lightning SIMCTL_CHILD_GLOBE_ENABLE=""
capture() {
  local frame
  frame=$(tool/capture-simulator.sh "$sim" 6 "$2" "$3" "$4" | tail -1)
  cp "$frame" "$run/$1.png"
}
capture 01 23,-92,0.9 2026-04-28T16:49:00Z 0.30
capture 02 14,-88,0.87 2026-10-28T06:58:00Z 0.30
capture 03 38.5,34,6.35 2026-12-27T21:46:00Z 0.30
capture 04 42,-129,6.33 2026-12-27T18:18:00Z 0.30
capture 05 -19,-113,4.35 2026-12-27T19:06:00Z 0.30
capture 06 28,-141,6.35 2026-12-27T16:48:00Z 0.30
capture 07 53.50,-24,6.3 2026-05-24T03:16:00Z 0.30
capture 08 13,-87,0.87 2026-04-26T17:25:00Z 0.30
swift tool/reference-sheet.swift "$run" "$out"
echo "$out"
