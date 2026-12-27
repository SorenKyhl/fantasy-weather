#!/bin/bash
# Measure an already installed development build on one named device. This
# script never builds, installs, signs, registers or sends results elsewhere.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${2:-benchmark}
if [[ -z ${1:-} || ! $mode =~ ^(benchmark|gestures|read)$ ]]; then
  echo "Usage: $0 DEVICE_ID [benchmark|gestures|read]" >&2
  exit 2
fi
device=$1
app=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
mkdir -p .cache
run=$(mktemp -d "$PWD/.cache/phone.XXXXXXXX")
start=$(date -u +%s)

if [[ $mode != read ]]; then
  export DEVICECTL_CHILD_GLOBE_MODE="$mode"
  if [[ $mode == benchmark ]]; then
    export DEVICECTL_CHILD_GLOBE_UTC=2026-12-27T22:36:00Z
  fi
  xcrun devicectl device process launch --device "$device" --terminate-existing "$app"
  if [[ $mode == gestures ]]; then
    echo "Move the globe once it appears. The sample lasts 16 seconds after warm-up."
  fi
  # Leave the device alone during the entire sample and callback drain.
  sleep 24
fi

copy_result() {
  xcrun devicectl device copy from --device "$device" --domain-type appDataContainer \
    --domain-identifier "$app" --source "Library/Caches/$1" --destination "$run/$2"
}
copy_result globe-benchmark.json metrics.json
copy_result globe-frames.csv frames.csv

python3 - "$run/metrics.json" "$mode" "$start" <<'PY'
import datetime
import json
import sys

path, mode, start = sys.argv[1:]
with open(path, encoding="utf-8") as report:
    data = json.load(report)
if data["environment"] != "iOS device":
    raise SystemExit("Device measurement expected")
if mode != "read":
    stamp = datetime.datetime.fromisoformat(data["dateUTC"].replace("Z", "+00:00"))
    if stamp.timestamp() < int(start) or (data["route"] == "touch") != (mode == "gestures"):
        raise SystemExit("Stale or unexpected run. Let the test finish, then use read.")
print(path)
print(json.dumps(data["totals"], indent=2))
PY
