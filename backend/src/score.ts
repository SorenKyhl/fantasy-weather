// The score run: recomputes every begun week of every active league from the stored
// readings and each week's lineups, then rebuilds the standings from the closed weeks.
// Nothing is carried from the last run, so it can run at any time and as often as wanted.
// It writes a document only when its content changed: a second run writes nothing.

import {isDeepStrictEqual} from 'node:util'
import type {Firestore, QueryDocumentSnapshot} from 'firebase-admin/firestore'
import {CITY_BY_ID} from './cities.ts'
import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {newErrorRef} from './ids.ts'
import {STARTER_POSITIONS} from './game.ts'
import {leagueRefs} from './leagues.ts'
import type {LeagueDoc, LineupDoc, MatchupDoc, MatchupSlot, StandingsRow} from './model.ts'
import {scoreSlot, teamTotal} from './scoring.ts'
import type {DailyReading, WeekPhase} from './scoring.ts'
import {addDays, seasonEnd, weekStartDate} from './time.ts'

type ReadingsByCity = Map<string, DailyReading[]>

// One query for every city's readings in a date range, shared by all leagues of a run.
export async function loadReadings(db: Firestore, fromDate: string, toDate: string): Promise<ReadingsByCity> {
  const snap = await db.collectionGroup('readings').where('date', '>=', fromDate).where('date', '<=', toDate).get()
  const byCity: ReadingsByCity = new Map()
  for (const doc of snap.docs) {
    const reading = doc.data() as DailyReading & {city_id: string}
    byCity.set(reading.city_id, [...(byCity.get(reading.city_id) ?? []), reading])
  }
  return byCity
}

function scoreTeam(lineup: LineupDoc, weekStart: string, readings: ReadingsByCity, phase: WeekPhase): MatchupSlot[] {
  return STARTER_POSITIONS.map(([slot, position]) => {
    const city_id = lineup.slots[slot]
    const city = CITY_BY_ID.get(city_id)
    if (!city) throw Error(`Lineup of ${lineup.team_id} week ${lineup.week} holds unknown city "${city_id}"`)
    return {slot, city_id, ...scoreSlot(city, position, weekStart, readings.get(city_id) ?? [], phase)}
  })
}

const round2 = (v: number) => Math.round(v * 100) / 100

// Standings count closed weeks only, and skip a game where a team has no scored starter.
export function standingsFrom(teamIds: string[], games: MatchupDoc[]): StandingsRow[] {
  const rows = new Map(teamIds.map(team_id => [team_id, {team_id, wins: 0, losses: 0, ties: 0, points_for: 0, points_against: 0}]))
  for (const g of games) {
    if (g.home_points == null || g.away_points == null) continue
    for (const [mine, theirs, id] of [[g.home_points, g.away_points, g.home_team_id], [g.away_points, g.home_points, g.away_team_id]] as const) {
      const row = rows.get(id)!
      row[mine > theirs ? 'wins' : mine < theirs ? 'losses' : 'ties']++
      row.points_for = round2(row.points_for + mine)
      row.points_against = round2(row.points_against + theirs)
    }
  }
  return [...rows.values()].sort((a, b) => b.wins - a.wins || b.ties - a.ties || b.points_for - a.points_for || a.team_id.localeCompare(b.team_id))
}

export interface LeagueScoreResult {
  weeks_scored: number
  documents_written: number
  documents_unchanged: number
}

export async function scoreLeague(deps: Deps, league: QueryDocumentSnapshot, readings: ReadingsByCity, request_id: string): Promise<LeagueScoreResult> {
  const data = league.data() as LeagueDoc
  const r = leagueRefs(deps.db, league.id)
  const now = deps.now()
  const result: LeagueScoreResult = {weeks_scored: data.current_week, documents_written: 0, documents_unchanged: 0}
  const writes: {ref: FirebaseFirestore.DocumentReference; content: Record<string, unknown>}[] = []
  const closedGames: MatchupDoc[] = []

  // Writes only on a change, and leaves updated_at alone otherwise.
  const writeIfChanged = (ref: FirebaseFirestore.DocumentReference, before: FirebaseFirestore.DocumentData | undefined, content: Record<string, unknown>) => {
    const {updated_at: _, ...old} = before ?? {}
    if (before && isDeepStrictEqual(old, content)) return void result.documents_unchanged++
    writes.push({ref, content: {...content, updated_at: now}})
    result.documents_written++
  }

  for (let week = 1; week <= data.current_week; week++) {
    const closed = week < data.current_week || data.status === 'complete'
    const phase: WeekPhase = closed ? 'closed' : 'in_progress'
    const weekStart = weekStartDate(data.season_start_date, week)
    const [lineups, matchups] = await Promise.all([r.week(week).collection('lineups').get(), r.week(week).collection('matchups').get()])
    const slotsOf = new Map(lineups.docs.map(d => [d.id, scoreTeam(d.data() as LineupDoc, weekStart, readings, phase)]))
    for (const doc of matchups.docs) {
      const before = doc.data() as MatchupDoc
      const home_slots = slotsOf.get(before.home_team_id), away_slots = slotsOf.get(before.away_team_id)
      if (!home_slots || !away_slots) throw Error(`League ${league.id} week ${week} has no lineup for ${before.home_team_id} or ${before.away_team_id}`)
      const content = {
        week, home_team_id: before.home_team_id, away_team_id: before.away_team_id, status: closed ? 'final' as const : 'live' as const,
        home_points: teamTotal(home_slots), away_points: teamTotal(away_slots), home_slots, away_slots,
      }
      writeIfChanged(doc.ref, before, content)
      if (closed) closedGames.push({...content, updated_at: before.updated_at})
    }
  }

  const teamIds = Array.from({length: data.size}, (_, seat) => `team-${seat + 1}`)
  const standingsRef = r.league.collection('standings').doc('current')
  const through_week = data.status === 'complete' ? data.current_week : Math.max(0, data.current_week - 1)
  writeIfChanged(standingsRef, (await standingsRef.get()).data(), {through_week, rows: standingsFrom(teamIds, closedGames)})
  if (writes.length) {
    // The scores above came from the league as this run first read it. If week-close moved
    // the league on meanwhile, they are stale: writing them would mark a final week live.
    const stale = await deps.db.runTransaction(async tx => {
      const fresh = (await tx.get(r.league)).data() as LeagueDoc
      if (fresh.current_week !== data.current_week || fresh.status !== data.status) return true
      for (const {ref, content} of writes) tx.set(ref, content)
      return false
    })
    if (stale) {
      deps.log.warn('score.league.skipped', {request_id, league_id: league.id, week: data.current_week, reason: 'the league moved to another week during the run'})
      return {weeks_scored: 0, documents_written: 0, documents_unchanged: 0}
    }
  }
  deps.log.info('score.league.completed', {request_id, league_id: league.id, week: data.current_week, ...result})
  return result
}

export async function runScore(deps: Deps, request_id: string) {
  const started = Date.now()
  const now = deps.now()
  // A complete league is scored too, while a late report for its last week can still
  // arrive. Ingest looks back 8 days, so after that nothing can change.
  const leagues = (await deps.db.collection('leagues').where('status', 'in', ['active', 'complete']).get()).docs.filter(l => {
    const d = l.data() as LeagueDoc
    return d.current_week > 0 && (d.status === 'active' || now < new Date(seasonEnd(d.season_start_date, d.weeks_count).getTime() + 8 * 86400000))
  })
  const summary = {leagues_scored: 0, leagues_failed: 0, weeks_scored: 0, documents_written: 0, documents_unchanged: 0, duration_ms: 0}
  if (leagues.length) {
    const starts = leagues.map(l => (l.data() as LeagueDoc).season_start_date).sort()
    const ends = leagues.map(l => { const d = l.data() as LeagueDoc; return addDays(weekStartDate(d.season_start_date, d.current_week), 6) }).sort()
    const readings = await loadReadings(deps.db, starts[0]!, ends.at(-1)!)
    for (const league of leagues) {
      // One league with bad data must not stop the scores of every league after it.
      try {
        const r = await scoreLeague(deps, league, readings, request_id)
        summary.leagues_scored++
        summary.weeks_scored += r.weeks_scored
        summary.documents_written += r.documents_written
        summary.documents_unchanged += r.documents_unchanged
      } catch (error) {
        summary.leagues_failed++
        deps.log.error('score.league.failed', {request_id, league_id: league.id, week: (league.data() as LeagueDoc).current_week, error_ref: newErrorRef(), error})
      }
    }
  }
  summary.duration_ms = Date.now() - started
  deps.log.info('server.score.completed', {request_id, ...summary})
  await deps.track('server.score.completed', {request_id}, summary)
  if (summary.leagues_failed) throw new AppError(500, 'score/leagues_failed', 'Something went wrong on our side.', summary)
  return summary
}
