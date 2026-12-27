#!/bin/sh
# Xcode inherits a minimal PATH. Keep this lookup local to the build process.
set -eu
cd "$(dirname "$0")/.."
unset REPLAY_WEEK
if test -f ../public/scoring/replay.js && test -f ../public/data/weather-weekly.json &&
   PATH="$PATH:/opt/homebrew/bin:/usr/local/bin" command -v node >/dev/null; then
  PATH="$PATH:/opt/homebrew/bin:/usr/local/bin" node tool/build-city-bars.mjs
elif test -s assets/draft/city-bars.json; then
  echo "Using the bundled City bars sample. Regeneration uses Node and the repository weather data."
else
  echo "error: Missing the City bars sample and its local sources."
  exit 1
fi
