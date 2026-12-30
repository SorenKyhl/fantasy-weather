#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .cache/cast
xcrun swiftc -O tool/cast/Contacts.swift \
  ios/Runner/{GlobeMath,CastAnimation,CastMotion,CastGrip,CastInteraction,CastChoreography,CastPose,CastMesh,CastAsset}.swift \
  -o .cache/cast/contacts
.cache/cast/contacts
