#!/usr/bin/env node
// Writes fixtures/prototype/projection.json: the projection and the expected final points
// that the prototype (public/scoring, read only) gives for every city, position and week
// of the sample season. spec/unit/projection.spec.ts requires the same numbers from
// src/projection.ts, fed with the inputs in fixtures/prototype/season.json.
//
//   node scripts/build-projection-expectations.mjs      (run from backend/)
import {readFileSync, writeFileSync} from 'node:fs'
import {createScorer, loadHistory} from '../../public/scoring/index.js'
import {expectedFinal} from '../../public/scoring/expected.js'

const cities = JSON.parse(readFileSync(new URL('../data/cities.json', import.meta.url), 'utf8'))
const season = JSON.parse(readFileSync(new URL('../fixtures/prototype/season.json', import.meta.url), 'utf8'))
const history = await loadHistory()
// The expected points of the week in play depend on the day. They must be built from the
// same day as the readings in season.json.
if (history.today !== season.as_of) throw Error(`The prototype's data is of ${history.today}, season.json is of ${season.as_of}. Rebuild both from one state of the prototype.`)
const scorer = createScorer(history)
const KEYS = ['rain', 'snow', 'temperature', 'flex']
// replay.js: the same week 52, 104 and 156 weeks earlier.
const priorDates = date => [1, 2, 3].map(y => new Date(Date.parse(date) - y * 364 * 86400000).toISOString().slice(0, 10))
const mean = a => a.reduce((x, y) => x + y, 0) / a.length

const out = {}
for (const w of season.week_starts) {
  out[w] = Object.fromEntries(cities.map(c => [c.city_id, Object.fromEntries(KEYS.map(k => {
    const prior = priorDates(w).map(d => scorer.score(c.name, k, d)).filter(r => Number.isFinite(r.points))
    return [k, {
      projected: prior.length ? Math.round(mean(prior.map(r => r.points)) * 100) / 100 : null,
      expected: expectedFinal(scorer, c.name, k, w, priorDates(w)).points,
    }]
  }))]))
}
writeFileSync(new URL('../fixtures/prototype/projection.json', import.meta.url), JSON.stringify(out) + '\n')
console.error('wrote fixtures/prototype/projection.json')
