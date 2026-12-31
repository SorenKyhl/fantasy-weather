#!/bin/bash
# Runs one scripted route of the game screens on an installed build and
# copies the frame report back. It never builds, installs or signs.
#
#   measure-screens.sh DEVICE_OR_SIMULATOR_ID idle|rows|drag|fly|duel|tabs|lists|win|draft|celebrate|moment [OUTPUT_DIR]
#
# The route is scripted: a Dart finger drags the rows or the city card through Flutter's own
# pointer path, a city opens through the call a tap on its bar makes, and
# the duel opens with a scripted tap on the first row, and the win opens the
# result page as Monday morning does, once not seen and once seen.
# The report holds Flutter's frame timings and the globe's own 16 second
# presentation probe. Leave the phone alone while it runs (about 40 s).
set -euo pipefail
cd "$(dirname "$0")/../../.."
id=${1:?Give a device or simulator id}
route=${2:?Give a route: idle, rows, drag, fly, duel, tabs, lists, win, draft or celebrate}
[[ $route =~ ^(idle|rows|drag|fly|duel|tabs|lists|win|draft|celebrate|moment)$ ]] || { echo "Unknown route $route" >&2; exit 2; }
out=${3:-.cache/screens}
mkdir -p "$out"
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
note=$(mktemp)
echo "$route" > "$note"
if xcrun simctl list devices | grep -q "$id"; then
  xcrun simctl terminate "$id" "$app" 2>/dev/null || true
  caches="$(xcrun simctl get_app_container "$id" "$app" data)/Library/Caches"
  rm -f "$caches/screens-$route.json"
  cp "$note" "$caches/screens-route.txt"
  xcrun simctl launch "$id" "$app" >/dev/null
  for _ in {1..60}; do [[ -f "$caches/screens-$route.json" ]] && break; sleep 1; done
  cp "$caches/screens-$route.json" "$out/"
else
  files=(--device "$id" --domain-type appDataContainer --domain-identifier "$app")
  xcrun devicectl device copy to "${files[@]}" --source "$note" \
    --destination Library/Caches/screens-route.txt --quiet
  xcrun devicectl device process launch --device "$id" --terminate-existing "$app" --quiet
  sleep 42
  xcrun devicectl device copy from "${files[@]}" \
    --source "Library/Caches/screens-$route.json" --destination "$out/screens-$route.json" --quiet
fi
rm -f "$note"
python3 - "$out/screens-$route.json" <<'PY'
import json, sys
report = json.load(open(sys.argv[1]))
flutter, globe = report["flutter"], report.get("globe") or {}
print(report["route"], "(scripted)")
for key in ("intervalMS", "buildMS", "rasterMS"):
    print(" Flutter", key, flutter[key])
totals = globe.get("totals", {})
for key in ("presentationIntervalMS", "drawIntervalMS", "gpuMS", "requestedHz", "presentFPS"):
    if key in totals:
        print(" Globe  ", key, totals[key])
PY
