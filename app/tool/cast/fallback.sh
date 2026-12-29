#!/bin/sh
# Resize directly from the approved transparent export. The display fallback
# is independent of mesh and shader loading, including for memory warnings.
set -eu
cd "$(dirname "$0")/../.."
sources=${CAST_SOURCE:-"$HOME/orchestrate/fantasy-weather/ux/onboarding/assets"}
mkdir -p assets/cast
cwebp -quiet -q 91 -alpha_q 92 -m 6 -resize 512 512 -metadata none \
    "$sources/m_wave.png" -o assets/cast/mascot.webp
