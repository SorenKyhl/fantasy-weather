import test from 'node:test'
import assert from 'node:assert/strict'
import {once} from 'node:events'
import {viewer} from './preview.mjs'
import {mkdir, mkdtemp, readFile, rm, writeFile} from 'node:fs/promises'
import {dirname, join} from 'node:path'
import {tmpdir} from 'node:os'

async function mediaFixture(t) {
  // Exercise a separately located archive without distributing the recordings.
  const dir = await mkdtemp(join(tmpdir(), 'globe-review-'))
  t.after(() => rm(dir, {recursive:true, force:true}))
  const html = await readFile(new URL('./preview.html', import.meta.url), 'utf8')
  const files = new Set([...html.matchAll(/(?:src|href|poster)="(\/[^"]+)"/g)].map(x => x[1]))
  for (const name of files) {
    const file = join(dir, name)
    await mkdir(dirname(file), {recursive:true})
    await writeFile(file, Buffer.alloc(1234))
  }
  await writeFile(join(dir, 'private.jpg'), 'never served')
  return dir
}

test('an absent media folder offers only the bundled previews', async t => {
  const server = viewer(join(tmpdir(), 'missing-globe-review')).listen(0, '127.0.0.1')
  t.after(() => server.close())
  await once(server, 'listening')
  const get = path => fetch('http://127.0.0.1:' + server.address().port + path)
  const html = await (await get('/')).text()
  assert.ok(html.includes('~/orchestrate/fantasy-weather/media/'))
  const pictures = new Set([...html.matchAll(/src="(\/[^"]+)"/g)].map(x => x[1]))
  assert.equal(pictures.size, 14)
  assert.ok(pictures.has('/zoom-sf.jpg') && pictures.has('/zoom-ny.jpg'))
  for (const url of pictures) {
    const response = await get(url)
    assert.equal(response.status, 200, url)
    assert.ok((await response.arrayBuffer()).byteLength > 1000)
  }
  assert.equal((await get('/bars.mp4')).status, 404)
})

test('only the review, stills and seekable video are available', async t => {
  const server = viewer(await mediaFixture(t)).listen(0, '127.0.0.1')
  t.after(() => server.close())
  await once(server, 'listening')
  const get = (path, options) =>
    fetch('http://127.0.0.1:' + server.address().port + path, options)
  const page = await get('/')
  assert.equal(page.status, 200)
  const html = await page.text()
  const links = new Set([...html.matchAll(/(?:src|href|poster)="(\/[^"]+)"/g)].map(x => x[1]))
  assert.ok(links.size >= 66)
  assert.equal([...links].filter(url => url.startsWith('/globe/teams/')).length, 10)
  assert.ok(html.includes('id="city-weather"'))
  assert.ok(html.includes('id="duels"'))
  for (const file of ['A.mp4', 'B.mp4', 'B-friday-replay.jpg', 'gestures.mp4',
      'A-buffalo-cleveland.jpg', 'B-buffalo-cleveland.jpg',
      'A-chicago-kansas-city.jpg', 'B-chicago-kansas-city.jpg',
      'buffalo-cleveland-labels.jpg', 'chicago-kansas-city-labels.jpg']) {
    assert.ok(links.has('/duel-study/segment/' + file))
  }
  assert.ok(html.includes('id="cast-cues"') && html.includes('href="#cast-cues"'))
  const cues = [...links].filter(url => url.startsWith('/globe/cues/'))
  assert.equal(cues.length, 30)
  assert.ok(html.includes('id="welcome"') && html.includes('href="#welcome"'))
  for (const name of ['welcome.mp4', 'snow.png', 'rain.png', 'heat.png', 'cold.png']) {
    assert.ok(links.has('/globe/mood/' + name))
  }
  assert.equal((await get('/globe/mood/globe-frames.csv')).status, 404)
  assert.ok(html.includes('id="rivalry"') && html.includes('href="#rivalry"'))
  for (const name of ['original','stare','flex','slump','reverse','mirror','shake','still']) {
    assert.ok(links.has('/globe/cues/rivalry/' + name + '.png'))
  }
  assert.equal((await get('/globe/cues/rivalry/results.json')).status, 404)
  assert.ok(html.includes('id="title-gauge"') && html.includes('href="#title-gauge"'))
  for (const name of ['alone','impact','cap','finish']) {
    assert.ok(links.has('/globe/cues/title/title-' + name + '.png'))
  }
  assert.equal((await get('/globe/cues/title/touch.json')).status, 404)
  assert.ok(html.includes('id="weather-props"') && html.includes('href="#weather-props"'))
  for (const name of ['prop-snowDump','prop-rainBurst','prop-heatShimmer','prop-coldSnap',
    'weather-snow','weather-rain','weather-heat','weather-cold']) {
    assert.ok(links.has('/globe/cues/' + name + '.png'))
  }
  for (const name of ['stamp-start','stamp-hit','crown','snow','meter','spin','reduced']) {
    assert.ok(links.has('/globe/cues/' + name + '.png'))
  }
  assert.equal((await get('/globe/cues/touch.log')).status, 404)
  assert.ok(html.includes('id="polish"'))
  for (const file of ['reel.mp4', 'gauge-play.mp4', 'contact-sheet.png', 'poster.png', 'simulator.mp4']) {
    assert.ok(links.has('/cast/polish/' + file))
  }
  assert.equal((await get('/cast/polish/simulator/measure/on/metrics.json')).status, 404)
  assert.ok(html.includes('id="cast-order"'))
  for (const scene of ['landing', 'duel']) {
    for (const version of ['before', 'after']) {
      assert.ok(links.has('/cast/compositing/' + scene + '-' + version + '.png'))
    }
  }
  assert.ok(links.has('/cast/compositing/bar-opt-in.png'))
  assert.ok(links.has('/cast/compositing/bar-default.png'))
  assert.equal((await get('/cast/compositing/fixture.dart')).status, 404)
  assert.ok(html.includes('id="cast"'))
  assert.equal([...links].filter(url => url.startsWith('/cast/mascot/') && url.endsWith('-pair.png')).length, 9)
  assert.ok(links.has('/cast/mascot/checks/day.png'))
  assert.ok(links.has('/cast/turnaround/mascot.png'))
  for (const shelf of ['gauges','avatars','city-objects']) {
    assert.ok(links.has('/cast/' + shelf + '/proof.png'))
  }
  assert.ok(html.includes('id="cities"'))
  assert.ok(html.includes('id="cheyenne"') && html.includes('href="#cheyenne"'))
  for (const file of ['cheyenne.png','cheyenne.mp4','western.png']) {
    assert.ok(links.has('/cast/city-objects/' + file))
  }
  assert.ok(links.has('/cast/city-objects/idles.mp4'))
  assert.ok(links.has('/cast/city-objects/idles.png'))
  const strips = [...links].filter(url => url.startsWith('/cast/city-objects/rows/'))
  assert.equal(strips.length, 18)
  assert.equal((await get('/cast/city-objects/rows/19.png')).status, 404)
  assert.equal((await get('/cast/city-objects/inventory.json')).status, 404)
  for (const file of ['CIBison', 'CIPig', 'CIPick']) {
    assert.ok(links.has('/cast/city-objects/simulator/' + file + '.png'))
  }
  assert.equal((await get('/cast/city-objects/private.png')).status, 404)
  assert.ok(html.includes('id="avatars"'))
  for (const item of ['bearAvatar', 'boltAvatar', 'cactusAvatar', 'dropAvatar', 'penguinAvatar', 'snowmanAvatar', 'sunAvatar', 'yetiAvatar']) {
    assert.ok(links.has('/cast/turnaround/' + item + '.png'))
    for (const file of ['pair.png', 'turntable.mp4', 'glimmer.mp4']) {
      assert.ok(links.has('/cast/' + item + '/' + file))
    }
  }
  assert.ok(html.includes('id="gauges"'))
  for (const item of ['snowGauge', 'rainGauge', 'heatGauge', 'coldGauge', 'lightning']) {
    assert.ok(links.has('/cast/turnaround/' + item + '.png'))
    for (const file of ['pair.png', 'turntable.mp4', 'fill.mp4']) {
      assert.ok(links.has('/cast/' + item + '/' + file))
    }
  }
  assert.equal([...links].filter(url => url.startsWith('/globe/duel/final/')).length, 5)
  assert.ok(links.has('/globe/system/app-icon.jpg'))
  assert.equal([...links].filter(url => url.startsWith('/globe/weather/final/')).length, 5)
  for (const name of ['B.mp4', 'B-rain-tilt-night.jpg', 'B-snow-tilt-day.jpg',
                      'B-lightning-tilt-night.jpg', 'B-rain-orbit-night.jpg']) {
    assert.ok(links.has('/globe/weather/final/' + name))
  }
  assert.equal([...links].filter(url => url.startsWith('/globe/home/')).length, 6)
  assert.equal([...links].filter(url => url.startsWith('/globe/lightning/')).length, 2)
  assert.equal([...links].filter(url => url.startsWith('/globe/sharpness/')).length, 12)
  assert.equal([...links].filter(url => url.startsWith('/look/')).length, 12)
  assert.equal([...links].filter(url => url.startsWith('/globe/polish/structure/')).length, 12)
  for (const name of ['clouds-close', 'twilight', 'sunset', 'astc-islands', 'astc-relief']) {
    for (const side of ['a','b']) assert.ok(links.has(`/globe/polish/${name}-${side}.jpg`))
  }
  assert.equal([...links].filter(url => url.startsWith('/quality-')).length, 4)
  assert.ok(links.has('/efficient-control.jpg'))
  assert.equal([...links].filter(url => url.startsWith('/compare/')).length, 9)
  for (const url of ['/study-skyline.jpg','/study-home.jpg','/iphone-motion-look-fair.svg',
    '/iphone-bars.svg','/iphone-bars-sustained.svg','/iphone-bars-full.svg','/iphone-bars-efficient.svg',
    '/iphone-motion-optical.svg','/compare/contact-sheet.jpg','/look/06-twilight-b.jpg']) {
    assert.ok(links.has(url), url)
  }
  for (const url of ['/bars.mp4','/globe.mp4','/motion.mp4','/iphone-motion.svg']) {
    assert.ok(links.has(url),url)
  }
  for (const url of links) {
    const media = await get(url, {method:'HEAD'})
    assert.equal(media.status, 200, url)
    assert.equal(Number(media.headers.get('Content-Length')), 1234, url)
    const types = {jpg:'image/jpeg', png:'image/png', mp4:'video/mp4', svg:'image/svg+xml'}
    assert.equal(media.headers.get('Content-Type'), types[url.split('.').pop()])
  }
  for (const path of ['/private.jpg','/package.json','/../.git/config','/.cache/','/layers/','/ios/Flutter/Identity.xcconfig',
    '/duel-study/segment/checks/A-values.txt','/duel-study/segment/A.mov',
    '/cast/mascot/sim-timing/summary.json', '/cast/mascot/checks/day.log', '/cast/mascot.cast',
    '/globe/system/events.txt','/globe/duel/final/arc-events.txt','/globe/duel/card19.csv',
    '/compare/','/look/','/iphone-bars-look.csv','/iphone-bars-sustained.csv.gz','/iphone-bars-efficient.csv.gz',
    '/iphone-bars-full.csv.gz','/iphone-motion-optical.csv','/look/06-final.json']) {
    assert.equal((await get(path)).status, 404)
  }
  assert.equal((await get('/', {method:'POST'})).status, 405)
  for (const url of ['/bars.mp4','/globe.mp4','/motion.mp4','/globe/weather/final/B.mp4','/globe/duel/final/arc.mp4',
    '/cast/mascot/reel/simulator.mp4','/cast/mascot/turntable.mp4','/cast/mascot/dance.mp4','/cast/mascot/shuffle.mp4']) {
    for (const query of ['bytes=0-1', 'bytes=-2', 'bytes=10-11']) {
      const video = await get(url, {headers: {Range: query}})
      assert.equal(video.status, 206)
      assert.equal((await video.arrayBuffer()).byteLength, 2)
      assert.match(video.headers.get('Content-Range'), /^bytes \d+-\d+\/\d+$/)
    }
  }
  for (const query of ['bytes=-0','bytes=3-1','bytes=999999999-','bytes=1-2,3-4']) {
    assert.equal((await get('/globe.mp4', {headers: {Range: query}})).status, 416)
  }
})
