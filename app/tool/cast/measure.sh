#!/bin/bash
# Paired 16 s captures on an already installed build. Supply one explicit
# target. On physical hardware the caller owns and releases the phone lock.
set -euo pipefail
if [[ $# -lt 3 || $# -gt 4 || ! $1 =~ ^(simulator|device)$ ]]; then
  echo "Usage: $0 simulator|device TARGET_ID NEW_RESULTS_FOLDER [model]" >&2
  exit 2
fi
mkdir -p "$3"
out=$(cd "$3" && pwd)
cd "$(dirname "$0")/../.."
model=${4:-mascot}
[[ $model =~ ^[a-zA-Z]+$ && -f "assets/cast/$model.cast" ]] ||
  { echo "Expected one bundled cast model" >&2; exit 2; }
export GLOBE_CAST_MODEL="$model" SIMCTL_CHILD_GLOBE_CAST_MODEL="$model"
if [[ -n ${GLOBE_CAST_ACTION:-} ]]; then
  case "$model:$GLOBE_CAST_ACTION" in
    mascot:welcome|mascot:lean|mascot:measure|mascot:hug|mascot:snow|mascot:bump|mascot:spin|mascot:peek|mascot:slip|*Avatar:nudge) ;;
    *) echo "Unknown cast pairing" >&2; exit 2 ;;
  esac
  export SIMCTL_CHILD_GLOBE_CAST_ACTION="$GLOBE_CAST_ACTION"
fi
if [[ -n ${GLOBE_CAST_FILL:-} ]]; then export SIMCTL_CHILD_GLOBE_CAST_FILL="$GLOBE_CAST_FILL"; fi
if [[ $1 == device ]]; then
  owner="$HOME/orchestrate/fantasy-weather/locks/iphone/owner"
  [[ ! -d "$HOME/orchestrate/fantasy-weather/locks" || $(cat "$owner") == globe ]] ||
     { echo "Acquire the iPhone lock for globe first" >&2; exit 1; }
fi
for mode in off on; do
  mkdir "$out/$mode"
  log=$(mktemp "$PWD/.cache/cast-trial.XXXXXXXX")
  GLOBE_CAST_DEMO=$mode SIMCTL_CHILD_GLOBE_CAST_DEMO=$mode SIMCTL_CHILD_MTL_DEBUG_LAYER=0 \
    "tool/measure-$1.sh" "$2" cast >"$log" 2>&1 || { tail -16 "$log"; exit 1; }
  p=$(sed -n 's/^Results saved in //; /\/metrics\.json$/p' "$log" | tail -1)
  test -f "$p" || { echo "Missing measurement in $log" >&2; exit 1; }
  cp "$p" "$(dirname "$p")/frames.csv" "$out/$mode/"
  echo "$mode saved to $out/$mode"
done
python3 tool/cast/timing.py "$out" "$model" "${GLOBE_CAST_ACTION:-}"
