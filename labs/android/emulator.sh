#!/bin/bash
# Use only our dedicated AVD. Do not replace any running emulator.
set -eu
cd "$(dirname "$0")/../.."
source labs/android/env.sh
port="${GLOBE_EMULATOR_PORT:-5562}"
export ANDROID_SERIAL="emulator-$port"
if [[ ! -f "$ANDROID_AVD_HOME/Snowfall.ini" ]]; then
    echo "Create the Snowfall AVD first (see tools.md)." >&2
    exit 1
fi
if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null; then
    echo "Port $port already in use." >&2
    exit 1
fi
adb start-server
python3 - "$port" "${1:-host}" <<'PY'
import os,sys,subprocess as sp
from pathlib import Path
root = Path(os.environ['GLOBE_TOOLS'])
with (root/'emulator.log').open('wb') as log:
    emulator = sp.Popen(['emulator','@Snowfall','-no-window','-no-metrics','-no-audio',
        '-no-boot-anim','-no-snapshot','-feature','Vulkan','-gpu',sys.argv[2],
        '-port',sys.argv[1]],stdin=sp.DEVNULL,stdout=log,stderr=sp.STDOUT,start_new_session=True)
    (root/'emulator.pid').write_text(str(emulator.pid))
    print('Started',emulator.pid)
PY
for i in {1..150}; do
    if ! kill -0 "$(cat "$GLOBE_TOOLS/emulator.pid")"; then tail "$GLOBE_TOOLS/emulator.log"; exit 1; fi
    if [[ $(adb -s "$ANDROID_SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r') == 1 ]]; then
        adb -s "$ANDROID_SERIAL" shell wm size
        adb -s "$ANDROID_SERIAL" shell wm density
        adb -s "$ANDROID_SERIAL" shell pm list features | grep vulkan
        exit 0
    fi
    sleep 1
done
exit 1
