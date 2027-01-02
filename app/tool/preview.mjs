// Local review of the actual iOS app. Only the named captures below and the
// static page are served. No directory listing, repository files or API proxy.
import {createServer} from 'node:http'
import {createReadStream, statSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {join, resolve} from 'node:path'
import {homedir} from 'node:os'

const captures = [
  ...['welcome.mp4', 'snow.png', 'rain.png', 'heat.png', 'cold.png'].map(file => 'globe/mood/' + file),
  ...['original', 'stare', 'flex', 'slump', 'reverse', 'mirror', 'shake', 'still']
    .map(file => 'globe/cues/rivalry/' + file + '.png'),
  ...['alone', 'impact', 'cap', 'finish'].map(file => 'globe/cues/title/title-' + file + '.png'),
  ...['prop-snowDump', 'prop-rainBurst', 'prop-heatShimmer', 'prop-coldSnap',
    'weather-snow', 'weather-rain', 'weather-heat', 'weather-cold',
    'stamp-start', 'stamp-hit', 'reduced', 'crown', 'meter', 'spin', 'city', 'snow', 'avatar', 'rain']
    .map(file => 'globe/cues/' + file + '.png'),
  ...['landing', 'duel'].flatMap(scene =>
    ['before', 'after'].map(version => 'cast/compositing/' + scene + '-' + version + '.png')),
  'cast/compositing/bar-opt-in.png', 'cast/compositing/bar-default.png',
  ...['reel.mp4', 'gauge-play.mp4', 'contact-sheet.png', 'poster.png', 'simulator.mp4']
    .map(file => 'cast/polish/' + file),
  'cast/mascot/reel/simulator.mp4', 'cast/mascot/checks/day.png', 'cast/turnaround/mascot.png',
  ...['wave', 'point', 'rain', 'snow', 'heat', 'cheer', 'gauge', 'wait', 'oops']
    .map(name => 'cast/mascot/' + name + '-pair.png'),
  ...['turntable', 'dance', 'shuffle'].map(name => 'cast/mascot/' + name + '.mp4'),
  'cast/gauges/proof.png', 'cast/avatars/proof.png', 'cast/city-objects/proof.png',
  'cast/city-objects/idles.mp4', 'cast/city-objects/idles.png',
  'cast/city-objects/cheyenne.mp4', 'cast/city-objects/cheyenne.png', 'cast/city-objects/western.png',
  ...Array.from({length: 18}, (_, i) =>
    'cast/city-objects/rows/' + String(i + 1).padStart(2, '0') + '.png'),
  ...['snowGauge', 'rainGauge', 'heatGauge', 'coldGauge', 'lightning'].flatMap(name => [
    'cast/turnaround/' + name + '.png',
    ...['pair.png', 'turntable.mp4', 'fill.mp4'].map(file => 'cast/' + name + '/' + file),
  ]),
  ...['bearAvatar', 'boltAvatar', 'cactusAvatar', 'dropAvatar', 'penguinAvatar', 'snowmanAvatar', 'sunAvatar', 'yetiAvatar'].flatMap(name => [
    'cast/turnaround/' + name + '.png',
    ...['pair.png', 'turntable.mp4', 'glimmer.mp4'].map(file => 'cast/' + name + '/' + file),
  ]),
  ...['CIBison', 'CIPig', 'CIPick'].map(name => 'cast/city-objects/simulator/' + name + '.png'),
  ...['A.mp4','B.mp4','gestures.mp4','B-friday-replay.jpg',
    'A-buffalo-cleveland.jpg','B-buffalo-cleveland.jpg','A-chicago-kansas-city.jpg',
    'B-chicago-kansas-city.jpg','buffalo-cleveland-labels.jpg','chicago-kansas-city-labels.jpg']
    .map(file => 'duel-study/segment/' + file),
  'globe/system/app-icon.jpg', 'globe/duel/final/arc.mp4',
  ...['buffalo-cleveland-mid-arc-night', 'chicago-sioux-falls-mid-arc-day',
    'honolulu-bangor-mid-arc-day', 'seattle-orlando-mid-arc-night']
    .map(file => 'globe/duel/final/' + file + '.jpg'),
  ...['B.mp4', 'B-rain-tilt-night.jpg', 'B-snow-tilt-day.jpg', 'B-lightning-tilt-night.jpg', 'B-rain-orbit-night.jpg']
    .map(file => 'globe/weather/final/' + file),
  ...['day','night','snow','temp','bangor','back'].map(view => `globe/home/${view}.jpg`),
  ...['orbit','gulf','snow','temp','home','la','la-back','game-home','game-bangor','game-back'].map(view => `globe/teams/${view}.jpg`),
  'globe/quality/camera.jpg', 'globe/lightning/panel.jpg', 'globe/lightning/footer.jpg',
  ...['sf','ny','orbit','day-bars','night-bars'].flatMap(view =>
    ['full','efficient'].map(quality => `globe/quality/${view}-${quality}.jpg`)),
  ...['sf','ny'].flatMap(place => ['6.35','30','100'].flatMap(zoom =>
    ['a','b'].map(side => `globe/sharpness/${place}-${zoom}-${side}.jpg`))),
  'study-home.jpg', 'study-orbit.jpg', 'study-skyline.jpg', 'study-weather.jpg',
  'iphone-motion-look-fair.svg', 'iphone-bars.svg', 'iphone-bars-sustained.svg', 'iphone-bars-full.svg',
  'iphone-bars-efficient.svg', 'iphone-motion-optical.svg', 'compare/contact-sheet.jpg',
  'efficient-control.jpg', 'quality-homeA.jpg', 'quality-homeB.jpg', 'quality-gulfA.jpg', 'quality-gulfB.jpg',
  'compare/01-blue-marble.jpg', 'compare/02-black-marble.jpg', 'compare/03-iss-night.jpg', 'compare/04-iss-clouds.jpg',
  'compare/05-iss-glint.jpg', 'compare/06-iss-twilight.jpg', 'compare/07-iss-limb.jpg', 'compare/08-epic.jpg',
  ...['close', 'dense', 'shelf', 'dawn', 'breaks', 'metro']
    .flatMap(id => ['a', 'b'].map(version => `globe/polish/structure/clouds-${id}-${version}.jpg`)),
  ...['sunset', 'sunset-ridge', 'twilight', 'twilight-fresh', 'twilight-orbit',
    'clouds-close', 'clouds-metro', 'clouds-shelf', 'clouds-gulf',
    'astc-islands', 'astc-relief', 'astc-world', 'astc-home', 'astc-rockies', 'astc-lights']
    .flatMap(id => ['a', 'b'].map(version => 'globe/polish/' + id + '-' + version + '.jpg')),
  ...['06-twilight', '07-clouds', '08-glint', '09-land', '10-atmosphere', '11-gulf']
    .flatMap(id => ['a', 'b'].map(version => 'look/' + id + '-' + version + '.jpg')),
  'bars.mp4', 'bars-controls.jpg', 'bars-orbit.jpg', 'bars-overview.jpg',
  'bars-skyline.jpg', 'bars-night.jpg', 'bars-night-orbit.jpg',
  'bars-snow.jpg', 'bars-season.jpg', 'bars-temperature.jpg',
  'motion.mp4', 'iphone-motion.svg',
  'globe.mp4', 'live-home.jpg', 'live-buffalo.jpg', 'live-focus.jpg',
  'live-zoom.jpg', 'live-observations.jpg', 'live-shadow.jpg', 'live-dusk.jpg',
  'live-clean.jpg', 'live-viewpoints.jpg', 'first-light.jpg', 'europe.jpg', 'last-light.jpg',
  'storm.jpg', 'pacific.jpg',
  'wind-a.jpg', 'wind-b.jpg', 'lightning-off.jpg', 'lightning.jpg',
  ...['01-surface', '02-lights', '03-atmosphere', '04-clouds', '05-overlays', '06-post', '07-city-bars']
    .flatMap(id => ['a', 'b'].map(version => 'layers/' + id + '-' + version + '.jpg')),
]
// A clone alone can show a compact review. Only an explicit list of media
// from the external archive is ever addressable, even on a trusted LAN.
const compact = [
  'zoom-sf.jpg', 'zoom-ny.jpg',
  'hero-live.jpg', 'bars-overview.jpg', 'bars-skyline.jpg', 'bars-night.jpg',
  'bars-orbit.jpg', 'city-selected.jpg', 'layers-earth.jpg', 'compare/contact-sheet.jpg',
  'look/06-twilight-b.jpg', 'iphone-bars-full.svg', 'iphone-bars-efficient.svg',
  'iphone-motion-optical.svg',
]
const archive = process.env.GLOBE_MEDIA || join(homedir(), 'orchestrate', 'fantasy-weather', 'media')
const bundled = fileURLToPath(new URL('../docs/captures/', import.meta.url))

function gallery(root) {
  const full = captures.every(name => statSync(join(root, name), {throwIfNoEntry: false})?.isFile())
  const files = new Map()
  for (const name of compact) files.set('/' + name, join(bundled, name))
  if (full) {
    for (const name of new Set([...captures, ...compact])) {
      const original = join(root, name)
      if (statSync(original, {throwIfNoEntry: false})?.isFile()) files.set('/' + name, original)
    }
  }
  files.set('/', new URL(full ? './preview.html' : './preview-compact.html', import.meta.url))
  return files
}

// Mobile Safari probes video range support before fetching playback chunks.
function rangeFor(header, length) {
  const result = /^bytes=(\d*)-(\d*)$/.exec(header)
  if (!result || (!result[1] && !result[2])) return null
  const start = result[1] ? Number(result[1]) : Math.max(0, length - Number(result[2]))
  const end = !result[1] || !result[2] ? length-1 : Math.min(length-1, Number(result[2]))
  if (start >= length || start > end) return null
  return {start, end}
}

export function viewer(root = archive) {
  const files = gallery(root)
  return createServer((req, res) => {
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('Referrer-Policy', 'no-referrer')
    res.setHeader('Cache-Control', 'no-cache')
    res.setHeader('Content-Security-Policy',
      "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'; media-src 'self'; frame-ancestors 'none'")
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      return res.writeHead(405, {Allow: 'GET, HEAD'}).end()
    }
    const name = req.url.split('?')[0]
    const file = files.get(name)
    const stat = file && statSync(file, {throwIfNoEntry: false})
    if (!stat?.isFile()) return res.writeHead(404).end()
    const type = name === '/' ? 'text/html; charset=utf-8'
      : name.endsWith('.mp4') ? 'video/mp4'
      : name.endsWith('.png') ? 'image/png'
      : name.endsWith('.svg') ? 'image/svg+xml' : 'image/jpeg'
    const size = stat.size
    const request = req.headers.range
    const range = request ? rangeFor(request, size) : {start: 0, end: size-1}
    if (!range) return res.writeHead(416, {'Content-Range': 'bytes */' + size}).end()
    res.setHeader('Content-Type', type)
    res.setHeader('Accept-Ranges', 'bytes')
    res.setHeader('Content-Length', range.end - range.start + 1)
    if (request) {
      res.statusCode = 206
      res.setHeader('Content-Range', 'bytes ' + range.start + '-' + range.end + '/' + size)
    }
    if (req.method === 'HEAD') return res.end()
    const stream = createReadStream(file, range)
    stream.on('error', () => res.destroy())
    res.on('close', () => stream.destroy())
    stream.pipe(res)
  })
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const port = Number(process.env.PORT || 4317)
  if (!Number.isInteger(port) || port < 1024 || port === 3000 || port > 65535) {
    throw new Error('Choose a free preview port other than 3000')
  }
  viewer().listen(port, process.env.HOST || '0.0.0.0', () => {
    console.log('Serving iOS captures on port', port, 'with PID', process.pid)
  })
}
