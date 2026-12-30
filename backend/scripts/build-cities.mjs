#!/usr/bin/env node
// Builds data/cities.json and data/prior-weeks.json from the prototype's catalog and
// weather archive (read only).
// Each city gets what scoring needs without the 20-year archive: which positions it can
// start at, and its normal for each ISO week. The rules are those of
// public/scoring/index.js with the default config (baseline seasons 2007-2018, a window
// of 2 ISO weeks each side, at least 20 weeks, snow needs 5 weeks of 0.1 in or more).
//
//   node scripts/build-cities.mjs      (run from backend/)
import {readFileSync, writeFileSync} from 'node:fs'
import {catalog} from '../../public/cities.js'
import {createScorer, weekInfo} from '../../public/scoring/index.js'

const history = JSON.parse(readFileSync(new URL('../../public/data/weather-weekly.json', import.meta.url), 'utf8'))
const scorer = createScorer(history)
const {fromSeason, toSeason, windowWeeks, minWeeks} = scorer.config.baseline
const info = history.weekStarts.map(weekInfo)
const near = (a, b) => { const d = Math.abs(a - b); return Math.min(d, 52 - d) <= windowWeeks }
const FIELD = {rain: 'precip', snow: 'snow', temperature: 'tavg'}
const mean = a => a.reduce((s, v) => s + v, 0) / a.length

// The same pool as baseline() in the prototype. Temperature keeps full precision
// because points are counted in tenths of a degree from this mean.
function normal(stationId, position, isoWeek) {
  const vals = []
  history.series[stationId][FIELD[position]].forEach((v, i) => {
    if (v != null && info[i].season >= fromSeason && info[i].season <= toSeason && near(info[i].isoWeek, isoWeek)) vals.push(v)
  })
  if (vals.length < minWeeks) return null
  if (position === 'temperature') return mean(vals)
  return Math.round(vals.sort((a, b) => a - b)[Math.floor(vals.length / 2)] * 100) / 100
}

// Three stations have no daily climate report in the prototype's station list. Two of
// them do have one at the source, under these ids (Iowa Environmental Mesonet's names
// "Fairbanks" and "Juneau"). Jackson, WY is a co-op station without one: it stays null,
// gets no reading from ingest and never scores (docs/runbook.md, known gaps).
const MORE_CLI_IDS = {Fairbanks: 'PFAI', Juneau: 'PJNU'}

const slug = name => name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')
const cities = catalog.map((c, pool_index) => {
  const s = scorer.station(c.name)
  const eligible = {}, ineligible_reason = {}
  for (const position of Object.keys(FIELD)) {
    const e = scorer.eligible(s.id, position)
    eligible[position] = e.ok
    if (!e.ok) ineligible_reason[position] = e.reason
  }
  const weeks = Array.from({length: 53}, (_, i) => i + 1)
  return {
    city_id: slug(c.name), name: c.name, state: c.state, region: c.region, pool_index,
    station_id: s.id, nws_cli_id: s.nwsCli ?? MORE_CLI_IDS[c.name] ?? null, latitude_deg: s.lat, longitude_deg: s.lon,
    eligible, ineligible_reason,
    normals: {
      rain_in: weeks.map(w => normal(s.id, 'rain', w)),
      snow_in: weeks.map(w => normal(s.id, 'snow', w)),
      temperature_f: weeks.map(w => normal(s.id, 'temperature', w)),
    },
  }
})
if (new Set(cities.map(c => c.city_id)).size !== cities.length) throw Error('City ids are not unique')
writeFileSync(new URL('../data/cities.json', import.meta.url), JSON.stringify(cities, null, 1) + '\n')
console.error(`wrote data/cities.json (${cities.length} cities)`)

// What each city did in each of the last 5 years of weeks, in weather units. The
// projection scores the same week of the three years before (src/projection.ts). This is
// not in cities.json because that file is written to Firestore and the app has no use for it.
const PRIOR_WEEKS = 5 * 52
const first = history.weekStarts.length - PRIOR_WEEKS
const prior = {
  first_week_start: history.weekStarts[first],
  cities: Object.fromEntries(cities.map(c => [c.city_id, Object.fromEntries(
    Object.entries(FIELD).map(([position, field]) => [position, history.series[c.station_id][field].slice(first)]))])),
}
writeFileSync(new URL('../data/prior-weeks.json', import.meta.url), JSON.stringify(prior) + '\n')
console.error(`wrote data/prior-weeks.json (${PRIOR_WEEKS} weeks from ${prior.first_week_start})`)
