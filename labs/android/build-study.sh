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
    rsync -a --exclude=local.properties --exclude=ephemeral --exclude=.cxx --exclude=.gradle \
      --exclude=Generated.xcconfig --exclude=flutter_export_environment.sh "app/$dir/" "$copy/$dir/"
done
cp app/pubspec.yaml app/pubspec.lock app/.metadata "$copy/"
cp app/tool/prepare-bars.sh "$copy/tool/"
cp labs/android/drive.dart "$copy/tool/android_evidence.dart"
cd "$copy"
flutter pub get --offline
if [[ "$platform" == ios ]]; then
    flutter build ios --debug --simulator --no-pub --target=tool/android_evidence.dart
else
    flutter build apk --debug --target-platform=android-arm64 --no-pub --target=tool/android_evidence.dart
fi
