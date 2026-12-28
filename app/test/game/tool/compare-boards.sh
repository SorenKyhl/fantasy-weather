#!/bin/bash
# Builds the side by side images in docs/screens: the Paper export, the real
# widgets over the same globe capture the board uses, and (when given) a
# screenshot of the running app. Needs ffmpeg. Run from anywhere.
#
#   compare-boards.sh PAPER_EXPORTS_DIR [HOME_SCREENSHOT CITY_SCREENSHOT]
set -euo pipefail
cd "$(dirname "$0")/../../.."
paper=${1:?Give the folder with H1.png and H3.png}
flutter=${FLUTTER:-$HOME/fvm/versions/3.50.4/bin/flutter}
work=$(mktemp -d "$PWD/.cache/boards.XXXXXX")
SCREENS_RENDER="$work" "$flutter" test test/game/shell_test.dart \
  --plain-name golden --reporter failures-only
pair() { # name board [screenshot]
  local inputs=(-i "$paper/$2.png" -i "$work/$1.png")
  local graph="[0]scale=780:1688[a];[1]scale=780:1688,pad=804:1688:24:0:black[b]"
  local stack="[a][b]"
  if [[ -n ${3:-} ]]; then
    inputs+=(-i "$3")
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
pair home H1 "${2:-}"
pair city H3 "${3:-}"
