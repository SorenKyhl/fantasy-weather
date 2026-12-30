#!/bin/sh
# Resize directly from the approved transparent export. The display fallback
# is independent of mesh and shader loading, including for memory warnings.
set -eu
cd "$(dirname "$0")/../.."
export PYTHONDONTWRITEBYTECODE=1
sources=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
out=${CAST_OUTPUT:-assets/cast}
name=${1:-mascot}
input=$("${CAST_PYTHON:-python3}" tool/cast/catalog.py source "$name")
mkdir -p "$out"
cwebp -quiet -q 91 -alpha_q 92 -m 6 -resize 512 512 -metadata none \
    "$sources/$input.png" -o "$out/$name.webp"
