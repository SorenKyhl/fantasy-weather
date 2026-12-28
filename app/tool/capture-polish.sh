#!/bin/bash
# The caller supplies the ID of one booted iPhone 18 Pro simulator.
# Both frames use fixed UTC, motion phase, camera and bundled observations.
set -euo pipefail
cd "$(dirname "$0")/.."
sim=${1:?Usage: bash tool/capture-polish.sh SIMULATOR_UDID clouds|light|astc-a|astc-b|structure-a|structure-b}
out="${GLOBE_MEDIA:-$HOME/orchestrate/fantasy-weather/media}/globe/polish"
mkdir -p "$out"
export SIMCTL_CHILD_GLOBE_QUALITY=full SIMCTL_CHILD_MTL_DEBUG_LAYER=1
verify_install() {
  local app
  app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
  base=$(xcrun simctl get_app_container "$sim" "$app" app)/Frameworks/App.framework/flutter_assets/assets/earth
  [[ -d "$base" ]]
}
sides=(a b)
pair() {
  local label=$1 pose=$2 utc=$3 flag=$4 on=${5:-} off=${6-radar,lightning} frame side
  for side in "${sides[@]}"; do
    export SIMCTL_CHILD_GLOBE_ENABLE="$on" SIMCTL_CHILD_GLOBE_DISABLE="$off"
    if [[ $side == a && -n $flag ]]; then
      export SIMCTL_CHILD_GLOBE_DISABLE="${off:+$off,}$flag"
    fi
    frame=$(bash tool/capture-simulator.sh "$sim" 6 "$pose" "$utc" 0.30 | tail -1)
    grep -q "Metal API Validation Enabled" "$(dirname "$frame")/err"
    grep -q ' 0 unavailable' "$(dirname "$frame")/out"
    printf '%s-%s %s\n' "$label" "$side" "$frame"
    sips -s format jpeg -s formatOptions 96 "$frame" --out "$out/$label-$side.jpg" >/dev/null
  done
}
case ${2:-clouds} in
  clouds)
    pair clouds-orbit 23,-92,0.9 2026-04-28T16:49:00Z fineClouds
    pair clouds-shelf 42,-129,6.33 2026-12-27T18:18:00Z fineClouds
    pair clouds-close 42,-129,22 2026-12-27T18:18:00Z fineClouds
    pair clouds-metro 42,-129,100 2026-12-27T18:18:00Z fineClouds
    pair clouds-gulf 29,-92.6,4.97 2026-12-27T22:15:00Z fineClouds cityBars ''
    ;;
  light)
    pair twilight-fresh 42,-129,9 2026-06-21T12:56:00Z twilight
    pair twilight -4,-113,6.35 2026-09-22T13:26:00Z twilight
    pair twilight-orbit 3,-113,1.05 2026-09-22T13:26:00Z twilight
    pair sunset 50,-47,6.3 2026-05-24T00:42:00Z sunset
    pair sunset-ridge 55,-132,6.8 2026-06-21T10:42:00Z sunset
    ;;
  astc-a|astc-b)
    # Storage is part of the build. Refuse to label a frame if the app
    # has the wrong format or a stale copy of both sets of maps.
    sides=("${2#astc-}")
    verify_install
    for map in day relief; do
      if [[ $2 == astc-a ]]; then
        [[ -s "$base/$map.jpg" && ! -e "$base/$map.ktx.lzfse" ]]
      else
        [[ -s "$base/$map.ktx.lzfse" && ! -e "$base/$map.jpg" ]]
      fi
    done
    pair astc-world 23,-92,0.90 2026-04-28T16:49:00Z '' '' clouds,radar,lightning
    pair astc-rockies 42,-114,1.85 2026-08-30T16:00:00Z '' '' clouds,radar,lightning
    pair astc-relief 31,85,3.20 2026-09-28T03:24:00Z '' '' clouds,radar,lightning
    pair astc-islands 23,-78,6.32 2026-06-21T16:18:00Z '' '' clouds,radar,lightning
    pair astc-frost 62,-38,2.0 2026-06-18T13:33:00Z '' '' clouds,radar,lightning
    pair astc-home 36,-97.45,1.92 2026-06-21T17:00:00Z '' cityBars ''
    pair astc-field 43,-122,13 2026-08-14T19:15:00Z '' '' clouds,radar,lightning
    pair astc-lights 41,-74,8.3 2026-12-27T03:10:00Z '' '' clouds,radar,lightning
    pair astc-zoom 37.77,-122.42,100 2026-06-21T17:00:00Z '' '' clouds,radar,lightning
    ;;
  structure-a|structure-b)
    sides=("${2#structure-}")
    verify_install
    out="$out/structure"
    mkdir -p "$out"
    if [[ $2 == structure-a ]]; then
      git show a95faf8:app/assets/earth/cloud-relief.jpg | cmp - "$base/cloud-relief.jpg"
    else
      cmp assets/earth/cloud-relief.jpg "$base/cloud-relief.jpg"
    fi
    pair clouds-close 42,-129,22 2026-12-27T18:18:00Z '' '' radar,lightning
    pair clouds-shelf 42,-129,6.33 2026-12-27T18:18:00Z '' '' radar,lightning
    pair clouds-bank 43.8,-128,16.2 2026-12-27T18:18:00Z '' '' radar,lightning
    pair clouds-dense 43,-127,36 2026-12-27T18:18:00Z '' '' radar,lightning
    pair clouds-metro 42,-129,100 2026-12-27T18:18:00Z '' '' radar,lightning
    pair clouds-dawn 42,-129,9 2026-06-21T12:56:00Z '' '' radar,lightning
    pair clouds-gulf 29,-92.6,4.97 2026-12-27T22:15:00Z '' cityBars ''
    pair clouds-breaks 52,-143,28 2026-12-27T20:03:00Z '' '' radar,lightning
    pair clouds-orbit 23,-92,0.9 2026-04-28T16:49:00Z '' '' radar,lightning
    pair clouds-tropics -8,-113,28 2026-09-22T19:42:00Z '' '' radar,lightning
    ;;
  *) echo "Expected clouds, light, astc-a, astc-b, structure-a or structure-b" >&2; exit 2 ;;
esac
