#!/bin/bash
# A headless Vulkan smoke test. This is never evidence of an Android run.
set -eu
cd "$(dirname "$0")/../.."
source labs/android/env.sh
out="$GLOBE_TOOLS/host"
export PATH="$GLOBE_TOOLS/venv/bin:$PATH"
export VK_DRIVER_FILES="${VK_DRIVER_FILES:-$GLOBE_TOOLS/deps/MoltenVK/MoltenVK/dynamic/dylib/macOS/MoltenVK_icd.json}"
export MVK_CONFIG_LOG_LEVEL=${MVK_CONFIG_LOG_LEVEL:-1}
options=()
for item in LZFSE:lzfse-lzfse-1.0 JSON:json-3.12.0 STB:stb-013ac3beddff3dbffafd5177e7972067cd2b5083 ASTC:astc-encoder-5.3.0; do
    dir="$GLOBE_TOOLS/deps/${item#*:}"
    if [[ -d "$dir" ]]; then options+=("-DFETCHCONTENT_SOURCE_DIR_${item%:*}=$dir"); fi
done
cmake -G Ninja -S app/android/app/src/main/cpp -B "$out" -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_PREFIX_PATH=/opt/homebrew "${options[@]}" -Wno-dev
cmake --build "$out" --parallel 8
if [[ $# -gt 0 ]]; then "$out/plates" "$@"; fi
