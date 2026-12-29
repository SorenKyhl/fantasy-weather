#!/usr/bin/env node
// Records NWS Daily Climate Reports (CLI) from Iowa Environmental Mesonet, the same
// source as the prototype's scripts/update-live.mjs, as test fixtures. Each file keeps
// the response shape and only our 72 stations, with only the properties ingest reads.
//
//   node scripts/record-cli-fixtures.mjs 2026-11-30 2026-12-27
import {readFileSync, writeFileSync} from 'node:fs'

const [from, to] = process.argv.slice(2)
if (!from || !to) throw Error('Usage: record-cli-fixtures.mjs <from YYYY-MM-DD> <to YYYY-MM-DD>')
const cities = JSON.parse(readFileSync(new URL('../data/cities.json', import.meta.url), 'utf8'))
const wanted = new Set(cities.map(c => c.nws_cli_id).filter(Boolean))
const KEEP = ['station', 'valid', 'product', 'high', 'low', 'precip', 'snow']
const DAY = 86400000

for (let t = Date.parse(from); t <= Date.parse(to); t += DAY) {
  const date = new Date(t).toISOString().slice(0, 10)
  const res = await fetch(`https://mesonet.agron.iastate.edu/geojson/cli.py?dt=${date}`, {
    headers: {'User-Agent': 'weather-game fixture recorder'}, signal: AbortSignal.timeout(30000),
  })
  if (!res.ok) throw Error(`${date}: HTTP ${res.status}`)
  const {features} = await res.json()
  const kept = features
    .filter(f => wanted.has(f.properties.station))
    .map(f => ({properties: Object.fromEntries(KEEP.map(k => [k, f.properties[k]]))}))
    .sort((a, b) => a.properties.station.localeCompare(b.properties.station))
  writeFileSync(new URL(`../fixtures/cli/${date}.json`, import.meta.url),
    JSON.stringify({type: 'FeatureCollection', recorded_at: new Date().toISOString(), features: kept}, null, 1) + '\n')
  console.error(`${date}: ${kept.length} of ${wanted.size} stations`)
  await new Promise(r => setTimeout(r, 1000))
}
