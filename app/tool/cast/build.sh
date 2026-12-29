#!/bin/bash
# Everything from the approved transparent art to a shippable model.
set -euo pipefail
cd "$(dirname "$0")/../.."
name=${1:-mascot}
export PYTHONDONTWRITEBYTECODE=1
root="$PWD/.cache/cast"
art=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
media=${CAST_MEDIA:-"$HOME/orchestrate/fantasy-weather/media/cast"}
python=${CAST_PYTHON:-python3}
blender=${BLENDER:-blender}
if [[ ! $name == mascot ]]; then echo "Unknown cast member" >&2; exit 2; fi
mkdir -p "$root/$name" "$root/guide" "$media/turnaround" assets/cast
"$python" tool/cast/guides.py "$art" "$root/guide"
rsvg-convert -w 2048 "$root/guide/$name.svg" -o "$media/turnaround/$name-guide.png"
"$blender" -b --factory-startup --disable-autoexec -t 4 --python-exit-code 1 \
  --python "$PWD/tool/cast/blender_build.py" -- "$name" "$root/guide/$name.json" "$root/$name"
xcrun swiftc -O -late tool/pack-astc.swift tool/cast/Pack.swift -o "$root/pack"
"$root/pack" "$root/$name" "assets/cast/$name.cast"
tool/cast/fallback.sh
if [[ ${CAST_REVIEW:-1} == 1 ]]; then tool/cast/review.sh "$name"; fi
