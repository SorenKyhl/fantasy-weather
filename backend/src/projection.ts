// What a city is projected to score, ported from the prototype (public/scoring/replay.js,
// expected.js and winChance in public/demo.js). The server computes these so that both
// people of a game see one number. Pure, like scoring.ts: spec/unit/projection.spec.ts
// holds it to the prototype's numbers.
//
// - Projected: the mean of the city's points in the same week of the three years before.
//   It depends only on the city, the position and the date, so it never changes.
// - Expected: for a week in play. Each of the three years finishes this week once: the
//   weather reported so far, plus that year's weather for the days not reported yet.
//   With no report it is the projection; with seven days it is the score.
// Neither is a weather forecast.

import {readFileSync} from 'node:fs'
import {POSITIONS, normalFor, round, scoreAmount, scorePosition} from './scoring.ts'
import type {CityScoringData, DailyReading, Position, PositionScore, SlotPosition, WeekPhase} from './scoring.ts'
import {DAY_MS, addDays} from './time.ts'

// Weekly amounts per city for the last five years, from scripts/build-cities.mjs.
const PRIOR: {first_week_start: string; cities: Record<string, Record<Position, (number | null)[]>>} =
  JSON.parse(readFileSync(new URL('../data/prior-weeks.json', import.meta.url), 'utf8'))

const WEEK = 7
// 52, 104 and 156 weeks earlier: the same weekday and the same time of year.
const priorDates = (weekStart: string) => [1, 2, 3].map(years => addDays(weekStart, -364 * years))
const positionsOf = (position: SlotPosition): readonly Position[] => (position === 'flex' ? POSITIONS : [position])
// Flex counts the best category. A tie keeps the first in rain, snow, temperature order.
const bestPoints = (scores: PositionScore[]) => scores.map(s => s.points).filter(p => p != null).sort((a, b) => b - a)[0]
const mean = (points: (number | undefined)[]) => {
  const have = points.filter(p => p != null)
  return have.length ? round(have.reduce((a, b) => a + b, 0) / have.length, 2) : null
}

// How the city scored in a week of an earlier year. No points when the table has no
// amount for that week.
function priorScore(city: CityScoringData, position: Position, weekStart: string): PositionScore {
  const index = (Date.parse(weekStart) - Date.parse(PRIOR.first_week_start)) / (WEEK * DAY_MS)
  return scoreAmount(city, position, weekStart, PRIOR.cities[city.city_id]?.[position][index] ?? null, 'closed', WEEK)
}

export function projectedPoints(city: CityScoringData, position: SlotPosition, weekStart: string): number | null {
  return mean(priorDates(weekStart).map(prior => bestPoints(positionsOf(position).map(p => priorScore(city, p, prior)))))
}

export function expectedPoints(city: CityScoringData, position: SlotPosition, weekStart: string, readings: DailyReading[], phase: WeekPhase): number | null {
  const now = positionsOf(position).map(p => scorePosition(city, p, weekStart, readings, phase))
  const finish = (r: PositionScore, prior: string): PositionScore => {
    const days = r.points == null ? 0 : r.status === 'live' ? r.days_reported : WEEK
    if (days >= WEEK) return r
    const past = priorScore(city, r.position, prior)
    if (past.points == null || !days) return past
    const left = (WEEK - days) / WEEK
    // Rain and snow add up. Temperature is a weekly mean, so the days are averaged as
    // departures from each week's own normal: a cold start and a mild finish offset.
    const normal = normalFor(city, r.position, weekStart)!
    const observed = r.position === 'temperature'
      ? normal + (1 - left) * (r.observed! - normal) + left * (past.observed! - normalFor(city, r.position, prior)!)
      : r.observed! + left * past.observed!
    return scoreAmount(city, r.position, weekStart, observed, phase, days)
  }
  return mean(priorDates(weekStart).map(prior => bestPoints(now.map(r => finish(r, prior)))))
}

// Until a league has final games to measure its own projection error.
export const DEFAULT_MARGIN_ERROR = 30

// How far the projected margins of final games were from the real ones (root mean square).
export function marginError(games: {home_points: number | null; away_points: number | null; home_projected_points: number | null; away_projected_points: number | null}[]): number {
  const errors = games.flatMap(g => {
    const error = g.home_points! - g.away_points! - g.home_projected_points! + g.away_projected_points!
    return [g.home_points, g.away_points, g.home_projected_points, g.away_projected_points].every(v => v != null) ? [error] : []
  })
  return round(Math.sqrt(errors.reduce((sum, e) => sum + e * e, 0) / errors.length), 2) || DEFAULT_MARGIN_ERROR
}

// The chance in percent (1 to 99) that the team ahead by `margin` expected points wins:
// a logistic curve whose width shrinks as the week runs out. `remaining` is the share of
// the week not yet reported, 1 before it starts.
export function winChance(margin: number, error: number, remaining: number): number {
  const scale = error * Math.sqrt(3 * Math.max(1 / WEEK, remaining)) / Math.PI
  return Math.max(1, Math.min(99, Math.round(100 / (1 + Math.exp(-margin / scale)))))
}
