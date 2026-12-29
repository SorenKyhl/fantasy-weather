#!/bin/sh
# Regenerate the iPhone and iPad slots from the checked-in marketing icon.
set -eu
cd "$(dirname "$0")/.."
# Read the target size from the slot, so a missing or wrong-sized file
# can be repaired. Several iPhone and iPad slots share a filename.
exec node --input-type=module <<'JS'
import {readFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
const catalog = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/'
const {images} = JSON.parse(readFileSync(catalog + 'Contents.json', 'utf8'))
const master = catalog + images.find(i => i.idiom === 'ios-marketing').filename
const format = execFileSync('ffprobe', ['-v', 'error', '-select_streams', 'v:0',
  '-show_entries', 'stream=width,height,pix_fmt', '-of', 'csv=p=0', master])
if (format.toString().trim() !== '1024,1024,rgb24') {
  throw Error('The master must be an opaque 1024 × 1024 RGB image.')
}
const slots = new Map(images.map(i => [i.filename, parseFloat(i.size) * parseInt(i.scale, 10)]))
for (const [filename, size] of slots) {
  if (catalog + filename === master) continue
  execFileSync('ffmpeg', ['-v', 'error', '-nostdin', '-y', '-i', master,
    '-vf', `scale=${size}:${size}:flags=lanczos,format=rgb24`,
    '-frames:v', '1', '-update', '1', catalog + filename])
}
JS
