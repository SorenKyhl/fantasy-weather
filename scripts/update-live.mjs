#!/usr/bin/env node
// Pull recent daily observations so the app can score the current week.
//
// NOAA's GHCN-Daily archive (public/data/weather-weekly.json) lags about a week.
// The official same-day numbers are the NWS Daily Climate Reports (CLI) that each
// local office issues for its climate station. Iowa Environmental Mesonet parses
// every CLI into JSON; this script fetches one nationwide file per day and keeps
// our stations. Run it as often as you like (GitHub Actions runs it every 3 hours).
//
//   node scripts/update-live.mjs            # days since the archive ends, up to 35
//   node scripts/update-live.mjs --days 10
//
// Writes public/data/weather-live.json. Values are preliminary; the weekly archive
// replaces them once NOAA publishes the final record.

import {readFileSync, writeFileSync} from 'node:fs'

const ROOT = new URL('..', import.meta.url)
const DAY = 86400000
const MAX_DAYS = 35
const URL_FOR = d => `https://mesonet.agron.iastate.edu/geojson/cli.py?dt=${d}`

const history = JSON.parse(readFileSync(new URL('public/data/weather-weekly.json', ROOT), 'utf8'))
const byCli = new Map(history.stations.filter(s => s.nwsCli).map(s => [s.nwsCli, s.id]))

const iso = t => new Date(t).toISOString().slice(0, 10)
const today = iso(Date.now())
const archiveEnd = Date.parse(history.weekStarts.at(-1) + 'T00:00:00Z') + 7 * DAY // day after last archived week
const arg = process.argv.indexOf('--days')
const days = arg > 0 ? Number(process.argv[arg + 1]) : Math.min(MAX_DAYS, Math.ceil((Date.parse(today) - archiveEnd) / DAY) + 1)
const dates = Array.from({length: days}, (_, i) => iso(Date.parse(today) - (days - 1 - i) * DAY))

// CLI uses "M" for missing and "T" for a trace (scored as 0, like the archive).
function num(v) {
  if (v === 'T') return 0
  const n = typeof v === 'number' ? v : v == null || v === '' ? NaN : Number(v)
  return Number.isFinite(n) ? n : null
}

// Keep what we already have, so a failed request never erases a day.
let previous = {stations: {}, issued: {}}
try { previous = JSON.parse(readFileSync(new URL('public/data/weather-live.json', ROOT), 'utf8')) } catch {}

const sleep = ms => new Promise(r => setTimeout(r, ms))
async function getJson(url) {
  for (let attempt = 0; ; attempt++) {
    try {
      const res = await fetch(url, {headers: {'User-Agent': 'fantasy-weather live scoring'}, signal: AbortSignal.timeout(30000)})
      if (!res.ok) throw Error(`HTTP ${res.status}`)
      return await res.json()
    } catch (e) {
      if (attempt >= 4) throw e
      await sleep(2000 * 2 ** attempt)
    }
  }
}

const stations = {}
const issued = {}
let failures = 0
for (const date of dates) {
  let features
  try { ({features = []} = await getJson(URL_FOR(date))) }
  catch (e) {
    failures++
    console.error(`${date}: ${e.cause?.code ?? e.message}; keeping previous data`)
    for (const [id, days] of Object.entries(previous.stations ?? {})) if (days[date]) (stations[id] ??= {})[date] = days[date]
    for (const [id, days] of Object.entries(previous.issued ?? {})) if (days[date]) (issued[id] ??= {})[date] = days[date]
    continue
  }
  let kept = 0
  for (const {properties: p} of features) {
    const id = byCli.get(p.station)
    if (!id || p.valid !== date) continue
    ;(stations[id] ??= {})[date] = {
      high: num(p.high), low: num(p.low), precip: num(p.precip), snow: num(p.snow),
      snowDepth: num(p.snowdepth), gust: num(p.highest_gust_speed),
    }
    ;(issued[id] ??= {})[date] = p.product?.slice(0, 12) // yyyymmddhhmm UTC of the report used
    kept++
  }
  console.error(`${date}: ${kept} of ${byCli.size} stations`)
  await sleep(1000)
}
if (failures === dates.length) { console.error('Every request failed; leaving weather-live.json unchanged'); process.exit(1) }

const out = {
  source: 'NWS Daily Climate Reports (CLI) via Iowa Environmental Mesonet. Preliminary; replaced by NOAA GHCN-Daily when published.',
  updatedAt: new Date().toISOString(),
  dates,
  stations,
  issued,
}
writeFileSync(new URL('public/data/weather-live.json', ROOT), JSON.stringify(out))
console.error(`wrote public/data/weather-live.json (${dates[0]} to ${dates.at(-1)})`)
