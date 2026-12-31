#!/bin/bash
# Builds only the independent emulator playback client.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source labs/android/env.sh
src="$PWD/labs/android/audio"
tools="$ANDROID_HOME/build-tools/36.0.0"
platform="$ANDROID_HOME/platforms/android-36/android.jar"
out="$GLOBE_TOOLS/playback"
mkdir -p "$out"
build=$(mktemp -d "$out/build.XXXXXX")
"$JAVA_HOME/bin/javac" --release 11 -classpath "$platform" -d "$build" "$src/Playback.java"
"$tools/d8" --lib "$platform" --min-api 28 --output "$build" "$build"/dev/snowfall/playback/*.class
"$tools/aapt" package -M "$src/AndroidManifest.xml" -I "$platform" -F "$build/unsigned.apk"
cd "$build"
"$tools/aapt" add unsigned.apk classes.dex
"$tools/zipalign" -f -p 4 unsigned.apk aligned.apk
"$tools/apksigner" sign --ks "$HOME/.android/debug.keystore" --ks-key-alias androiddebugkey \
  --ks-pass pass:android --key-pass pass:android --out "$out/playback.apk" aligned.apk
"$tools/apksigner" verify "$out/playback.apk"
"$tools/aapt" dump permissions "$out/playback.apk"
