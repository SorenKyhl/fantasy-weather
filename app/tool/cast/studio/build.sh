#!/bin/bash
# Recreate the shipping motion catalog, test the packed assets and film them.
set -euo pipefail
cd "$(dirname "$0")/../../.."
export PYTHONDONTWRITEBYTECODE=1
dir=.cache/cast/studio-tools
out=${CAST_OUTPUT:-assets/cast}
python=${CAST_PYTHON:-python3}
mkdir -p "$out"
tool/cast/studio/compile.sh
"$dir/bake" "$out"
"$python" tool/cast/studio/catalogue.py
if [[ "$out" == assets/cast || -n "${CAST_INPUT:-}" ]]; then "$dir/audit" "$out"; fi
if [[ ${CAST_REVIEW:-1} == 1 ]]; then "$python" tool/cast/studio/review.py "$@"; fi
