#!/bin/bash
# Local A/B for a signed development build. Run on one test device, with the
# app foreground and untouched. Only the scripted camera is recorded.
set -euo pipefail
cd "$(dirname "$0")/.."
device=${1:?Provide a device id}
route=${2:?Choose idle, drag, fly or tabs}
[[ $route =~ ^(idle|drag|fly|tabs)$ ]] || exit 2
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
mkdir -p .cache
out=$(mktemp -d "$PWD/.cache/pair.XXXXXXXX")
echo "$out"
echo "$route" > "$out/route.txt"
files=(--device "$device" --domain-type appDataContainer --domain-identifier "$app")
xcrun devicectl device copy to "${files[@]}" --source "$out/route.txt" \
  --destination Library/Caches/screens-route.txt --quiet
options=$(python3 - <<'PY'
import os, json
print(json.dumps({"GLOBE_RECORD_ROUTE":"1", "GLOBE_QUALITY":os.getenv("GLOBE_QUALITY","automatic")}))
PY
)
xcrun devicectl device process launch --device "$device" --terminate-existing \
  --environment-variables "$options" "$app" --quiet
# Same game route as test/game/tool/measure-screens.sh. The independent
# device script remains the authority for final timings in normal launches.
sleep 28
xcrun devicectl device copy from "${files[@]}" --source "Library/Caches/screens-$route.json" \
  --destination "$out/screens-$route.json" --quiet
for part in shell bare; do
    mode=read
    if [[ "$part" == bare ]]; then mode=replay; fi
    bash tool/measure-device.sh "$device" "$mode" > "$out/$part.log"
    report=$(grep -E '^.+/\.cache/phone\.[[:alnum:]]+/metrics.json$' "$out/$part.log" | tail -1)
    cp "$report" "$out/$part.json"
    cp "$(dirname "$report")/frames.csv" "$out/$part.csv"
    python3 - "$out" "$route" "$part" <<'PY'
import json, sys
from pathlib import Path
folder, route, part = sys.argv[1:]
def read(name):
    return json.loads((Path(folder)/(name+".json")).read_text())
report = read(part)
game = read("screens-"+route)
if game["route"] != route or not game.get("globe") or not game["globe"].get("comparisonFrames"):
    raise SystemExit("No valid scripted route. Check the app stayed in front.")
if report["comparisonFrames"] != game["globe"]["comparisonFrames"] or (part == "shell" and report["dateUTC"] != game["globe"]["dateUTC"]):
    raise SystemExit("Mismatched reports. Repeat the pair.")
t = report["totals"]
print(part, route, report["thermal"], t["requestedHz"], t["presentFPS"], t["gpuMS"], flush=True)
PY
done
