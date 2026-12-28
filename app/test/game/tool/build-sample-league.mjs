// Builds app/assets/ui/sample-league.json: one two-team league for the game
// screens. Every weather value, normal, point and projection comes from the
// repository's own scorer (public/scoring) on public/data. Nothing is invented.
// Run from app/: node test/game/tool/build-sample-league.mjs [--check]
import {readFile, writeFile} from 'node:fs/promises'
import {replay, outlook, dates, current, asOf, history} from '../../../../public/scoring/replay.js'

const output = new URL('../../../assets/ui/sample-league.json', import.meta.url)
const SLOTS = ['rain', 'rain', 'snow', 'snow', 'temperature', 'temperature', 'flex', 'bench']
const METRICS = ['rain', 'snow', 'temperature']
// Team names are the Paper boards' names. "mine" is the globe lane's bundled
// draft, in lineup order. The opponent is the sixth prefilled Fisher Hall
// roster in public/demo.js, in its own lineup order: no city is on both teams
// and the real week is close.
const TEAMS = [
  {id: 'lake-effect-mob', name: 'Lake Effect Mob', cities:
    ['New Orleans', 'Seattle', 'Buffalo', 'Denver', 'Chicago', 'Phoenix', 'San Antonio', 'Miami']},
  {id: 'dew-point-dynasty', name: 'Dew Point Dynasty', cities:
    ['Portland', 'Orlando', 'Cleveland', 'Reno', 'Kansas City', 'Sioux Falls', 'Bangor', 'Los Angeles']},
]
const DAY = 86400000
const week = current
const weekStart = dates[week - 1]
const days = Array.from({length: 7}, (_, i) => new Date(Date.parse(weekStart) + i * DAY).toISOString().slice(0, 10))
const num = (v, k = 2) => Number.isFinite(v) ? Number(v.toFixed(k)) : null
const station = name => history.stations.find(s => s.city === name)

function daily(id, metric) {
  return days.map(date => {
    const d = history.daily?.[id]?.[date]
    if (!d) return null
    if (metric === 'rain') return d.precip ?? null
    if (metric === 'snow') return d.snow ?? null
    return d.high == null || d.low == null ? null : (d.high + d.low) / 2
  })
}

function reading(name, key, at = week) {
  const r = replay(name, key, at)
  const live = at === week ? outlook(name, key, at) : null
  return {
    actual: num(r.observed), normal: num(r.normal), points: num(r.points),
    projected: num(r.projected), expected: num(live?.points),
    days: r.points == null ? 0 : r.daysReported ?? 7,
    ...(r.winner ? {winner: r.winner} : {}),
    ...(r.points == null && r.reason ? {reason: r.reason} : {}),
  }
}

function city(name, slot) {
  const s = station(name)
  if (!s) throw new Error('No station for ' + name)
  // One reading for each slot the city can fill, so a lineup change needs no
  // new numbers. Daily reports exist for the three weather metrics only.
  const readings = Object.fromEntries(METRICS.map(m => [m, {...reading(name, m), daily: daily(s.id, m)}]))
  readings.flex = reading(name, 'flex')
  return {name, state: s.state, latitude: s.lat, longitude: s.lon, slot, readings}
}

// Starters only. An unscored slot adds nothing, as in the web game.
const total = (cities, field) => num(cities.reduce((sum, c) => sum + (c.readings[c.slot]?.[field] ?? 0), 0))
const pastTotal = (team, at, field) => team.cities.slice(0, 7)
  .reduce((sum, name, i) => sum + (reading(name, SLOTS[i], at)[field] ?? 0), 0)

// public/demo.js marginError and winChance, in points instead of score cents.
function marginError() {
  const errors = []
  for (let w = 1; w < week; w++) {
    const [a, b] = TEAMS
    errors.push(pastTotal(a, w, 'points') - pastTotal(b, w, 'points')
      - pastTotal(a, w, 'projected') + pastTotal(b, w, 'projected'))
  }
  return Math.sqrt(errors.reduce((sum, e) => sum + e * e, 0) / errors.length) || 30
}
function winChance(margin, error, remaining) {
  const scale = error * Math.sqrt(3 * Math.max(1 / 7, remaining)) / Math.PI
  return Math.max(1, Math.min(99, Math.round(100 / (1 + Math.exp(-margin / scale)))))
}

const teams = TEAMS.map(t => {
  const cities = t.cities.map((name, i) => city(name, SLOTS[i]))
  return {id: t.id, name: t.name, score: total(cities, 'points'),
    projected: total(cities, 'projected'), expected: total(cities, 'expected'), cities}
})
const starters = teams.flatMap(t => t.cities.filter(c => c.slot !== 'bench'))
const daysPlayed = Math.max(...starters.map(c => c.readings[c.slot].days))
// The scoring day in progress: the most common report count among starters.
const counts = starters.map(c => c.readings[c.slot].days).filter(Boolean).sort((a, b) => a - b)
const dayOfWeek = counts[Math.floor(counts.length / 2)]
const error = marginError()
const body = JSON.stringify({
  league: {id: 'fisher-hall', name: 'Fisher Hall', mark: 'FH', week, weeks: dates.length,
    weekStart, asOf, day: dayOfWeek, live: dayOfWeek < 7},
  matchup: {home: teams[0].id, away: teams[1].id, marginError: num(error),
    winChance: winChance(teams[0].expected - teams[1].expected, error, (7 - daysPlayed) / 7),
    daysLeft: 7 - dayOfWeek},
  teams,
}, null, 1) + '\n'
const old = await readFile(output, 'utf8').catch(() => null)
if (body !== old) {
  if (process.argv.includes('--check')) throw new Error('Rebuild with node test/game/tool/build-sample-league.mjs')
  await writeFile(output, body)
  console.log('Updated the sample league')
}
