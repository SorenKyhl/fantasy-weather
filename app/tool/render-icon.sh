#!/bin/sh
# Extract the square center from the actual Metal capture, excluding system UI.
set -eu
cd "$(dirname "$0")/.."
catalog=ios/Runner/Assets.xcassets/AppIcon.appiconset
for logo in "$catalog"/Icon-App-*.png; do
    px=$(sips -g pixelWidth "$logo" | awk '/pixelWidth:/ {print $2}')
    ffmpeg -v error -nostdin -y -i docs/captures/06-post-b.jpg \
        -vf "crop=iw:iw,scale=$px:$px:flags=lanczos,format=rgb24" -frames:v 1 -update 1 "$logo"
done
