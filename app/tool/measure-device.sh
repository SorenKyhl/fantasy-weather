#!/bin/bash
# Measure an already installed development build on one named device. This
# script never builds, installs, signs, registers or sends results elsewhere.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${2:-benchmark}
if [[ -z ${1:-} || ! $mode =~ ^(benchmark|liveRoute|motion|metro|replay|bars|sustained|costs|weather|weatherCost|weatherViews|gestures|cast|read)$ ]]; then
  echo "Usage: $0 DEVICE_ID [benchmark|liveRoute|motion|metro|replay|bars|sustained|costs|weather|weatherCost|weatherViews|gestures|cast|read]" >&2
  exit 2
fi
device=$1
if [[ ${GLOBE_WARM_CHECK:-} == 1 && ( $mode != sustained || ${GLOBE_COOL_START:-} == 1 ) ]]; then
  echo "Use GLOBE_WARM_CHECK=1 with sustained and leave GLOBE_COOL_START off." >&2
  exit 2
fi
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
mkdir -p .cache
run=$(mktemp -d "$PWD/.cache/phone.XXXXXXXX")

# Compare two phone-side times. The phone and the host had a 53-second
# clock difference in testing, longer than an entire measurement window.
report_time() {
  xcrun devicectl device info files --device "$device" --domain-type appDataContainer \
    --domain-identifier "$app" --subdirectory Library/Caches --no-recurse \
    --search globe-benchmark.json --timeout 20 --quiet --json-output - |
    python3 -c '
import json, sys
files = json.load(sys.stdin)["result"]["files"]
print(next((f["metadata"]["lastModDate"] for f in files
            if f["name"].endswith("globe-benchmark.json")), ""))
'
}

previous=$(report_time)
if [[ $mode != read ]]; then
  options=$(python3 - "$mode" <<'PY'
import json, os, sys
mode = sys.argv[1]
env = {"GLOBE_MODE": mode}
if mode == "sustained" and os.getenv("GLOBE_WARM_CHECK") == "1":
    env["GLOBE_WARM_CHECK"] = "1"
if mode == "metro":
    env["GLOBE_UTC"] = os.getenv("GLOBE_UTC","2026-06-21T17:00:00Z")
    env["GLOBE_POSE"] = os.getenv("GLOBE_POSE","37.77,-122.42,100")
if mode in ("weather", "weatherCost", "weatherViews"):
    env["GLOBE_UTC"] = "2026-05-24T00:46:00Z"
if mode == "cast":
    env.update(GLOBE_UTC="2026-12-27T17:36:00Z", GLOBE_POSE="29,-88,1",
               GLOBE_ENABLE="cityBars", GLOBE_DISABLE="rotation,network,cities",
               GLOBE_CAST_DEMO=os.getenv("GLOBE_CAST_DEMO","on"))
    for key in ("GLOBE_CAST_MODEL","GLOBE_CAST_CLIP","GLOBE_CAST_AT","GLOBE_CAST_PLANE",
                "GLOBE_CAST_ACTION","GLOBE_CAST_FILL"):
        if os.getenv(key):
            env[key] = os.environ[key]
if mode == "benchmark":
    env["GLOBE_UTC"] = "2026-12-27T22:36:00Z"
for key in ["GLOBE_ENABLE", "GLOBE_DISABLE", "GLOBE_CLOCK", "GLOBE_QUALITY", "GLOBE_COOL_START", "GLOBE_LOCAL_VARIANT"]:
    if os.getenv(key):
        env[key] = os.environ[key]
print(json.dumps(env))
PY
)
  xcrun devicectl device process launch --device "$device" --terminate-existing \
    --environment-variables "$options" "$app"
  if [[ $mode == gestures ]]; then
    echo "Move the globe once it appears. The sample lasts 16 seconds after warm-up."
  fi
  # Leave the phone alone during the test and its warm-up.
  # The JSON is published last, after the presentation callbacks and CSV.
  if [[ $mode == sustained && ${GLOBE_WARM_CHECK:-} == 1 ]]; then
    echo "Looping the City bars route for one warm minute. Keep the app in front and untouched."
    sleep 63
  elif [[ $mode == sustained ]]; then
    echo "Looping the City bars route for 5 minutes. Keep the app in front and untouched."
    sleep 303
  elif [[ $mode == metro || $mode == replay || $mode == weatherCost || $mode == weatherViews ]]; then
    sleep 25
  else
    sleep 19
  fi
  checks=12
  delay=1
  if [[ $mode == sustained && ${GLOBE_COOL_START:-} == 1 ]]; then
    checks=76
    delay=5
  fi
  for ((attempt=0; attempt<checks; attempt++)); do
    current=$(report_time)
    if [[ -n $current && $current != "$previous" ]]; then break; fi
    sleep "$delay"
  done
  if [[ -z $current || $current == "$previous" ]]; then
    echo "No new measurement. Keep the app visible and leave the automatic route untouched." >&2
    exit 1
  fi
elif [[ -z $previous ]]; then
  echo "No completed frame test on this device. Use Layers → Camera to record one." >&2
  exit 1
fi

copy_result() {
  xcrun devicectl device copy from --device "$device" --domain-type appDataContainer \
    --domain-identifier "$app" --source "Library/Caches/$1" --destination "$run/$2"
}
copy_result globe-benchmark.json metrics.json
copy_result globe-frames.csv frames.csv
for stage in before after ground-before ground-after; do
  if python3 -c 'import json,sys; sys.exit(sys.argv[2] not in json.load(open(sys.argv[1])).get("skyCaptures", []))' \
      "$run/metrics.json" "globe-sky-$stage.jpg"; then
    copy_result "globe-sky-$stage.jpg" "sky-$stage.jpg"
  fi
done

python3 - "$run/metrics.json" "$mode" <<'PY'
import csv
import json
import os
from pathlib import Path
import sys

path, mode = sys.argv[1:]
with open(path, encoding="utf-8") as report:
    data = json.load(report)
if data["environment"] != "iOS device":
    raise SystemExit("Device measurement expected")
if mode == "sustained" and data["durationSeconds"] != (60 if os.getenv("GLOBE_WARM_CHECK") == "1" else 300):
    raise SystemExit("Unexpected sustained duration. Check the installed build and run settings.")
with Path(path).with_name("frames.csv").open(encoding="utf-8") as raw:
    rows = list(csv.DictReader(raw))
if (len(rows) != data["totals"]["drawCallbacks"]
        or sum(bool(r["submitted_us"]) for r in rows) != data["totals"]["submitted"]
        or sum(bool(r["presented_us"]) for r in rows) != data["totals"].get("presented", len(rows))):
    raise SystemExit("Incomplete trace. Copy both files again with read.")
if mode == "replay" and not data.get("comparisonFrames"):
    raise SystemExit("No saved camera. Run tool/compare-shell.sh with a scripted game route first.")
if mode != "read":
    if (data.get("launchMode", mode) != mode
            or (data["route"] == "touch") != (mode == "gestures")):
        raise SystemExit("Stale or unexpected run. Let the test finish, then use read.")
print(path)
print(json.dumps(data["totals"], indent=2))
PY
