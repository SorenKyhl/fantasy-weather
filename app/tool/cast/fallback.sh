#!/bin/sh
# Use the source alpha or the foreground mask from the measurement pass. The fallback
# is independent of mesh and shader loading, including for memory warnings.
set -eu
cd "$(dirname "$0")/../.."
export PYTHONDONTWRITEBYTECODE=1
sources=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
out=${CAST_OUTPUT:-assets/cast}
name=${1:-mascot}
input=$("${CAST_PYTHON:-python3}" tool/cast/catalog.py source "$name")
plate="$sources/$input.png"
case "$input" in
  a_*|c_*)
    plate=".cache/cast/guide/$name-still.png"
    if [ ! -f "$plate" ]; then
      "${CAST_PYTHON:-python3}" tool/cast/catalog.py guide "$name" "$sources" .cache/cast/guide
    fi ;;
esac
mkdir -p "$out"
cwebp -quiet -q 91 -alpha_q 92 -m 6 -resize 512 512 -metadata none \
    "$plate" -o "$out/$name.webp"
