#!/usr/bin/env node
// Writes fixtures/prototype/season.json: what the prototype's own scorer (public/scoring,
// read only) gives for the sample season, with the inputs it used. spec/unit/scoring.spec.ts
// feeds the same inputs to src/scoring.ts and requires the same numbers.
//
//   node scripts/build-prototype-expectations.mjs      (run from backend/)
import {readFileSync, writeFileSync} from 'node:fs'
import {catalog} from '../../public/cities.js'
import {createScorer, loadHistory} from '../../public/scoring/index.js'

const cities = JSON.parse(readFileSync(new URL('../data/cities.json', import.meta.url), 'utf8'))
const idOf = name => cities.find(c => c.name === name).city_id
const live = JSON.parse(readFileSync(new URL('../../public/data/weather-live.json', import.meta.url), 'utf8'))
const history = await loadHistory()
const scorer = createScorer(history)
const SEASON_START = '2026-11-30'
const weekStarts = [0, 1, 2, 3].map(i => new Date(Date.parse(SEASON_START) + i * 7 * 86400000).toISOString().slice(0, 10))
const KEYS = ['rain', 'snow', 'temperature', 'flex']

// Weeks 1 and 2 come from NOAA's weekly archive; weeks 3 and 4 from daily climate reports.
const archive_weeks = {}
for (const w of weekStarts.filter(w => history.weekStarts.indexOf(w) < history.archiveWeeks)) {
  archive_weeks[w] = Object.fromEntries(cities.map(c => [c.city_id, {
    rain: scorer.observed(c.name, 'rain', w), snow: scorer.observed(c.name, 'snow', w), temperature: scorer.observed(c.name, 'temperature', w),
  }]))
}
const daily_readings = Object.fromEntries(cities.filter(c => live.stations[c.station_id]).map(c => [c.city_id,
  Object.entries(live.stations[c.station_id]).filter(([date]) => date <= history.today).sort()
    .map(([date, d]) => ({date, high_f: d.high, low_f: d.low, precip_in: d.precip, snow_in: d.snow}))]))

const scores = {}
for (const w of weekStarts) {
  scores[w] = Object.fromEntries(cities.map(c => [c.city_id, Object.fromEntries(KEYS.map(k => {
    const r = scorer.score(c.name, k, w)
    return [k, {points: r.points, observed: r.observed ?? null, value: r.value ?? null, status: r.status,
      winner: r.winner ?? null, days_reported: r.daysReported ?? null, reason: r.reason ?? null}]
  }))]))
}

// The prototype's snapshot of its last day, in the shape of the source's response. On
// 27 December at 18:08 UTC a few stations had a morning report for that day, which the
// source replaced the next morning. The seed ingests this file for 27 December so that
// the seeded Fisher Hall shows the numbers the app's sample shows.
const m = v => v ?? 'M'
const sample = cities.filter(c => live.stations[c.station_id]?.[history.today]).map(c => {
  const d = live.stations[c.station_id][history.today]
  return {properties: {station: c.nws_cli_id, valid: history.today, product: live.issued[c.station_id]?.[history.today], high: m(d.high), low: m(d.low), precip: m(d.precip), snow: m(d.snow)}}
})
writeFileSync(new URL(`../fixtures/cli-sample/${history.today}.json`, import.meta.url), JSON.stringify({
  type: 'FeatureCollection', note: `From the prototype's public/data/weather-live.json, updated ${live.updatedAt}`, features: sample}, null, 1) + '\n')

// The eight prefilled Fisher Hall rosters (public/demo.js), then the globe's bundled draft
// that the app shows as Lake Effect Mob. Order: rain, rain, snow, snow, temperature,
// temperature, flex, bench.
const SLOTS = ['rain', 'rain', 'snow', 'snow', 'temperature', 'temperature', 'flex']
const rosters = [
  [8,51,0,47,4,55,40,5],[6,52,7,49,13,58,41,14],[12,57,10,50,9,59,42,15],[16,61,17,53,18,60,43,19],
  [2,62,1,54,21,48,64,22],[3,63,20,56,23,44,67,24],[26,38,27,11,29,45,68,28],[25,36,32,34,31,46,69,30],
].map((r, i) => ({name: i === 5 ? 'Dew Point Dynasty' : `Prototype roster ${i + 1}`, cities: r.map(n => catalog[n].name)}))
rosters.push({name: 'Lake Effect Mob', cities: ['New Orleans', 'Seattle', 'Buffalo', 'Denver', 'Chicago', 'Phoenix', 'San Antonio', 'Miami']})
const teams = rosters.map(t => ({
  name: t.name, city_ids: t.cities.map(idOf),
  totals: Object.fromEntries(weekStarts.map(w => [w,
    scorer.scoreLineup(t.cities.slice(0, 7).map((city, i) => ({city, position: SLOTS[i]})), w).total])),
}))

writeFileSync(new URL('../fixtures/prototype/season.json', import.meta.url),
  JSON.stringify({as_of: history.today, season_start_date: SEASON_START, week_starts: weekStarts, archive_weeks, daily_readings, scores, teams}) + '\n')
console.error('wrote fixtures/prototype/season.json; week 4:', teams.map(t => `${t.name} ${t.totals[weekStarts[3]]}`).join(', '))
