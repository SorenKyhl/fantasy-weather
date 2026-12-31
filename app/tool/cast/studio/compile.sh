#!/bin/bash
# Mac-only authoring and review binaries. Use the app's unmodified rig and pass.
set -euo pipefail
cd "$(dirname "$0")/../../.."
dir=.cache/cast/studio-tools
mkdir -p "$dir"
rig=(ios/Runner/{GlobeMath,CastAnimation,CastMotion,CastGrip,CastInteraction,CastChoreography,CastPose,CastMesh}.swift)
case "${1:-all}" in
  all|bake)
    xcrun swiftc "${OPT:--O}" -whole-module-optimization tool/cast/studio/{Take,Bake,ToyFloor,Signature,SignatureScores,WeatherActors,WeatherProps,Title,Cloud,Gestures,Toys,Paired,Portraits,Rivals,Picks,Idles,Seasons,CloseGauge,Prizes}.swift "${rig[@]}" -o "$dir/bake"
    ;;
esac
case "${1:-all}" in
  all|studio)
    xcrun swiftc -D CAST_TAKES -O -whole-module-optimization tool/cast/Studio.swift \
      tool/cast/studio/Take.swift "${rig[@]}" ios/Runner/{CastAsset,CastRenderer}.swift -o "$dir/render"
    ;;
esac
case "${1:-all}" in
  all|audit)
    xcrun swiftc -D CAST_TAKES "${OPT:--O}" -whole-module-optimization tool/cast/Contacts.swift tool/cast/studio/{Take,Audit,ToyFloor,SignatureCheck,WeatherCheck,RivalCheck,TitleCheck,PairCheck,GaugeCheck}.swift \
      "${rig[@]}" ios/Runner/CastAsset.swift -o "$dir/audit"
    ;;
esac
