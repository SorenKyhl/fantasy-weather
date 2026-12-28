#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./tool/fetch-sources.sh
mkdir -p assets/tiles assets/earth
xcrun swiftc -O tool/pack-textures.swift -o .cache/pack-textures
.cache/pack-textures
xcrun swiftc -O tool/cloud-relief.swift -o .cache/cloud-relief
.cache/cloud-relief
du -sh assets/earth assets/tiles
