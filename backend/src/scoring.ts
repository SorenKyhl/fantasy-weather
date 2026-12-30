// Scoring, ported from the prototype's public/scoring (index.js, methods.js, live.js)
// with its default rules: fixed points per tenth, one snow slot, a dry week scores zero.
// Pure: the same city, week and readings always give the same result, so a score run
// can be repeated at any time. spec/unit/scoring.spec.ts holds it to the prototype's numbers.

import {addDays, isoWeek} from './time.ts'

export type Position = 'rain' | 'snow' | 'temperature'
export type SlotPosition = Position | 'flex'
export const POSITIONS: readonly Position[] = ['rain', 'snow', 'temperature']

// One day's NWS climate report for a city. null = the report did not give the value.
export interface DailyReading {
  date: string
  high_f: number | null
  low_f: number | null
  precip_in: number | null
  snow_in: number | null
}

export interface CityScoringData {
  city_id: string
  eligible: Record<Position, boolean>
  ineligible_reason: Partial<Record<Position, string>>
  // Index = ISO week - 1. null = too little history for that time of year.
  normals: {rain_in: (number | null)[]; snow_in: (number | null)[]; temperature_f: (number | null)[]}
}

// in_progress: scored week to date. closed: the league
// has moved on, and only a complete set of reports scores.
export type WeekPhase = 'in_progress' | 'closed'
export type ScoreStatus = 'pending' | 'live' | 'final'

export interface PositionScore {
  position: Position
  status: ScoreStatus
  points: number | null
  // The week's amount in weather units: inches, or the mean temperature in °F.
  observed: number | null
  // What the points count: inches, or °F away from normal (never negative).
  value: number | null
  normal: number | null
  // Temperature only: observed minus normal, to one decimal.
  signed_deviation_f: number | null
  days_reported: number
  reason: string | null
}

export type SlotScore = Omit<PositionScore, 'position'> & {position: SlotPosition; winner: Position | null}

// `points` for every `per` units, the same for every city (config.fixed in the prototype).
export const RATES: Record<Position, {points: number; per: number}> = {
  rain: {points: 1, per: 0.1},
  snow: {points: 0.5, per: 0.1},
  temperature: {points: 0.2, per: 0.1},
}

// Days a closed week needs. A missing report is never treated as a dry day; the mean
// temperature tolerates one missing day (FIELDS in the prototype's live.js).
const DAYS_NEEDED: Record<Position, number> = {rain: 7, snow: 7, temperature: 6}
const NORMALS_KEY = {rain: 'rain_in', snow: 'snow_in', temperature: 'temperature_f'} as const

export const round = (v: number, decimals: number) => Math.round(v * 10 ** decimals) / 10 ** decimals

function dailyValue(position: Position, r: DailyReading): number | null {
  if (position === 'rain') return r.precip_in
  if (position === 'snow') return r.snow_in
  return r.high_f == null || r.low_f == null ? null : (r.high_f + r.low_f) / 2
}

// The week's amount from its daily reports, rounded as the prototype rounds it.
export function weekAmount(position: Position, weekReadings: DailyReading[], phase: WeekPhase): {observed: number | null; days_reported: number} {
  const values = weekReadings.map(r => dailyValue(position, r)).filter(v => v != null)
  const days_reported = values.length
  if (!days_reported || (phase === 'closed' && days_reported < DAYS_NEEDED[position])) return {observed: null, days_reported}
  const sum = values.reduce((a, b) => a + b, 0)
  if (position === 'temperature') return {observed: round(sum / days_reported, 1), days_reported}
  return {observed: round(sum, position === 'snow' ? 1 : 2), days_reported}
}

// The city's normal for that time of year, at full precision. null = too little history.
export function normalFor(city: CityScoringData, position: Position, weekStartDate: string): number | null {
  return city.normals[NORMALS_KEY[position]][isoWeek(weekStartDate) - 1] ?? null
}

// Points for an amount that is already a weekly total or mean (score() in the prototype).
export function scoreAmount(city: CityScoringData, position: Position, weekStartDate: string, observed: number | null, phase: WeekPhase, days_reported: number): PositionScore {
  const status: ScoreStatus = observed == null ? 'pending' : phase === 'closed' ? 'final' : 'live'
  const none = (reason: string): PositionScore => ({
    position, status, points: null, observed: null, value: null, normal: null, signed_deviation_f: null, days_reported, reason,
  })
  if (!city.eligible[position]) return none(city.ineligible_reason[position] ?? 'Not eligible')
  if (observed == null) return none(phase === 'closed' ? 'No complete report this week' : 'Waiting for reports')
  const normal = normalFor(city, position, weekStartDate)
  if (normal == null) return none('Not enough history for this time of year')
  const value = position === 'temperature' ? Math.abs(observed - normal) : observed
  const rate = RATES[position]
  return {
    position, status, observed, value,
    points: round(Math.round(value / rate.per) * rate.points, 2), // whole tenths, as reported
    normal: round(normal, 2),
    signed_deviation_f: position === 'temperature' ? round(observed - normal, 1) : null,
    days_reported, reason: null,
  }
}

export function scorePosition(city: CityScoringData, position: Position, weekStartDate: string, readings: DailyReading[], phase: WeekPhase): PositionScore {
  const lastDate = addDays(weekStartDate, 6)
  const inWeek = readings.filter(r => r.date >= weekStartDate && r.date <= lastDate)
  const {observed, days_reported} = weekAmount(position, inWeek, phase)
  return scoreAmount(city, position, weekStartDate, observed, phase, days_reported)
}

// Flex takes the best of the three categories, once. A tie keeps the first in
// rain, snow, temperature order.
export function bestOf(scores: PositionScore[]): SlotScore {
  const best = scores.filter(s => s.points != null).sort((a, b) => b.points! - a.points!)[0]
  if (best) return {...best, position: 'flex', winner: best.position}
  const first = scores[0]!
  return {
    ...first, position: 'flex', winner: null, points: null, observed: null, value: null, normal: null, signed_deviation_f: null,
    reason: 'No eligible category with a complete report',
  }
}

export function scoreSlot(city: CityScoringData, position: SlotPosition, weekStartDate: string, readings: DailyReading[], phase: WeekPhase): SlotScore {
  if (position === 'flex') return bestOf(POSITIONS.map(p => scorePosition(city, p, weekStartDate, readings, phase)))
  return {...scorePosition(city, position, weekStartDate, readings, phase), winner: null}
}

// A team's week: the sum of its starters that have points. null when none has.
export function teamTotal(starters: {points: number | null}[]): number | null {
  const scored = starters.map(s => s.points).filter(p => p != null)
  return scored.length ? round(scored.reduce((a, b) => a + b, 0), 2) : null
}
