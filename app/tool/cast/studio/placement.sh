#!/bin/bash
# Offline camera and hit timing study with the cue-enabled app sources.
set -euo pipefail
cd "$(dirname "$0")/../../.."
dir=.cache/cast/studio-tools
root="${CAST_MEDIA:-$HOME/orchestrate/fantasy-weather/media/cast}/studio"
media="$root/framing"
mkdir -p "$dir" "$media" "$root/stage-fit"
sources=(tool/cast/Contacts.swift tool/cast/studio/{Take,Placement}.swift
         ios/Runner/{GlobeMath,CastAnimation,CastMotion,CastGrip,CastInteraction,CastChoreography,CastPose,CastMesh,CastAsset,CastAnchor,CastCue}.swift)
xcrun swiftc -D CAST_TAKES -O -whole-module-optimization "${sources[@]}" -o "$dir/placement"
"$dir/placement" "${CAST_OUTPUT:-assets/cast}" "$media/points.json"
"$dir/placement" "${CAST_OUTPUT:-assets/cast}" "$root/stage-fit/points.json" --stages
if [[ ${CAST_REVIEW:-1} == 1 ]]; then
  xcrun swiftc -D CAST_TAKES -D CAST_SCREEN -O -whole-module-optimization "${sources[@]}" \
    tool/cast/Studio.swift ios/Runner/CastRenderer.swift -o "$dir/screen"
  "${CAST_PYTHON:-python3}" tool/cast/studio/framing.py
  "${CAST_PYTHON:-python3}" tool/cast/studio/reward_fit.py
  "${CAST_PYTHON:-python3}" tool/cast/studio/stage_fit.py
  "${CAST_PYTHON:-python3}" tool/cast/studio/headroom.py
fi
