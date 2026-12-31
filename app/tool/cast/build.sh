#!/bin/bash
# Regenerate a single model or a whole group from the approved local art.
set -euo pipefail
cd "$(dirname "$0")/../.."
export PYTHONDONTWRITEBYTECODE=1
root="$PWD/.cache/cast"
art=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
media=${CAST_MEDIA:-"$HOME/orchestrate/fantasy-weather/media/cast"}
out=${CAST_OUTPUT:-assets/cast}
python=${CAST_PYTHON:-python3}
blender=${BLENDER:-blender}
case "${1:-mascot}" in
  pieces|props|rewards|weather|titleGauge|snowDump|rainBurst|heatShimmer|coldSnap|stamp|crown|snowPuff|*Trophy|*Badge|inviteTicket) exec "$python" tool/cast/build_pieces.py "$@" ;;
  motions) shift; exec tool/cast/studio/build.sh "$@" ;;
  cities|league|city*) exec "$python" tool/cast/build_cities.py "$@" ;;
esac
names=$("$python" tool/cast/catalog.py list "${1:-mascot}")
mkdir -p "$root/guide" "$media/turnaround" "$out"
xcrun swiftc -O -late tool/pack-astc.swift tool/cast/Pack.swift -o "$root/pack"
for name in $names; do
  mkdir -p "$root/$name"
  if [[ $name == mascot ]]; then
    "$python" tool/cast/guides.py "$art" "$root/guide"
  else
    "$python" tool/cast/catalog.py guide "$name" "$art" "$root/guide"
  fi
  rsvg-convert -w 2048 "$root/guide/$name.svg" -o "$media/turnaround/$name-guide.png"
  "$blender" -b --factory-startup --disable-autoexec -t 4 --python-exit-code 1 \
    --python "$PWD/tool/cast/blender_build.py" -- "$name" "$root/guide/$name.json" "$root/$name"
  "$root/pack" "$root/$name" "$out/$name.cast"
  tool/cast/fallback.sh "$name"
done
if [[ ${CAST_REVIEW:-1} == 1 ]]; then tool/cast/review.sh "${1:-mascot}"; fi
if [[ ${1:-mascot} == all ]]; then
  "$python" tool/cast/build_cities.py cities
  "$python" tool/cast/build_pieces.py pieces
  CAST_INPUT="$out" tool/cast/studio/build.sh
  if [[ ${CAST_REVIEW:-1} == 1 ]]; then
    "$python" tool/cast/studio/models.py
    "$python" tool/cast/studio/models.py avatars
    "$python" tool/cast/studio/models.py coldGauge
    "$python" tool/cast/studio/cold.py
    "$python" tool/cast/studio/collection.py
    "$python" tool/cast/studio/roster.py
    "$python" tool/cast/studio/stagger.py
    tool/cast/studio/placement.sh
    "$python" tool/cast/studio/tour.py
    "$python" tool/cast/studio/parade.py
    "$python" tool/cast/studio/signature_reel.py
    "$python" tool/cast/studio/weather_reel.py
    "$python" tool/cast/studio/rival_reel.py
    "$python" tool/cast/studio/title_reel.py
    "$python" tool/cast/studio/boards.py
    "$python" tool/cast/studio/verify.py --complete
    "$python" tool/cast/studio/gallery.py
  fi
fi
