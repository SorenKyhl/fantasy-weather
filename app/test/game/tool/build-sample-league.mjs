// Builds app/assets/ui/sample-league.json: one eight-team league for the game
// screens. Every weather value, normal, point, projection and forecast comes
// from the repository's own scorer (public/scoring, public/forecast-points.js)
// on public/data. Nothing is invented. Team names are the design's names.
// Run from app/: node test/game/tool/build-sample-league.mjs [--check]
import {readFile, writeFile} from 'node:fs/promises'
import {createScorer, loadHistory, mondayOf} from '../../../../public/scoring/index.js'
import {mergeLive} from '../../../../public/scoring/live.js'
import {expectedFinal} from '../../../../public/scoring/expected.js'
import {forecastPoints} from '../../../../public/forecast-points.js'
import {catalog} from '../../../../public/cities.js'

// This file is under a folder named test, so `npm test` at the repository
// root finds it. It is a tool, not a test: under the test runner it does
// nothing.
if (process.env.NODE_TEST_CONTEXT) process.exit(0)

const data = name => new URL('../../../../public/data/' + name, import.meta.url)
const json = async name => JSON.parse(await readFile(data(name), 'utf8'))
const output = new URL('../../../assets/ui/sample-league.json', import.meta.url)
const SLOTS = ['rain', 'rain', 'snow', 'snow', 'temperature', 'temperature', 'flex', 'bench']
const METRICS = ['rain', 'snow', 'temperature']
const DAY = 86400000
const plus = (date, n) => new Date(Date.parse(date) + n * DAY).toISOString().slice(0, 10)
const num = (v, k = 2) => Number.isFinite(v) ? Number(v.toFixed(k)) : null

// The season of public/scoring/replay.js: seven weeks from November 30. The
// week is the one the bundled reports end in, so a rebuild on a later day
// gives the same file.
const SEASON_START = '2026-11-30', WEEKS = 7
const dates = Array.from({length: WEEKS}, (_, i) => plus(SEASON_START, 7 * i))
const archive = await loadHistory(undefined, {live: false})
const reports = await json('weather-live.json')
const full = mergeLive(archive, reports)
const asOf = full.today
const weekStart = mondayOf(asOf)
const week = dates.indexOf(weekStart) + 1
if (week < 1) throw new Error('The bundled reports end outside the season')

// "mine" is the globe lane's bundled draft, in lineup order. The others are
// the prefilled Fisher Hall rosters of public/demo.js. Two of them lost
// cities to "mine" and take the rest of the demo's first roster, so no city
// is on two teams and the demo's eight free cities stay free. The order is
// the demo's schedule order: team 0 meets team 4 in week 4.
const TEAMS = [
  ['lake-effect-mob', 'Lake Effect Mob', 'New Orleans, Seattle, Buffalo, Denver, Chicago, Phoenix, San Antonio, Miami'],
  ['squall-line', 'Squall Line', 'Boston, Mobile, Minneapolis, Charlotte, Fargo, Anchorage, Rochester, Las Vegas'],
  ['heat-dome', 'Heat Dome', 'San Francisco, Honolulu, Detroit, Austin, Nashville, Juneau, Duluth, Boise'],
  ['cold-front-crew', 'Cold Front Crew', 'Houston, Charleston, Billings, Atlanta, Spokane, Indianapolis, Madison, Omaha'],
  ['dew-point-dynasty', 'Dew Point Dynasty', 'Portland, Orlando, Cleveland, Reno, Kansas City, Sioux Falls, Bangor, Los Angeles'],
  ['jet-streamers', 'Jet Streamers', 'Raleigh, Burlington, Milwaukee, Dallas, El Paso, Columbus, Des Moines, Tampa'],
  ['polar-vortex', 'Polar Vortex', 'Jacksonville, Sacramento, Salt Lake City, Memphis, Tucson, Fairbanks, Erie, Pittsburgh'],
  ['fog-machine', 'Fog Machine', 'Washington, Savannah, Syracuse, Oklahoma City, Albuquerque, Caribou, Richmond, New York'],
].map(([id, name, cities]) => ({id, name, cities: cities.split(', ')}))
const owner = new Map(TEAMS.flatMap(t => t.cities.map(c => [c, t.name])))
if (owner.size !== 64) throw new Error('A city is on two teams')
for (const name of owner.keys()) if (!catalog.some(c => c.name === name)) throw new Error('No city ' + name)
// public/demo.js games(): hold team zero and rotate the other seven.
function games(w) {
  const ring = [0, ...Array.from({length: 7}, (_, i) => 1 + (i + 8 - w) % 7)]
  return ring.slice(0, 4).map((team, i) => [team, ring[7 - i]])
}

const priorDates = date => [1, 2, 3].map(y => plus(date, -364 * y))
// public/scoring/replay.js replay() and outlook(), for any scorer.
function reading(scorer, name, key, date, live) {
  const r = scorer.score(name, key, date)
  const prior = priorDates(date).map(d => scorer.score(name, key, d).points).filter(Number.isFinite)
  const projected = prior.length ? prior.reduce((a, b) => a + b, 0) / prior.length : null
  const expected = live ? expectedFinal(scorer, name, key, date, priorDates(date))?.points : null
  return {
    actual: num(r.observed), normal: num(r.normal), points: num(r.points),
    projected: num(projected), expected: num(expected),
    days: r.points == null ? 0 : r.daysReported ?? 7,
    ...(r.winner ? {winner: r.winner} : {}),
    ...(r.points == null && r.reason ? {reason: r.reason} : {}),
  }
}

// The league as it stood when the reports ended on [through], in week [w]:
// the week in play by default, or a week that ended.
function state(through, w = week) {
  const start = dates[w - 1], past = w < week
  const days = Array.from({length: 7}, (_, i) => plus(start, i))
  const history = through === asOf ? full : mergeLive(archive, {
    ...reports,
    dates: reports.dates.filter(d => d <= through),
    stations: Object.fromEntries(Object.entries(reports.stations).map(([id, byDate]) =>
      [id, Object.fromEntries(Object.entries(byDate).filter(([d]) => d <= through))])),
  })
  const scorer = createScorer(history)
  const station = name => scorer.stations.find(s => s.city === name)
  const daily = (id, metric) => days.map(date => {
    const d = history.daily?.[id]?.[date]
    if (!d || date > through) return null
    if (metric === 'rain') return d.precip ?? null
    if (metric === 'snow') return d.snow ?? null
    return d.high == null || d.low == null ? null : (d.high + d.low) / 2
  })
  function city(name, slot) {
    const s = station(name)
    if (!s) throw new Error('No station for ' + name)
    // One reading for each slot the city can fill. Daily reports exist for
    // the three weather metrics only.
    const readings = Object.fromEntries(METRICS.map(m =>
      [m, {...reading(scorer, name, m, start, !past), daily: daily(s.id, m)}]))
    readings.flex = reading(scorer, name, 'flex', start, !past)
    return {name, state: s.state, latitude: s.lat, longitude: s.lon, slot, readings}
  }
  // Starters only. An unscored slot adds nothing, as in the web game.
  const total = (team, date, field) => team.cities.slice(0, 7)
    .reduce((sum, name, i) => sum + (reading(scorer, name, SLOTS[i], date, false)[field] ?? 0), 0)
  // public/demo.js marginError, in points.
  const errors = []
  const pair = games(w).find(g => g.includes(0))
  for (let v = 1; v < w; v++) {
    const [a, b] = pair.map(i => TEAMS[i]), d = dates[v - 1]
    errors.push(total(a, d, 'points') - total(b, d, 'points') - total(a, d, 'projected') + total(b, d, 'projected'))
  }
  const error = Math.sqrt(errors.reduce((sum, e) => sum + e * e, 0) / errors.length) || 30
  const teams = pair.map(i => ({id: TEAMS[i].id, name: TEAMS[i].name,
    cities: TEAMS[i].cities.map((name, at) => city(name, SLOTS[at]))}))
  const starters = teams.flatMap(t => t.cities.filter(c => c.slot !== 'bench'))
  // The scoring day in progress: the most common report count among starters.
  const counts = starters.map(c => c.readings[c.slot].days).filter(Boolean).sort((a, b) => a - b)
  const day = past ? 7 : counts[Math.floor(counts.length / 2)] ?? 0
  return {
    week: w, asOf: past ? plus(start, 6) : through, day, live: day < 7, daysLeft: 7 - day,
    marginError: num(error), teams,
    // The week's other games, to date.
    games: games(w).filter(g => !g.includes(0)).map(g => g.map(i =>
      ({name: TEAMS[i].name, score: num(total(TEAMS[i], start, 'points'), 1)}))),
    scorer,
  }
}

const states = {monday: state(plus(weekStart, -1)), midweek: state(plus(weekStart, 2)), sunday: state(asOf)}
// The weeks that ended, each with its own opponent.
for (let w = 1; w < week; w++) states['week' + w] = state(asOf, w)
const scorer = states.sunday.scorer
for (const s of Object.values(states)) delete s.scorer
const final = (team, w) => team.cities.slice(0, 7)
  .reduce((sum, name, i) => sum + (scorer.score(name, SLOTS[i], dates[w - 1]).points ?? 0), 0)

// Weeks that ended count in the table, as in public/demo.js standings().
const table = TEAMS.map(t => ({id: t.id, name: t.name, won: 0, lost: 0, tied: 0, points: 0}))
for (let w = 1; w < week; w++) for (const [a, b] of games(w)) for (const [i, j] of [[a, b], [b, a]]) {
  const diff = final(TEAMS[i], w) - final(TEAMS[j], w)
  table[i][diff > 0 ? 'won' : diff < 0 ? 'lost' : 'tied']++
  table[i].points += final(TEAMS[i], w)
}
table.sort((a, b) => b.won - a.won || b.tied - a.tied || b.points - a.points)
for (const row of table) row.points = num(row.points, 1)

// Week 1 has no week before it.
const last = week - 1
const lastWeek = last < 1 ? null : (() => {
const rival = TEAMS[games(last).find(g => g.includes(0)).find(i => i !== 0)]
const best = TEAMS[0].cities.slice(0, 7)
  .map((name, i) => ({city: name, points: num(scorer.score(name, SLOTS[i], dates[last - 1]).points, 1)}))
  .sort((a, b) => (b.points ?? -1) - (a.points ?? -1))[0]
return {week: last, opponent: rival.name, score: num(final(TEAMS[0], last), 1),
  against: num(final(rival, last), 1), best, place: table.findIndex(r => r.id === TEAMS[0].id) + 1}
})()

// One line for each week that ended: the manager's game.
const results = Array.from({length: week - 1}, (_, i) => {
  const w = i + 1, other = TEAMS[games(w).find(g => g.includes(0)).find(t => t !== 0)]
  return {week: w, opponent: other.name, score: num(final(TEAMS[0], w), 1), against: num(final(other, w), 1)}
})

// Next week from the bundled forecast: the points each city would score in
// each weather type if the forecast came true, and each day's share.
const snapshot = await json('weather-forecast.json')
const forecast = forecastPoints(snapshot, full, {}, Date.parse(snapshot.fetchedAt))
function ahead(name) {
  // The week after the sample's own, wherever the snapshot has it.
  const next = forecast.city(name)?.find(week => week.start === plus(weekStart, 7))
  if (!next || next.start !== plus(weekStart, 7)) throw new Error('No forecast for ' + name)
  return Object.fromEntries(next.scores.map((s, i) => [METRICS[i], s.points == null ? null : {
    points: num(s.points, 1),
    days: Object.values(s.days).map(d => num(d.points, 1)),
    // Temperature only: each day's distance from normal, in °F.
    ...(METRICS[i] === 'temperature' ? {swing: Object.values(s.days).map(d => num(d.amount, 1))} : {}),
  }]))
}
// What a city usually scores in its best weather type: the same weeks of the
// season in the three years before.
function usual(name) {
  return METRICS.map(kind => {
    const all = dates.flatMap(d => priorDates(d).map(p => scorer.score(name, kind, p).points)).filter(Number.isFinite)
    return {kind, points: all.length ? num(all.reduce((a, b) => a + b, 0) / all.length, 1) : null}
  }).sort((a, b) => (b.points ?? -1) - (a.points ?? -1))[0]
}
const cities = catalog.map(({name, state}) => ({name, state, owner: owner.get(name) ?? null,
  usual: usual(name), next: ahead(name)}))

const body = JSON.stringify({
  league: {id: 'fisher-hall', name: 'Fisher Hall', mark: 'FH', week, weeks: WEEKS, weekStart,
    you: TEAMS[0].id, deadline: plus(weekStart, 7) + 'T12:00', forecastLevels: forecast.levels,
    // The scorer's own rates: points for every `per` inches or °F from normal.
    rates: Object.fromEntries(METRICS.map(m => [m, scorer.config.fixed[m]]))},
  states, table, lastWeek, results, cities,
}, null, 1) + '\n'
const old = await readFile(output, 'utf8').catch(() => null)
if (body !== old) {
  if (process.argv.includes('--check')) throw new Error('Rebuild with node test/game/tool/build-sample-league.mjs')
  await writeFile(output, body)
  console.log('Updated the sample league')
}
