// Weather maps: the server fetches each of NOAA's map pictures once, stores it where every
// phone can download it, and writes one small manifest document per layer that the app
// listens to. Before this, every phone asked NOAA itself, up to 46 times an hour.
//
// The radar is converted to the bytes the renderer uses; the other layers are NOAA's own
// files, unchanged, so the app keeps its decoders. The contract: docs/weather-maps.md.
// A failed feed changes nothing but the manifest's `last_error`: the last good picture stays.

import {createHash} from 'node:crypto'
import {mkdir, readFile, rm, writeFile} from 'node:fs/promises'
import {dirname, join} from 'node:path'
import type {Timestamp} from 'firebase-admin/firestore'
import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {refs} from './model.ts'
import {decodeRgba, encodeGray} from './png.ts'
import {recordProblem} from './problems.ts'
import {run} from './run.ts'

const WMS = {service: 'WMS', version: '1.3.0'}
const MAX_BYTES = 4 * 1024 * 1024
const SLOT_MS = 5 * 60_000

interface Layer {
  host: string
  path: string
  // The WMS layer name. Wind is one filtered GRIB2 file and has none.
  name: string | null
  format: 'png' | 'jpeg' | 'grib2'
  // What the stored bytes are, for the app (docs/weather-maps.md).
  encoding: 'r8_png' | 'wms_png' | 'wms_jpeg' | 'grib2'
  width: number
  height: number
  // West, south, east, north, in degrees.
  bbox: [number, number, number, number]
  // How often the server asks, and how old an observation the app may still show as current.
  refresh_min: number
  max_age_min: number
}

// The same requests the app made itself (app/lib/weather/source.dart), in the order of
// how often they change.
export const LAYERS = {
  radar: {host: 'opengeo.ncep.noaa.gov', path: '/geoserver/conus/conus_bref_qcd/ows', name: 'conus_bref_qcd', format: 'png', encoding: 'r8_png', width: 2048, height: 1024, bbox: [-130, 20, -60, 55], refresh_min: 5, max_age_min: 25},
  goes: {host: 'nowcoast.noaa.gov', path: '/geoserver/observations/satellite/ows', name: 'goes_longwave_imagery', format: 'jpeg', encoding: 'wms_jpeg', width: 4096, height: 2048, bbox: [-135, 11, -57, 50], refresh_min: 10, max_age_min: 45},
  lightning: {host: 'nowcoast.noaa.gov', path: '/geoserver/observations/lightning_detection/ows', name: 'ldn_lightning_strike_density', format: 'png', encoding: 'wms_png', width: 2048, height: 1024, bbox: [-180, -90, 180, 90], refresh_min: 15, max_age_min: 60},
  clouds: {host: 'nowcoast.noaa.gov', path: '/geoserver/observations/satellite/ows', name: 'global_longwave_imagery_mosaic', format: 'jpeg', encoding: 'wms_jpeg', width: 4096, height: 2048, bbox: [-180, -90, 180, 90], refresh_min: 60, max_age_min: 360},
  wind: {host: 'nomads.ncep.noaa.gov', path: '/cgi-bin/filter_gfs_1p00.pl', name: null, format: 'grib2', encoding: 'grib2', width: 360, height: 181, bbox: [-180, -90, 180, 90], refresh_min: 180, max_age_min: 360},
} as const satisfies Record<string, Layer>
export type LayerId = keyof typeof LAYERS

const CONTENT_TYPE = {png: 'image/png', jpeg: 'image/jpeg', grib2: 'application/octet-stream'} as const
// The first bytes of each format. A WMS error is XML with HTTP 200: it fails here.
const MAGIC = {png: [0x89, 0x50, 0x4e, 0x47], jpeg: [0xff, 0xd8, 0xff], grib2: [0x47, 0x52, 0x49, 0x42]} as const

// weather_maps/{layer}: what the app listens to. It changes only when a new picture is
// stored or when the feed starts or stops failing, so a listener is not woken for nothing.
export const CONTRACT_VERSION = 1

export interface WeatherMapDoc {
  version: number
  layer: LayerId
  encoding: Layer['encoding']
  // Where to download the picture. The name never repeats, so it can be cached for ever.
  url: string
  sha256: string
  bytes: number
  content_type: string
  width: number
  height: number
  bbox: [number, number, number, number]
  // The time of the weather in the picture, not of the download.
  observed_at: Timestamp | Date
  written_at: Timestamp | Date
  refresh_s: number
  max_age_s: number
  // Set while the feed fails; the fields above still describe the last good picture.
  last_error: string | null
  failing_since: Timestamp | Date | null
  // Server only: the stored objects, so that the one before the last can be deleted.
  path: string
  previous_path: string | null
}

export interface MapSource {
  name: 'fixtures' | 'live'
  get(url: URL): Promise<Uint8Array>
}

export interface MapStore {
  // Stores the bytes under `path` and answers the URL a phone downloads them from.
  put(path: string, bytes: Uint8Array, contentType: string): Promise<string>
  remove(path: string): Promise<void>
}

export const liveMapSource: MapSource = {
  name: 'live',
  async get(url) {
    const res = await fetch(url, {headers: {'User-Agent': 'weather-game map cache'}, redirect: 'error', signal: AbortSignal.timeout(30_000)})
    if (!res.ok) throw Error(`${url.host} answered HTTP ${res.status}`)
    const bytes = new Uint8Array(await res.arrayBuffer())
    if (bytes.length > 16 * 1024 * 1024) throw Error(`${url.host} sent ${bytes.length} bytes`)
    return bytes
  },
}

// For `make dev`: the dated sample pictures that the app ships, at their own times, so the
// emulator serves real pictures and reaches no outside host.
const SAMPLES: Record<LayerId, [string, string]> = {
  radar: ['radar.png', '2026-12-27T20:09:57Z'], goes: ['goes.jpg', '2026-12-27T20:03:00Z'], lightning: ['lightning.png', '2026-12-27T19:45:00Z'],
  clouds: ['infrared.jpg', '2026-12-27T19:00:00Z'], wind: ['wind.grib2', '2026-12-27T18:00:00Z'],
}
export function sampleMapSource(dir: URL): MapSource {
  return {
    name: 'fixtures',
    async get(url) {
      const id = (Object.keys(LAYERS) as LayerId[]).find(l => LAYERS[l].host === url.host && (LAYERS[l].name === null || url.searchParams.get('LAYERS') === LAYERS[l].name || url.searchParams.get('request') === 'GetCapabilities'))!
      if (url.searchParams.get('request') !== 'GetCapabilities') return readFile(new URL(SAMPLES[id][0], dir))
      const all = (Object.keys(LAYERS) as LayerId[]).filter(l => LAYERS[l].name)
      return Buffer.from(all.map(l => `<Layer><Name>${LAYERS[l].name}</Name><Dimension name="time" default="${SAMPLES[l][1]}"/></Layer>`).join(''))
    },
  }
}

const CACHE_CONTROL = 'public, max-age=31536000, immutable'

export function bucketStore(bucket: {name: string; file(path: string): {save(data: Buffer, options: object): Promise<void>; delete(options: object): Promise<unknown>}}): MapStore {
  return {
    async put(path, bytes, contentType) {
      await bucket.file(path).save(Buffer.from(bytes), {resumable: false, contentType, metadata: {cacheControl: CACHE_CONTROL}})
      return `https://storage.googleapis.com/${bucket.name}/${path}`
    },
    async remove(path) { await bucket.file(path).delete({ignoreNotFound: true}) },
  }
}

// The emulator's store: files in a folder, served by the API itself (GET /weather-maps/files/*).
export function folderStore(dir: string, baseUrl: string): MapStore {
  return {
    async put(path, bytes) {
      await mkdir(dirname(join(dir, path)), {recursive: true})
      await writeFile(join(dir, path), bytes)
      return `${baseUrl}/weather-maps/files/${path}`
    },
    async remove(path) { await rm(join(dir, path), {force: true}) },
  }
}

// GFS 1°: the last three-hour valid time, from the run six hours before its six-hour
// boundary, which is published by then.
const HOUR = 3_600_000
function windRequest(now: Date): {observed: Date; url: URL} {
  const valid = Math.floor(now.getTime() / (3 * HOUR)) * 3 * HOUR
  const cycle = new Date(Math.floor(valid / (6 * HOUR)) * 6 * HOUR - 6 * HOUR)
  const hour = String(cycle.getUTCHours()).padStart(2, '0'), lead = String((valid - cycle.getTime()) / HOUR).padStart(3, '0')
  const url = new URL(`https://${LAYERS.wind.host}${LAYERS.wind.path}`)
  url.search = new URLSearchParams({dir: `/gfs.${cycle.toISOString().slice(0, 10).replaceAll('-', '')}/${hour}/atmos`, file: `gfs.t${hour}z.pgrb2.1p00.f${lead}`, var_UGRD: 'on', var_VGRD: 'on', lev_10_m_above_ground: 'on'}).toString()
  return {observed: new Date(valid), url}
}

// The time a GRIB2 forecast is for, from the file itself: its reference time (section 1)
// plus its lead in hours (section 4, template 4.0). The manifest says this and nothing we
// worked out from the clock, so it can never name a time the file is not for.
export function gribValidTime(bytes: Uint8Array): Date {
  const data = Buffer.from(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  let reference: number | null = null
  for (let at = 16; at + 5 <= data.length && data.toString('latin1', at, at + 4) !== '7777';) {
    const length = data.readUInt32BE(at), section = data[at + 4]
    if (length < 5 || at + length > data.length) break
    if (section === 1 && length >= 21) reference = Date.UTC(data.readUInt16BE(at + 12), data[at + 14]! - 1, data[at + 15], data[at + 16], data[at + 17], data[at + 18])
    // Template 0 (a forecast at a point in time), lead counted in hours.
    if (section === 4 && length >= 22 && reference !== null && data.readUInt16BE(at + 7) === 0 && data[at + 17] === 1) return new Date(reference + data.readUInt32BE(at + 18) * HOUR)
    at += length
  }
  throw Error('The wind file does not say which time it is for')
}

const wmsUrl = (layer: Layer, params: Record<string, string>) => {
  const url = new URL(`https://${layer.host}${layer.path}`)
  url.search = new URLSearchParams({...WMS, ...params}).toString()
  return url
}

// The layer's newest observation time, from the service's own list of layers.
export function latestTime(capabilities: string, name: string): Date {
  const start = capabilities.indexOf(`<Name>${name}</Name>`)
  const tag = start < 0 ? null : /<Dimension\b[^>]*\bname="time"[^>]*>/.exec(capabilities.slice(start, start + 20_000))
  const stamp = tag && /\bdefault="([^"]+)"/.exec(tag[0])?.[1]
  const time = new Date(stamp ?? '')
  if (!stamp || !stamp.endsWith('Z') || Number.isNaN(time.getTime())) throw Error(`No observation time for ${name} in the service's layer list`)
  return time
}

// MRMS reflectivity colours, weakest first (WeatherMaps.reflectivity in the iOS app).
const REFLECTIVITY = [0x918969, 0xa4a16b, 0xc2c39b, 0xc1c5b4, 0xa2a8b4, 0x7b88ae, 0x536aa3, 0x5085b7, 0x58c1b8, 0x30d65b, 0x0caf11, 0x0a730c, 0x84a004, 0xf4ca17, 0xf4b217, 0xd00808, 0xa90808, 0xf1b9fd, 0xf174fd, 0x8200e7]

// The app's own palette pass, bit for bit: where the radar picture is opaque enough, the
// nearest reflectivity colour becomes one intensity byte; weak returns fade to 0. One byte
// a pixel, rows from the north.
export function radarIntensity(png: Uint8Array, width: number, height: number): Uint8Array {
  const picture = decodeRgba(png)
  if (picture.width !== width || picture.height !== height) throw Error(`The radar picture is ${picture.width} × ${picture.height}, not ${width} × ${height}`)
  const {rgba} = picture, gray = new Uint8Array(width * height), known = new Map<number, number>()
  for (let i = 0; i < gray.length; i++) {
    const alpha = rgba[4 * i + 3]!
    if (alpha <= 160) continue
    // The app compares colours that are multiplied by their alpha.
    const r = Math.round(rgba[4 * i]! * alpha / 255), g = Math.round(rgba[4 * i + 1]! * alpha / 255), b = Math.round(rgba[4 * i + 2]! * alpha / 255)
    const key = r << 16 | g << 8 | b
    let value = known.get(key)
    if (value === undefined) {
      let best = Infinity, index = 0
      REFLECTIVITY.forEach((c, k) => {
        const error = (r - (c >> 16)) ** 2 + (g - (c >> 8 & 255)) ** 2 + (b - (c & 255)) ** 2
        if (error < best) { best = error; index = k }
      })
      value = Math.trunc(Math.min(1, Math.max(0, Math.fround((index * 5 - 27) / 47))) * 255)
      known.set(key, value)
    }
    gray[i] = value
  }
  return gray
}

const stampOf = (time: Date) => time.toISOString().replace(/\.000Z$/, 'Z')

export function runWeatherMaps(deps: Deps, request_id: string) {
  return run(deps, 'server.weather_maps.completed', request_id, () => weatherMaps(deps, request_id))
}

async function weatherMaps(deps: Deps, request_id: string) {
  const now = deps.now(), slot = Math.floor(now.getTime() / SLOT_MS)
  const summary = {source: deps.mapSource.name, layers_due: 0, layers_written: 0, layers_unchanged: 0, layers_failed: 0, bytes_written: 0}
  // The two satellite layers share one list of layers: asked for once in a run.
  const lists = new Map<string, Promise<string>>()
  const list = (layer: Layer) => {
    const url = wmsUrl(layer, {request: 'GetCapabilities'})
    if (!lists.has(url.href)) lists.set(url.href, deps.mapSource.get(url).then(bytes => Buffer.from(bytes).toString('utf8')))
    return lists.get(url.href)!
  }

  for (const id of Object.keys(LAYERS) as LayerId[]) {
    const layer: Layer = LAYERS[id], ref = refs(deps.db).weatherMap(id)
    const before = (await ref.get()).data() as WeatherMapDoc | undefined
    // Due on its own interval; at once when there is no picture yet or the last try failed.
    if (before && !before.last_error && slot % (layer.refresh_min * 60_000 / SLOT_MS) !== 0) continue
    summary.layers_due++
    const started = Date.now()
    try {
      const wind = layer.name === null ? windRequest(now) : null
      const had = before && (before.observed_at as Timestamp).toDate()
      // What should be newest now. For wind the file itself has the last word, below.
      let observed = wind ? wind.observed : latestTime(await list(layer), layer.name!)
      const unchanged = async () => {
        if (before?.last_error) await ref.update({last_error: null, failing_since: null})
        summary.layers_unchanged++
        deps.log.info('weather_maps.layer.read', {request_id, layer: id, outcome: 'unchanged', observed_at: stampOf(observed), duration_ms: Date.now() - started})
      }
      if (had && observed <= had) { await unchanged(); continue }
      const [w, s, e, n] = layer.bbox
      const fetched = await deps.mapSource.get(wind ? wind.url : wmsUrl(layer, {
        request: 'GetMap', CRS: 'CRS:84', STYLES: '', LAYERS: layer.name!, FORMAT: CONTENT_TYPE[layer.format], ...(layer.format === 'png' && {TRANSPARENT: 'TRUE'}),
        WIDTH: String(layer.width), HEIGHT: String(layer.height), BBOX: `${w},${s},${e},${n}`, TIME: stampOf(observed),
      }))
      if (fetched.length === 0 || fetched.length > MAX_BYTES || !MAGIC[layer.format].every((b, i) => fetched[i] === b))
        throw Error(`The answer for ${id} is not a ${layer.format} file of a usable size (${fetched.length} bytes)`)
      if (wind) {
        observed = gribValidTime(fetched)
        if (had && observed <= had) { await unchanged(); continue }
      }
      const bytes = layer.encoding === 'r8_png' ? encodeGray(layer.width, layer.height, radarIntensity(fetched, layer.width, layer.height)) : fetched
      const sha256 = createHash('sha256').update(bytes).digest('hex')
      // Lower case letters, digits, dot and hyphen only: the app accepts no other name.
      const path = `${id}/${stampOf(observed).replace(/[-:]/g, '').toLowerCase()}-${sha256.slice(0, 8)}.${layer.format === 'jpeg' ? 'jpg' : layer.format}`
      const url = await deps.mapStore.put(path, bytes, CONTENT_TYPE[layer.format])
      const doc: WeatherMapDoc = {
        version: CONTRACT_VERSION, layer: id, encoding: layer.encoding, url, sha256, bytes: bytes.length, content_type: CONTENT_TYPE[layer.format], width: layer.width, height: layer.height, bbox: layer.bbox,
        observed_at: observed, written_at: now, refresh_s: layer.refresh_min * 60, max_age_s: layer.max_age_min * 60, last_error: null, failing_since: null,
        path, previous_path: before?.path ?? null,
      }
      await ref.set(doc)
      // A phone may still be downloading the picture before this one: it stays. The one
      // before that goes.
      if (before?.previous_path && before.previous_path !== path) await deps.mapStore.remove(before.previous_path)
      summary.layers_written++
      summary.bytes_written += bytes.length
      deps.log.info('weather_maps.layer.read', {request_id, layer: id, outcome: 'written', observed_at: stampOf(observed), bytes: bytes.length, source_bytes: fetched.length, sha256, path, duration_ms: Date.now() - started})
    } catch (error) {
      summary.layers_failed++
      await recordProblem(deps, 'error', 'weather_maps.layer.failed', {request_id}, {layer: id, source: deps.mapSource.name, duration_ms: Date.now() - started, error})
      // The app sees that the feed fails and since when; the picture fields stay as they were.
      if (before && !before.last_error) await ref.update({last_error: String((error as Error).message).slice(0, 300), failing_since: now})
    }
  }
  if (summary.layers_due && summary.layers_failed === summary.layers_due) throw new AppError(502, 'weather_maps/source_unavailable', 'The weather map sources did not answer.', summary)
  return summary
}
