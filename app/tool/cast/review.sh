#!/bin/bash
# Real geometry, rig, materials and HDR post. Bulk evidence is local only.
set -euo pipefail
cd "$(dirname "$0")/../.."
name=${1:-mascot}
root="$PWD/.cache/cast"
art=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
media=${CAST_MEDIA:-"$HOME/orchestrate/fantasy-weather/media/cast"}
work="$root/$name"
dst="$media/$name"
asset="assets/cast/$name.cast"
mkdir -p "$work" "$dst" "$media/turnaround"
xcrun swiftc -O tool/cast/Studio.swift \
  ios/Runner/{GlobeMath,CastAnimation,CastPose,CastMesh,CastAsset,CastRenderer}.swift -o "$root/studio"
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
    -frames:v 1 "$dst/$1-pair.png"
}
movie() {
  local file=$1
  shift
  env SIZE=768 FPS=30 "$@" "$root/studio" "$asset" "$work/motion.raw"
  video -f rawvideo -pix_fmt rgba -s 768x768 -r 30 -i "$work/motion.raw" -c:v libx264 \
      -pix_fmt yuv420p -crf 16 -movflags +faststart -an "$dst/$file.mp4"
  : > "$work/motion.raw"
}

# Front, side, back, three-quarter. Undo the pose's own head turn.
if [[ $name == mascot ]]; then
  pair wave 0 .402 .463 .884 0 m_wave
  pair point 0 .387 .534 .878 0 m_point
  pair rain 0 .365 .468 .855 0 m_rain
  pair snow 0 .369 .466 .856 0 m_snow
  pair heat 0 .362 .429 .857 0 m_heat
  pair cheer .265 .307 .484 .941 0 m_cheer
  pair gauge 0 .382 .463 .88 0 m_gauge
  pair wait 0 .383 .483 .839 0 m_wait
  pair oops 0 .382 .475 .882 0 m_oops
  for i in 0 1 2 3; do
    angles=(-16 74 164 20)
    view wave 0 .342 .50 .857 "${angles[i]}" "angle$i"
  done
  movie turntable SPIN=1 FRAMES=180 ANGLE=-16 SCALE=.346 CENTER=.5 FOOT=.849
  movie dance CLIP=dance FRAMES=120 SCALE=.325 CENTER=.5 FOOT=.834
  movie shuffle CLIP=shuffle FRAMES=120 SCALE=.325 CENTER=.5 FOOT=.834
fi
video -i "$work/angle%d.png" -vf 'scale=512:512:flags=lanczos,tile=4x1' \
    -frames:v 1 "$media/turnaround/$name.png"
