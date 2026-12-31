#!/bin/bash
# Real NDK ABI, no JNI mocks and no device implicitly selected.
set -euo pipefail
cd "$(dirname "$0")/../.."
source labs/android/env.sh
serial=${1:?Usage: tests.sh emulator-N | host | sanitize}
out="$GLOBE_TOOLS/test-$serial"
if [[ "$serial" == sanitize ]]; then
    out="$GLOBE_TOOLS/sanitize"
    export UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=1
fi
mkdir -p "$out" "$GLOBE_MEDIA/logs"
python3 - "$out/test-data.json" <<'PY'
import json
import sys
from pathlib import Path
sys.path.insert(0,"labs/android")
from parity import catalog
cities=catalog()
sample=json.loads(Path("app/assets/draft/city-bars.json").read_text())["cities"]
tiles=[Path(f"app/assets/tiles/{i}.jpg").is_file() for i in range(72)]
assert tiles == [Path(f"app/assets/tiles/n{i}.jpg").is_file() for i in range(72)]
coverage=Path('app/assets/tiles/coverage.json').read_text()
pieces=json.loads(Path('app/assets/cast/motion-catalog.json').read_text())['pieces']
Path(sys.argv[1]).write_text(json.dumps(dict(cities=cities,sample=sample,tiles=tiles,coverage=coverage,
                                            pieces=pieces)))
PY
args=(-G Ninja -S app/android/app/src/main/cpp -B "$out" -DGLOBE_TESTS=ON -Wno-dev)
if [[ "$serial" == sanitize ]]; then
    args+=(-DCMAKE_BUILD_TYPE=Debug "-DCMAKE_CXX_FLAGS=-fsanitize=address,undefined -fno-omit-frame-pointer -O1"
           -DCMAKE_EXE_LINKER_FLAGS=-fsanitize=address,undefined)
else
    args+=(-DCMAKE_BUILD_TYPE=Release)
fi
if [[ "$serial" == host || "$serial" == sanitize ]]; then
    export PATH="$GLOBE_TOOLS/venv/bin:$PATH"
    args+=(-DCMAKE_PREFIX_PATH=/opt/homebrew)
else
    [[ "$serial" =~ ^emulator-[0-9]+$ ]] && [[ "$(adb -s "$serial" shell getprop ro.kernel.qemu)" == 1 ]] || {
        echo "Choose the dedicated emulator" >&2
        exit 2
    }
    ndk="$ANDROID_HOME/ndk/28.2.13676358"
    args+=(-DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 -DANDROID_STL=c++_static
           -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake")
fi
cmake "${args[@]}"
cmake --build "$out" --target earth-tests rig-trace --parallel 8
if [[ "$serial" == host || "$serial" == sanitize ]]; then
    export VK_DRIVER_FILES="${VK_DRIVER_FILES:-$GLOBE_TOOLS/deps/MoltenVK/MoltenVK/dynamic/dylib/macOS/MoltenVK_icd.json}"
    export MVK_CONFIG_LOG_LEVEL=${MVK_CONFIG_LOG_LEVEL:-1}
    "$out/earth-tests" "$out/test-data.json" app/assets/weather
else
    target=/data/local/tmp/snowfall-tests
    adb -s "$serial" shell mkdir -p "$target"
    adb -s "$serial" push "$out/earth-tests" "$out/test-data.json" app/assets/weather/{infrared,goes}.jpg "$target/"
    adb -s "$serial" shell chmod 700 "$target/earth-tests"
    adb -s "$serial" shell "$target/earth-tests" "$target/test-data.json" "$target" | tee "$GLOBE_MEDIA/logs/$serial-native.txt"
fi
