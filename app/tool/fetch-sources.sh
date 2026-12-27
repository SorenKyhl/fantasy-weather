#!/bin/sh
# Original rasters never enter the Flutter bundle or git. Re-run from any directory.
set -eu
cd "$(dirname "$0")/.."
mkdir -p .cache/sources
base=https://assets.science.nasa.gov/content/dam/science/esd/eo/images
fetch() {
  target=.cache/sources/$1
  if [ ! -s "$target" ]; then
    curl --fail --silent --show-error --location --proto '=https' \
      --retry 1 --retry-delay 65 --user-agent ImageClient/1.0 "$2" -o "$target.part"
    mv "$target.part" "$target"
  fi
}
fetch day.jpg "$base/bmng/bmng-base/august/world.200408.3x21600x10800.jpg"
fetch elevation.jpg "$base/bmng/topography/gebco_08_rev_elev_21600x10800.jpg"
fetch night.jpg "$base/imagerecords/144000/144897/BlackMarble_2016_3km_gray.jpg"
fetch depth.jpg "$base/bmng/bathymetry/gebco_08_rev_bath_5400x2700.jpg"
