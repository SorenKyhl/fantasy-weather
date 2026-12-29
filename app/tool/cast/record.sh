#!/bin/bash
# Capture the actual simulator after startup. Only the child simctl IO
# recorder is signalled. This script never touches the phone.
set -euo pipefail
if [[ ! ${1:-} =~ ^[0-9A-Fa-f-]{36}$ || $# != 2 ]]; then
  echo "Usage: $0 SIMULATOR_ID NEW_DIRECTORY" >&2
  exit 2
fi
mkdir "$2"
out=$(cd "$2" && pwd)
cd "$(dirname "$0")/../.."
id=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
sim=$1
run=$(mktemp -d "$PWD/.cache/cast-film.XXXXXXXX")
export SIMCTL_CHILD_GLOBE_MODE=capture SIMCTL_CHILD_GLOBE_CAST_DEMO=on
export SIMCTL_CHILD_GLOBE_CAST_DELAY=3 SIMCTL_CHILD_GLOBE_UTC=2026-12-27T17:36:00Z
export SIMCTL_CHILD_GLOBE_ENABLE=cityBars SIMCTL_CHILD_GLOBE_DISABLE=rotation,network,cities
export SIMCTL_CHILD_GLOBE_POSE=29,-88,1 SIMCTL_CHILD_NSUnbufferedIO=YES
xcrun simctl launch --terminate-running-process --stdout="$run/out" --stderr="$run/err" "$sim" "$id"
for i in {1..220}; do
  if grep -q "Earth capture settled" "$run/out" 2>/dev/null; then break; fi
  sleep .1
done
grep -q "Earth capture settled" "$run/out" || { echo "Launch failed. See $run" >&2; exit 1; }
xcrun simctl io "$sim" recordVideo --codec=h264 "$run/route.mov" >"$run/video" 2>&1 &
pid=$!
echo "$pid" > "$run/recorder.pid"
stop_recording() {
  if [[ $(ps -p "$pid" -o ppid= | tr -d ' ') == "$$" ]]; then
    kill -INT "$pid"
    wait "$pid" || true
  fi
}
trap stop_recording EXIT
sleep 19.2
stop_recording
trap - EXIT
ffmpeg -v error -nostdin -i "$run/route.mov" -vf 'scale=804:1748:flags=lanczos' \
  -c:v libx264 -crf 16 -pix_fmt yuv420p -movflags +faststart -an "$out/simulator.mp4"
ffprobe -v error -show_entries stream=duration,width,height,nb_frames "$out/simulator.mp4"
