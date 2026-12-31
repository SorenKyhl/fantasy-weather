#!/bin/bash
# Build one route in a separate, local release app. No signed-in game, test
# instrumentation, Firebase options or debug displays travel with the route.
set -euo pipefail
cd "$(dirname "$0")/../.."
source labs/android/env.sh
route=${1:?Usage: build-phone.sh drag|fly|duel|rows|tabs|lists|idle|win|moment|celebrate}
case "$route" in
    drag|fly|duel|rows|tabs|lists|idle|win|moment|celebrate) ;;
    *) echo "Unknown game route" >&2; exit 2 ;;
esac
copy="$GLOBE_TOOLS/phone-project"
mkdir -p "$copy/tool" "$GLOBE_TOOLS/routes"
for dir in lib assets android; do
    mkdir -p "$copy/$dir"
    rsync -a --exclude=local.properties --exclude=google-services.json --exclude=ephemeral \
      --exclude=.cxx --exclude=.gradle --exclude=.kotlin --exclude=key.properties \
      --exclude='*.jks' --exclude='*.keystore' "app/$dir/" "$copy/$dir/"
done
cp app/pubspec.yaml app/pubspec.lock app/.metadata "$copy/"
cp app/tool/prepare-bars.sh "$copy/tool/"
cp labs/android/phone.dart "$copy/tool/phone.dart"
source_id=$(PYTHONPATH=labs/android python3 - "$copy" <<'PY'
from pathlib import Path
import sys
from proof import check_copy, phone_source
root = Path(sys.argv[1])
check_copy(root,'android',phone=True)
gradle = root/'android/app/build.gradle.kts'
text = gradle.read_text()
needle = 'applicationId = "com.mcmackmedia.fantasysnowfall"'
if text.count(needle) != 1:
    raise SystemExit('Unexpected application ID, cannot isolate the route')
gradle.write_text(text.replace(needle, needle+'\n        applicationIdSuffix = ".measurement"'))
if (root/'android/app/google-services.json').exists():
    raise SystemExit('Use an unconfigured measurement project')
print(phone_source())
PY
)
cd "$copy"
flutter pub get --offline --enforce-lockfile
flutter build apk --no-pub --release --target-platform=android-arm64 \
  --target=tool/phone.dart "--dart-define=SNOW_ROUTE=$route"
apk=build/app/outputs/flutter-apk/app-release.apk
"$ANDROID_HOME/build-tools/36.0.0/aapt" dump badging "$apk" > "$GLOBE_TOOLS/routes/$route.badging"
grep -q "^package: name='com.mcmackmedia.fantasysnowfall.measurement'" "$GLOBE_TOOLS/routes/$route.badging"
cp "$apk" "$GLOBE_TOOLS/routes/$route.apk"
printf '%s %s\n' "$source_id" "$(shasum -a 256 "$apk" | cut -d' ' -f1)" > "$GLOBE_TOOLS/routes/$route.source"
