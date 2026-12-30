// Why this matters: two people in one game must see one projection and one win chance,
// and the numbers must be the ones the web prototype showed. These tests feed the
// prototype's own inputs to the port and require its outputs for every city, position
// and week of the sample season.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {CITIES} from '../../src/cities.ts'
import {DEFAULT_MARGIN_ERROR, expectedPoints, marginError, projectedPoints, winChance} from '../../src/projection.ts'
import {POSITIONS} from '../../src/scoring.ts'
import type {DailyReading, SlotPosition} from '../../src/scoring.ts'

const read = (name: string) => JSON.parse(readFileSync(new URL(`../../fixtures/prototype/${name}`, import.meta.url), 'utf8'))
const season: {week_starts: string[]; daily_readings: Record<string, DailyReading[]>} = read('season.json')
const want: Record<string, Record<string, Record<SlotPosition, {projected: number | null; expected: number | null}>>> = read('projection.json')
const ALL = [...POSITIONS, 'flex'] as SlotPosition[]

test('every city, position and week is projected as in the prototype', () => {
  let compared = 0
  for (const weekStart of season.week_starts) for (const city of CITIES) for (const position of ALL) {
    const projected = want[weekStart]![city.city_id]![position].projected
    assert.equal(projectedPoints(city, position, weekStart), projected, `${city.name} ${position} ${weekStart}`)
    if (projected != null) compared++
  }
  assert.ok(compared > 700, `only ${compared} projections were compared`)
})

test('the week in play is expected to end as in the prototype', () => {
  // Week 4 of the sample is on its sixth day: the reports so far, finished three times
  // with the weather of the three years before.
  const weekStart = season.week_starts[3]!
  let moved = 0
  for (const city of CITIES) for (const position of ALL) {
    const {expected, projected} = want[weekStart]![city.city_id]![position]
    assert.equal(expectedPoints(city, position, weekStart, season.daily_readings[city.city_id] ?? [], 'in_progress'), expected, `${city.name} ${position}`)
    if (expected !== projected) moved++
  }
  assert.ok(moved > 150, `only ${moved} expectations differ from their projection: the reports are not being used`)
})

test('a week with no report yet is expected to end at its projection', () => {
  const weekStart = season.week_starts[3]!
  for (const city of CITIES.slice(0, 12)) for (const position of ALL) {
    assert.equal(expectedPoints(city, position, weekStart, [], 'in_progress'), projectedPoints(city, position, weekStart), `${city.name} ${position}`)
  }
})

test('the win chance is even at no margin, favours the leader, and hardens as the week runs out', () => {
  assert.equal(winChance(0, 30, 1), 50)
  assert.equal(winChance(10, 30, 1) + winChance(-10, 30, 1), 100)
  assert.ok(winChance(10, 30, 1) > 50)
  assert.ok(winChance(10, 30, 1 / 7) > winChance(10, 30, 1))
  // Never certain while a week is open: the app shows 1 to 99.
  assert.deepEqual([winChance(500, 30, 0), winChance(-500, 30, 0)], [99, 1])
})

test('a league measures its own projection error from its final games', () => {
  const game = (home: number, away: number, homeProjected: number | null, awayProjected: number) =>
    ({home_points: home, away_points: away, home_projected_points: homeProjected, away_projected_points: awayProjected})
  // Margins 10 and -6 against projected margins 4 and 2: errors 6 and -8.
  assert.equal(marginError([game(100, 90, 94, 90), game(80, 86, 92, 90)]), 7.07)
  // A new league, and a game without a projection, fall back to the default.
  assert.equal(marginError([]), DEFAULT_MARGIN_ERROR)
  assert.equal(marginError([game(100, 90, null, 90)]), DEFAULT_MARGIN_ERROR)
})
