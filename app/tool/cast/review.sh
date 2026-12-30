#!/bin/bash
# Real geometry, rig, materials and HDR post. Bulk evidence is local only.
set -euo pipefail
cd "$(dirname "$0")/../.."
export PYTHONDONTWRITEBYTECODE=1
python=${CAST_PYTHON:-python3}
names=$("$python" tool/cast/catalog.py list "${1:-mascot}")
root="$PWD/.cache/cast"
art=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
media=${CAST_MEDIA:-"$HOME/orchestrate/fantasy-weather/media/cast"}
out=${CAST_OUTPUT:-assets/cast}
mkdir -p "$root" "$media/turnaround"
xcrun swiftc -O tool/cast/Studio.swift \
  ios/Runner/{GlobeMath,CastAnimation,CastMotion,CastGrip,CastInteraction,CastChoreography,CastPose,CastMesh,CastAsset,CastRenderer}.swift -o "$root/studio"
video() { ffmpeg -nostdin -y -loglevel error "$@"; }
view() {
  CLIP=$1 START=$2 SCALE=$3 CENTER=$4 FOOT=$5 ANGLE=$6 SIZE=1200 "$root/studio" "$asset" "$work/view.raw"
  video -f rawvideo -pix_fmt rgba -s 1200x1200 -i "$work/view.raw" \
      -vf scale=720:720:flags=lanczos -frames:v 1 "$work/$7.png"
}
pair() {
  view "$1" "$2" "$3" "$4" "$5" "$6" "$1"
  video -i "$art/$7.png" -i "$work/$1.png" -filter_complex \
    'color=c=0x030615:s=720x720[bg];[0]scale=720:720:flags=lanczos[a];[bg][a]overlay=format=rgb[l];[1]format=rgb24[r];[l][r]hstack=2' \
    -frames:v 1 "$dst/${8:-$1-pair}.png"
}
movie() {
  local file=$1
  shift
  env SIZE=768 FPS="$fps" "$@" "$root/studio" "$asset" "$work/motion.raw"
  video -f rawvideo -pix_fmt rgba -s 768x768 -r "$fps" -i "$work/motion.raw" -c:v libx264 \
      -pix_fmt yuv420p -crf 16 -movflags +faststart -an "$dst/$file.mp4"
  : > "$work/motion.raw"
}

for name in $names; do
  work="$root/$name"
  dst="$media/$name"
  asset="$out/$name.cast"
  mkdir -p "$work" "$dst"
  fps=30
  case "$name" in mascot|*Gauge|lightning|*Avatar) fps=60 ;; esac
  # Front, side, back, three-quarter. Undo the pose's own head turn.
  if [[ $name == mascot ]]; then
    # The first frame is now the lead-in. Compare the gesture at its accent.
    pair wave .66 .334 .476 .87 0 m_wave
    pair point .83 .347 .5 .87 0 m_point
    pair rain .82 .33 .487 .848 0 m_rain
    pair snow .69 .333 .5 .87 0 m_snow
    pair heat .93 .323 .451 .87 0 m_heat
    pair cheer .265 .277 .493 .906 0 m_cheer
    pair gauge 1.33 .298 .481 .841 0 m_gauge
    pair wait 1.06 .347 .5 .87 0 m_wait
    pair oops .54 .347 .5 .87 0 m_oops
    for i in 0 1 2 3; do
      angles=(-16 74 164 20)
      view wave .66 .318 .50 .857 "${angles[i]}" "angle$i"
    done
    movie turntable SPIN=1 START=.66 FRAMES=360 ANGLE=-16 SCALE=.318 CENTER=.5 FOOT=.849
    movie dance CLIP=dance FRAMES=240 SCALE=.294 CENTER=.493 FOOT=.906
    movie shuffle CLIP=shuffle FRAMES=216 SCALE=.294 CENTER=.493 FOOT=.906
  else
    camera=$("$python" tool/cast/catalog.py camera "$name" "$root/guide")
    read -r source cx foot size pitch fill yaw ground <<< "$camera"
    export PITCH=$pitch FILL=$fill
    GROUND=$ground pair wave 0 "$size" "$cx" "$foot" "$yaw" "$source" pair
    angles=(0 90 180 36)
    still=.397 spin=.396 event=.404 anchor=.90
    if [[ $source == c_* ]]; then
      # Wide islands need side clearance during the turn.
      still=.367 spin=.367 event=.367 anchor=.873
    fi
    for i in 0 1 2 3; do
      view wave 0 "$still" .50 "$anchor" "${angles[i]}" "angle$i"
    done
    movie turntable SPIN=1 FRAMES=$((6*fps)) SCALE="$spin" CENTER=.5 FOOT="$anchor"
    if [[ $source == w_* ]]; then
      movie fill CYCLE=1 FRAMES=$((4*fps)) SCALE="$event" CENTER=.5 FOOT="$anchor"
    else
      movie glimmer GLIMMER=1 FRAMES=$((4*fps)) SCALE="$event" CENTER=.5 FOOT="$anchor"
    fi
    unset FILL PITCH
  fi
  video -i "$work/angle%d.png" -vf 'scale=512:512:flags=lanczos,tile=4x1' \
    -frames:v 1 "$media/turnaround/$name.png"
  : > "$work/view.raw"
done
