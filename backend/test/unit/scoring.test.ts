// Why this matters: the game's numbers were tuned and shown to people in the web
// prototype. If the backend scored a week differently, standings would change when the
// app moves from sample data to the API. These tests feed the prototype's own inputs to
// the port and require its outputs, for every city, position and week of the sample season.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {CITIES, CITY_BY_ID} from '../../src/cities.ts'
import {POSITIONS, bestOf, scoreAmount, scoreSlot, teamTotal} from '../../src/scoring.ts'
import type {DailyReading, Position, SlotPosition, SlotScore, WeekPhase} from '../../src/scoring.ts'

interface Expected {points: number | null; observed: number | null; value: number | null; status: string; winner: Position | null; days_reported: number | null; reason: string | null}
const season: {
  as_of: string
  week_starts: string[]
  archive_weeks: Record<string, Record<string, Record<Position, number | null>>>
  daily_readings: Record<string, DailyReading[]>
  scores: Record<string, Record<string, Record<SlotPosition, Expected>>>
  teams: {name: string; city_ids: string[]; totals: Record<string, number>}[]
} = JSON.parse(readFileSync(new URL('../../fixtures/prototype/season.json', import.meta.url), 'utf8'))

const SLOTS: SlotPosition[] = ['rain', 'rain', 'snow', 'snow', 'temperature', 'temperature', 'flex']
const week4 = season.week_starts[3]!

// The prototype scores its newest week to date and needs complete reports before that.
const phaseOf = (weekStart: string): WeekPhase => (weekStart === week4 ? 'in_progress' : 'closed')

function score(cityId: string, position: SlotPosition, weekStart: string): SlotScore {
  const city = CITY_BY_ID.get(cityId)!
  const archived = season.archive_weeks[weekStart]?.[cityId]
  if (!archived) return scoreSlot(city, position, weekStart, season.daily_readings[cityId] ?? [], phaseOf(weekStart))
  // Weeks 1 and 2: the prototype reads weekly amounts from NOAA's archive, so the port
  // gets the same weekly amounts.
  const one = (p: Position) => scoreAmount(city, p, weekStart, archived[p], 'closed', 7)
  return position === 'flex' ? bestOf(POSITIONS.map(one)) : {...one(position), winner: null}
}

test('every city, position and week of the sample season scores as in the prototype', () => {
  let compared = 0
  for (const weekStart of season.week_starts) {
    for (const city of CITIES) {
      for (const position of [...POSITIONS, 'flex'] as SlotPosition[]) {
        const want = season.scores[weekStart]![city.city_id]![position]
        const got = score(city.city_id, position, weekStart)
        const where = `${city.name} ${position} ${weekStart}`
        assert.equal(got.points, want.points, `points: ${where}`)
        assert.equal(got.winner, want.winner, `flex winner: ${where}`)
        if (want.points != null) {
          assert.equal(got.observed, want.observed, `observed: ${where}`)
          assert.ok(Math.abs(got.value! - want.value!) < 1e-9, `value: ${where}`)
          compared++
        }
        // A week in progress must say so: the app labels live numbers as not final.
        if (want.status === 'live') assert.equal(got.status, 'live', `status: ${where}`)
        if (want.status === 'live' && position !== 'flex' && want.points != null) assert.equal(got.days_reported, want.days_reported, `days: ${where}`)
      }
    }
  }
  assert.ok(compared > 700, `only ${compared} scored results were compared`)
})

test('every team total of the sample season matches the prototype', () => {
  for (const team of season.teams) {
    for (const weekStart of season.week_starts) {
      const total = teamTotal(SLOTS.map((position, i) => score(team.city_ids[i]!, position, weekStart)))
      assert.equal(total, team.totals[weekStart], `${team.name} ${weekStart}`)
    }
  }
})

test('week 4 is Lake Effect Mob 106.9 against Dew Point Dynasty 104.6, as the app shows', () => {
  const total = (name: string) => {
    const team = season.teams.find(t => t.name === name)!
    return teamTotal(SLOTS.map((position, i) => score(team.city_ids[i]!, position, week4)))
  }
  assert.equal(total('Lake Effect Mob'), 106.9)
  assert.equal(total('Dew Point Dynasty'), 104.6)
})

test('a closed week with a missing report does not score: a missing day is never a dry day', () => {
  const buffalo = CITY_BY_ID.get('buffalo')!
  const days = season.daily_readings['buffalo']!.filter(r => r.date >= '2026-12-14' && r.date <= '2026-12-20')
  assert.equal(days.length, 7)
  assert.notEqual(scoreSlot(buffalo, 'snow', '2026-12-14', days, 'closed').points, null)
  const missingOne = scoreSlot(buffalo, 'snow', '2026-12-14', days.slice(1), 'closed')
  assert.equal(missingOne.points, null)
  assert.equal(missingOne.status, 'pending')
  assert.equal(missingOne.reason, 'No complete report this week')
  // The same six days score while the week is still being played.
  assert.equal(scoreSlot(buffalo, 'snow', '2026-12-14', days.slice(1), 'in_progress').status, 'live')
})

test('a city that cannot start at snow gets no snow points and says why', () => {
  const miami = CITY_BY_ID.get('miami')!
  const got = scoreSlot(miami, 'snow', week4, season.daily_readings['miami']!, 'in_progress')
  assert.equal(got.points, null)
  assert.match(got.reason!, /Miami/)
})

test('a week that has not begun has no points', () => {
  const got = scoreSlot(CITY_BY_ID.get('buffalo')!, 'flex', '2027-01-04', [], 'upcoming')
  assert.deepEqual([got.points, got.status, got.reason], [null, 'upcoming', 'Not played yet'])
})
