#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source labs/android/env.sh
serial=${1:?Pass the dedicated emulator serial}
[[ "$serial" =~ ^emulator-[0-9]+$ && "$(adb -s "$serial" shell getprop ro.kernel.qemu)" == 1 ]]
out="$GLOBE_TOOLS/gesture"
mkdir -p "$out"
sdk="$ANDROID_HOME/platforms/android-36/android.jar"
javac --release 17 -cp "$sdk" -d "$out" labs/android/Pinch.java
"$ANDROID_HOME/build-tools/36.0.0/d8" --min-api 28 --lib "$sdk" --output "$out/gesture.jar" "$out/Pinch.class"
adb -s "$serial" push "$out/gesture.jar" /data/local/tmp/snowfall-tests/gesture.jar
