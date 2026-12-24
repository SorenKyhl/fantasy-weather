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

const stations = {}
const issued = {}
for (const date of dates) {
  const res = await fetch(URL_FOR(date), {headers: {'User-Agent': 'fantasy-weather live scoring'}})
  if (!res.ok) { console.error(`${date}: HTTP ${res.status}, skipped`); continue }
  const {features = []} = await res.json()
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
}

const out = {
  source: 'NWS Daily Climate Reports (CLI) via Iowa Environmental Mesonet. Preliminary; replaced by NOAA GHCN-Daily when published.',
  updatedAt: new Date().toISOString(),
  dates,
  stations,
  issued,
}
writeFileSync(new URL('public/data/weather-live.json', ROOT), JSON.stringify(out))
console.error(`wrote public/data/weather-live.json (${dates[0]} to ${dates.at(-1)})`)
