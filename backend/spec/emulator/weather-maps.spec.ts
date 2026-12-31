// Weather maps: the server fetches each NOAA map once for every phone. A phone shows what
// the manifest names, so a wrong manifest is a wrong sky for everyone at once: each test
// names what must hold for the app to trust it.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import type {Timestamp} from 'firebase-admin/firestore'
import {decodeRgba, encodeGray} from '../../src/png.ts'
import {LAYERS} from '../../src/weather_maps.ts'
import type {LayerId, WeatherMapDoc} from '../../src/weather_maps.ts'
import {clearEmulators, labelsOf, startApi} from './support.ts'
import type {TestApi} from './support.ts'

let api: TestApi
// What "NOAA" answers in these tests: the newest observation time per layer, and whether a
// layer's host is down or sends an error page.
const observed: Record<string, string> = {}
const broken = new Set<string>()
let errorPage = false
let requests: string[] = []

const IDS = Object.keys(LAYERS) as LayerId[]
// A valid radar picture of the right size; the conversion itself has its own test (spec/unit).
const noaaRadar = Buffer.from(encodeGray(2048, 1024, new Uint8Array(2048 * 1024)))
const body = (id: LayerId, time: string) => id === 'radar' ? noaaRadar : Buffer.concat([
  Buffer.from(LAYERS[id].format === 'png' ? [0x89, 0x50, 0x4e, 0x47] : LAYERS[id].format === 'jpeg' ? [0xff, 0xd8, 0xff] : [0x47, 0x52, 0x49, 0x42]), Buffer.from(`${id} ${time}`)])

before(async () => {
  await clearEmulators()
  api = await startApi('2026-12-10T15:00:00Z')
  api.deps.mapSource = {
    name: 'fixtures',
    async get(url) {
      requests.push(url.href)
      const id = IDS.find(l => LAYERS[l].host === url.host && (LAYERS[l].name === null || url.searchParams.get('LAYERS') === LAYERS[l].name))
      if (url.searchParams.get('request') === 'GetCapabilities') {
        if ([...broken].some(l => LAYERS[l as LayerId].host === url.host)) throw Error(`${url.host} answered HTTP 503`)
        return Buffer.from(IDS.filter(l => LAYERS[l].name).map(l => `<Layer><Name>${LAYERS[l].name}</Name><Dimension name="time" units="ISO8601" default="${observed[l]}">x</Dimension></Layer>`).join(''))
      }
      if (broken.has(id!)) throw Error(`${url.host} answered HTTP 503`)
      if (errorPage) return Buffer.from('<?xml version="1.0"?><ServiceExceptionReport/>')
      return body(id!, id === 'wind' ? url.searchParams.get('file')! : url.searchParams.get('TIME')!)
    },
  }
})
after(() => api.close())

const run = async (at: string) => { api.setNow(at); requests = []; return api.call('POST', '/internal/weather-maps') }
const manifest = async (id: LayerId) => (await api.deps.db.doc(`weather_maps/${id}`).get()).data() as WeatherMapDoc
const download = async (url: string) => api.call('GET', new URL(url).pathname)
const iso = (t: unknown) => (t as Timestamp).toDate().toISOString()

test('a run stores every layer once, and the manifest says exactly what a phone will download', async () => {
  Object.assign(observed, {radar: '2026-12-10T14:55:57Z', goes: '2026-12-10T14:53:00Z', clouds: '2026-12-10T13:00:00Z', lightning: '2026-12-10T14:45:00Z'})
  const res = await run('2026-12-10T15:00:00Z')
  assert.equal(res.status, 200, JSON.stringify(res.body))
  assert.deepEqual({...res.body, duration_ms: 0}, {source: 'fixtures', layers_due: 5, layers_written: 5, layers_unchanged: 0, layers_failed: 0, bytes_written: res.body.bytes_written, duration_ms: 0})

  for (const id of IDS) {
    const doc = await manifest(id), layer = LAYERS[id]
    // The app checks the download against these two before it shows anything.
    const file = await download(doc.url)
    assert.equal(file.status, 200, id)
    assert.equal(createHash('sha256').update(file.body).digest('hex'), doc.sha256, id)
    assert.equal(file.body.length, doc.bytes, id)
    assert.deepEqual([doc.version, doc.layer, doc.encoding, doc.width, doc.height, doc.bbox, doc.refresh_s, doc.max_age_s, doc.last_error, doc.failing_since],
      [1, id, layer.encoding, layer.width, layer.height, layer.bbox, layer.refresh_min * 60, layer.max_age_min * 60, null, null], id)
    // The app accepts only plain names under the layer's own folder.
    assert.match(doc.path, new RegExp(`^${id}/[a-z0-9-]+\\.(png|jpg|grib2)$`), id)
    assert.ok(doc.url.endsWith(`/weather-maps/files/${doc.path}`), id)
    assert.equal(iso(doc.written_at), '2026-12-10T15:00:00.000Z', id)
  }
  // The time of the weather, not of the download; for wind, the forecast's valid time.
  assert.equal(iso((await manifest('radar')).observed_at), '2026-12-10T14:55:57.000Z')
  assert.equal(iso((await manifest('wind')).observed_at), '2026-12-10T15:00:00.000Z')
  // The unchanged layers are NOAA's bytes; the radar is a one-channel picture of the same size.
  assert.deepEqual((await download((await manifest('goes')).url)).body, body('goes', '2026-12-10T14:53:00Z'))
  const radar = decodeRgba((await download((await manifest('radar')).url)).body)
  assert.deepEqual([radar.width, radar.height], [2048, 1024])
  // The two satellite layers share one list of layers: asked for once, and NOAA is asked
  // for the same picture the app asked for.
  assert.equal(requests.filter(r => r.includes('GetCapabilities') && r.includes('/satellite/')).length, 1)
  assert.ok(requests.some(r => r.includes('LAYERS=conus_bref_qcd') && r.includes('BBOX=-130%2C20%2C-60%2C55') && r.includes('WIDTH=2048') && r.includes('TIME=2026-12-10T14%3A55%3A57Z') && r.includes('TRANSPARENT=TRUE')))
  assert.ok(requests.some(r => r.includes('dir=%2Fgfs.20261210%2F06%2Fatmos') && r.includes('file=gfs.t06z.pgrb2.1p00.f009')))

  // The run is on record: one event and log line for the run, one line per layer.
  const event = (await api.events()).findLast(e => e.event === 'server.weather_maps.completed')!
  assert.equal(event.properties.layers_written, 5)
  const lines = api.logs.filter(l => l.message === 'weather_maps.layer.read' && labelsOf(l).request_id === event.request_id)
  assert.deepEqual(lines.map(l => [l.layer, l.outcome]).sort(), IDS.map(id => [id, 'written']).sort())
})

test('a second run with nothing new writes nothing: no listener is woken, no phone downloads again', async () => {
  const before = await api.deps.db.collection('weather_maps').get()
  const res = await run('2026-12-10T15:00:30Z')
  assert.deepEqual([res.body.layers_due, res.body.layers_written, res.body.layers_unchanged], [5, 0, 5])
  const after = await api.deps.db.collection('weather_maps').get()
  assert.deepEqual(after.docs.map(d => d.updateTime.toMillis()), before.docs.map(d => d.updateTime.toMillis()))
  assert.ok(!requests.some(r => r.includes('GetMap') || r.includes('gfs')), 'no picture was fetched')
})

test('each layer is asked for on its own interval, and the picture before the last is deleted', async () => {
  const first = await manifest('radar')
  // 15:05: only the radar is due (5 min); the satellite (10 min) and the rest are not.
  observed.radar = '2026-12-10T15:01:58Z'
  observed.goes = '2026-12-10T15:03:00Z'
  let res = await run('2026-12-10T15:05:00Z')
  assert.deepEqual([res.body.layers_due, res.body.layers_written], [1, 1])
  const second = await manifest('radar')
  assert.equal(second.previous_path, first.path)
  // A phone that started the download just before the change still gets its picture.
  assert.equal((await download(first.url)).status, 200)

  observed.radar = '2026-12-10T15:07:58Z'
  res = await run('2026-12-10T15:10:00Z')
  assert.deepEqual([res.body.layers_due, res.body.layers_written], [2, 2]) // radar and satellite
  assert.equal((await download(first.url)).status, 404)
  assert.equal((await download(second.url)).status, 200)
  assert.equal(iso((await manifest('goes')).observed_at), '2026-12-10T15:03:00.000Z')
})

test('when a feed fails the last good picture stays, the manifest says so, and the next run tries again', async () => {
  const good = await manifest('radar')
  broken.add('radar')
  try {
    // 15:15: radar and lightning are due. One fails, the run still answers and records it.
    let res = await run('2026-12-10T15:15:00Z')
    assert.deepEqual([res.status, res.body.layers_due, res.body.layers_failed, res.body.layers_unchanged], [200, 2, 1, 1])
    let doc = await manifest('radar')
    assert.deepEqual([doc.url, doc.sha256, iso(doc.observed_at)], [good.url, good.sha256, iso(good.observed_at)])
    assert.match(doc.last_error!, /503/)
    assert.equal(iso(doc.failing_since), '2026-12-10T15:15:00.000Z')
    assert.equal((await download(good.url)).status, 200)
    const problem = (await api.events()).findLast(e => e.event === 'server.problem.recorded' && e.properties.name === 'weather_maps.layer.failed')!
    assert.equal(problem.properties.layer, 'radar')
    assert.ok(api.logs.some(l => l.message === 'weather_maps.layer.failed' && l.severity === 'ERROR' && labelsOf(l).error_ref === problem.properties.ref))

    // Still failing: the manifest is not written again, and "since" stays the first time.
    const stamp = (await api.deps.db.doc('weather_maps/radar').get()).updateTime!.toMillis()
    res = await run('2026-12-10T15:20:00Z')
    assert.equal((await api.deps.db.doc('weather_maps/radar').get()).updateTime!.toMillis(), stamp)

    // An error page with HTTP 200 (what a WMS sends) is not a picture.
    broken.delete('radar')
    errorPage = true
    observed.radar = '2026-12-10T15:19:58Z'
    res = await run('2026-12-10T15:25:00Z')
    // The radar was the only layer due, so the whole run counts as failed.
    assert.deepEqual([res.status, res.body.code], [502, 'weather_maps/source_unavailable'])
    doc = await manifest('radar')
    assert.deepEqual([doc.url, iso(doc.failing_since)], [good.url, '2026-12-10T15:15:00.000Z'])
    errorPage = false

    // 15:26 is no five-minute mark, but a failing layer is tried on every run.
    res = await run('2026-12-10T15:26:00Z')
    assert.deepEqual([res.body.layers_due, res.body.layers_written], [1, 1])
    doc = await manifest('radar')
    assert.deepEqual([doc.last_error, doc.failing_since, iso(doc.observed_at)], [null, null, '2026-12-10T15:19:58.000Z'])
  } finally {
    broken.delete('radar')
    errorPage = false
  }
})

test('when no source answers, the run fails loud so that Cloud Scheduler shows it', async () => {
  for (const id of IDS) broken.add(id)
  try {
    const res = await run('2026-12-10T18:00:00Z')
    assert.deepEqual([res.status, res.body.code], [502, 'weather_maps/source_unavailable'])
    const line = api.logs.find(l => labelsOf(l).error_ref === res.body.ref)!
    assert.deepEqual([line.message, line.layers_due, line.layers_failed], ['api.request.failed', 5, 5])
    for (const id of IDS) assert.ok((await manifest(id)).last_error, id)
  } finally {
    broken.clear()
  }
})

test('only stored pictures are served: no path leads out of the folder', async () => {
  for (const path of ['/weather-maps/files/radar/nothing.png', '/weather-maps/files/secrets/x.png', '/weather-maps/files/radar/..%2F..%2Fpackage.json', '/weather-maps/files/radar/UPPER.png'])
    assert.equal((await api.call('GET', path)).status, 404, path)
})
