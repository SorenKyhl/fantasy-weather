#!/bin/bash
# Optional Mac storage study after the studio build. Never stage a package.
set -euo pipefail
cd "$(dirname "$0")/../../.."
unset CAST_INPUT CAST_OUTPUT
export PYTHONDONTWRITEBYTECODE=1
studio=tool/cast/studio
dir=.cache/cast/studio-tools
work=$dir/packing
python_bin="${CAST_PYTHON:-python3}"
if [[ ! -s $dir/takes.json ]]; then
  echo "Missing the local studio bake report. See tool/cast/studio/README.md." >&2
  exit 1
fi
"$studio/compile.sh" studio
"$studio/compile.sh" audit
xcrun swiftc -O -parse-as-library "$studio/PackingTrial.swift" -o "$dir/packing-test"
"$dir/packing-test"
"$python_bin" "$studio/packing_clips.py"
"$python_bin" "$studio/packing_stills.py"
"$dir/audit" "$work" > "$work/restored.log"
"$dir/audit" "$work/compatible" > "$work/compatible.log"
for log in restored compatible; do
  grep -E '^Handshake|^PASS' "$work/$log.log"
done
diff <(grep '^Handshake' "$work/restored.log") <(grep '^Handshake' "$work/compatible.log")
CAST_REVIEW=0 CAST_OUTPUT="$PWD/$work/compatible" CAST_MEDIA="$PWD/$work/placement" \
  "$studio/placement.sh" > "$work/cameras.log"
grep '^PASS' "$work/cameras.log"
"$python_bin" "$studio/packing_reel.py"
"$python_bin" "$studio/packing_notes.py"
