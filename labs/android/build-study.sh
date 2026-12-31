#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source labs/android/env.sh
case "${1:-}" in
    ios|android) platform=$1 ;;
    *) echo "Usage: $0 ios|android" >&2; exit 2 ;;
esac
copy="$GLOBE_TOOLS/study-$platform"
mkdir -p "$copy/tool"
# Never write fixtures or generated Xcode build settings into the iOS checkout.
for dir in lib assets "$platform"; do
    mkdir -p "$copy/$dir"
    rsync -a --exclude=local.properties --exclude=google-services.json --exclude=ephemeral --exclude=.cxx --exclude=.gradle \
      --exclude=key.properties --exclude='*.jks' --exclude='*.keystore' --exclude='*.mobileprovision' \
      --exclude=GoogleService-Info.plist --exclude=xcuserdata --exclude=.kotlin \
      --exclude=Generated.xcconfig --exclude=flutter_export_environment.sh "app/$dir/" "$copy/$dir/"
done
cp app/pubspec.yaml app/pubspec.lock app/.metadata "$copy/"
cp app/tool/prepare-bars.sh "$copy/tool/"
cp labs/android/drive.dart "$copy/tool/android_evidence.dart"
cp labs/android/matched_layout.dart "$copy/tool/"
if [[ "$platform" == android ]]; then
    # Test-only instrumentation for two-pointer gestures. It cannot ship
    # in the Android target, even in a regular debug build.
    target="$copy/android/app/src/debug"
    mkdir -p "$target/java/com/mcmackmedia/fantasysnowfall"
    cp labs/android/Pinch.java "$target/java/com/mcmackmedia/fantasysnowfall/"
    cp labs/android/study-manifest.xml "$target/AndroidManifest.xml"
fi
proof=$(python3 labs/android/proof.py --copy "$copy" --platform "$platform")
read -r renderer game <<< "$proof"
defines=("--dart-define=PROOF_RENDERER=$renderer" "--dart-define=PROOF_GAME=$game")
cd "$copy"
flutter pub get --offline --enforce-lockfile
if [[ "$platform" == ios ]]; then
    flutter build ios --debug --simulator --no-pub --target=tool/android_evidence.dart "${defines[@]}"
else
    flutter build apk --debug --target-platform=android-arm64 --no-pub --target=tool/android_evidence.dart "${defines[@]}"
fi
