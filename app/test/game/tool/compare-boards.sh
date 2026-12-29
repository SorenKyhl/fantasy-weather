#!/bin/bash
# Builds the side by side images in docs/screens: the drawing, the real
# widgets as the test suite draws them at 390 x 844, and (when given) a
# screenshot of the running app. Needs ffmpeg. Run from anywhere.
#
#   compare-boards.sh UX_DIR [SCREENSHOTS_DIR]
#
# UX_DIR holds globe-bg/ and proposal/ (the exports of the Paper page "How a
# week works"). SCREENSHOTS_DIR holds 01-this-week-sunday.png,
# 07-city-mine.png, 11-my-cities.png and 20-league.png.
set -euo pipefail
cd "$(dirname "$0")/../../.."
ux=${1:?Give the folder with globe-bg and proposal}
shots=${2:-}
flutter=${FLUTTER:-$HOME/fvm/versions/3.50.4/bin/flutter}
mkdir -p .cache
work=$(mktemp -d "$PWD/.cache/boards.XXXXXX")
SCREENS_RENDER="$work" "$flutter" test test/game/shell_test.dart \
  --plain-name golden --reporter failures-only
pair() { # name drawing [screenshot]
  local inputs=(-i "$ux/$2" -i "$work/$1.png")
  local graph="[0]scale=780:1688[a];[1]scale=780:1688,pad=804:1688:24:0:black[b]"
  local stack="[a][b]"
  if [[ -n $shots && -f "$shots/$3" ]]; then
    inputs+=(-i "$shots/$3")
    # Another phone size: fit the height, keep the shape, centre on black.
    graph+=";[2]scale=-2:1688,pad=804:1688:24:0:black[c]"
    stack+="[c]"
    ffmpeg -v error -y "${inputs[@]}" -filter_complex "$graph;${stack}hstack=3" \
      -q:v 4 "docs/screens/$1.jpg"
  else
    ffmpeg -v error -y "${inputs[@]}" -filter_complex "$graph;${stack}hstack" \
      -q:v 4 "docs/screens/$1.jpg"
  fi
  echo "docs/screens/$1.jpg"
}
mkdir -p docs/screens
pair week globe-bg/G3b-full-rows.png 01-this-week-sunday.png
pair city proposal/X2-city.png 07-city-mine.png
pair cities globe-bg/G4-my-cities.png 11-my-cities.png
pair league globe-bg/G5-league.png 20-league.png
