import test from 'node:test'
import assert from 'node:assert/strict'
import {once} from 'node:events'
import {viewer} from './preview.mjs'

test('only the review, stills and seekable video are available', async t => {
  const server = viewer().listen(0, '127.0.0.1')
  t.after(() => server.close())
  await once(server, 'listening')
  const get = (path, options) =>
    fetch('http://127.0.0.1:' + server.address().port + path, options)
  const page = await get('/')
  assert.equal(page.status, 200)
  const html = await page.text()
  const links = new Set([...html.matchAll(/(?:src|href|poster)="(\/[^"]+)"/g)].map(x => x[1]))
  assert.ok(links.size >= 66)
  assert.equal([...links].filter(url => url.startsWith('/look/')).length, 12)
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
    assert.ok(Number(media.headers.get('Content-Length')) > 1000)
    const types = {jpg:'image/jpeg', mp4:'video/mp4', svg:'image/svg+xml'}
    assert.equal(media.headers.get('Content-Type'), types[url.split('.').pop()])
  }
  for (const path of ['/package.json','/../.git/config','/.cache/','/layers/','/ios/Flutter/Identity.xcconfig',
    '/compare/','/look/','/iphone-bars-look.csv','/iphone-bars-sustained.csv.gz','/iphone-bars-efficient.csv.gz',
    '/iphone-bars-full.csv.gz','/iphone-motion-optical.csv','/look/06-final.json']) {
    assert.equal((await get(path)).status, 404)
  }
  assert.equal((await get('/', {method:'POST'})).status, 405)
  for (const url of ['/bars.mp4','/globe.mp4','/motion.mp4']) {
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
