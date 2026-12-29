// The score run: scores the week in play to date, makes a week final the first time it is
// scored after it closed, and rebuilds the standings from the final weeks. A final week
// is never scored again. It writes a document only when its content changed: a second
// run writes nothing.

import {isDeepStrictEqual} from 'node:util'
import type {DocumentData, DocumentReference, Firestore} from 'firebase-admin/firestore'
import {CITY_BY_ID} from './cities.ts'
import type {Deps} from './deps.ts'
import {STARTER_POSITIONS, teamId} from './game.ts'
import {INGEST_DAYS} from './ingest.ts'
import {refs} from './model.ts'
import type {League, LeagueDoc, LineupDoc, MatchupDoc, MatchupSlot, StandingsRow} from './model.ts'
import {eachLeague, run} from './run.ts'
import {round, scoreSlot, teamTotal} from './scoring.ts'
import type {DailyReading, WeekPhase} from './scoring.ts'
import {DAY_MS, seasonEnd, weekEndDate, weekStartDate} from './time.ts'

type ReadingsByCity = Map<string, DailyReading[]>

// One query for every city's readings in a date range, shared by all leagues of a run.
export async function loadReadings(db: Firestore, fromDate: string, toDate: string): Promise<ReadingsByCity> {
  const snap = await refs(db).readings.where('date', '>=', fromDate).where('date', '<=', toDate).get()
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

// Standings count closed weeks only, and skip a game where a team has no scored starter.
export function standingsFrom(teamIds: string[], games: Pick<MatchupDoc, 'home_team_id' | 'away_team_id' | 'home_points' | 'away_points'>[]): StandingsRow[] {
  const rows = new Map(teamIds.map(team_id => [team_id, {team_id, wins: 0, losses: 0, ties: 0, points_for: 0, points_against: 0}]))
  for (const g of games) {
    if (g.home_points == null || g.away_points == null) continue
    for (const [mine, theirs, id] of [[g.home_points, g.away_points, g.home_team_id], [g.away_points, g.home_points, g.away_team_id]] as const) {
      const row = rows.get(id)!
      row[mine > theirs ? 'wins' : mine < theirs ? 'losses' : 'ties']++
      row.points_for = round(row.points_for + mine, 2)
      row.points_against = round(row.points_against + theirs, 2)
    }
  }
  return [...rows.values()].sort((a, b) => b.wins - a.wins || b.ties - a.ties || b.points_for - a.points_for || a.team_id.localeCompare(b.team_id))
}

const NOTHING = {weeks_scored: 0, documents_written: 0, documents_unchanged: 0}

export async function scoreLeague(deps: Deps, {id, data}: League, readings: ReadingsByCity, request_id: string): Promise<typeof NOTHING> {
  const r = refs(deps.db).league(id)
  const now = deps.now()
  const result = {...NOTHING, weeks_scored: data.current_week}
  const writes: {ref: DocumentReference; content: DocumentData}[] = []
  const closedGames: MatchupDoc[] = []

  // Writes only on a change, and leaves updated_at alone otherwise: the app's listeners
  // do not fire every hour.
  const writeIfChanged = (ref: DocumentReference, before: DocumentData | undefined, content: DocumentData) => {
    const {updated_at: _, ...old} = before ?? {}
    if (before && isDeepStrictEqual(old, content)) return void result.documents_unchanged++
    writes.push({ref, content: {...content, updated_at: now}})
    result.documents_written++
  }

  for (let week = 1; week <= data.current_week; week++) {
    const closed = week < data.current_week || data.status === 'complete'
    const phase: WeekPhase = closed ? 'closed' : 'in_progress'
    const weekStart = weekStartDate(data.season_start_date, week)
    const [lineups, matchups] = await Promise.all([r.lineups(week).get(), r.matchups(week).get()])
    const slotsOf = new Map(lineups.docs.map(d => [d.id, scoreTeam(d.data() as LineupDoc, weekStart, readings, phase)]))
    for (const doc of matchups.docs) {
      const before = doc.data() as MatchupDoc
      // Final is final: a report that arrives or changes after the week closed moves nothing.
      if (before.status === 'final') {
        closedGames.push(before)
        result.documents_unchanged++
        continue
      }
      const home_slots = slotsOf.get(before.home_team_id), away_slots = slotsOf.get(before.away_team_id)
      if (!home_slots || !away_slots) throw Error(`League ${id} week ${week} has no lineup for ${before.home_team_id} or ${before.away_team_id}`)
      const game = {
        ...before, status: closed ? 'final' as const : 'live' as const,
        home_points: teamTotal(home_slots), away_points: teamTotal(away_slots), home_slots, away_slots,
      }
      const {updated_at: _, ...content} = game
      writeIfChanged(doc.ref, before, content)
      if (closed) closedGames.push(game)
    }
  }

  const teamIds = Array.from({length: data.size}, (_, seat) => teamId(seat))
  const through_week = data.status === 'complete' ? data.current_week : Math.max(0, data.current_week - 1)
  writeIfChanged(r.standings, (await r.standings.get()).data(), {through_week, rows: standingsFrom(teamIds, closedGames)})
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
      deps.log.warn('score.league.skipped', {request_id, league_id: id, week: data.current_week, reason: 'the league moved to another week during the run'})
      return NOTHING
    }
  }
  deps.log.info('score.league.completed', {request_id, league_id: id, week: data.current_week, ...result})
  return result
}

// Scores the given leagues from one read of the readings they need. `failed` holds the
// ids of the leagues that could not be scored.
export async function scoreLeagues(deps: Deps, leagues: League[], request_id: string) {
  const totals = {leagues_scored: 0, leagues_failed: 0, ...NOTHING}
  if (!leagues.length) return {totals, failed: []}
  const starts = leagues.map(l => l.data.season_start_date).sort()
  const ends = leagues.map(l => weekEndDate(l.data.season_start_date, l.data.current_week)).sort()
  const readings = await loadReadings(deps.db, starts[0]!, ends.at(-1)!)
  const failed = await eachLeague(deps, 'score.league.failed', request_id, leagues, async league => {
    const result = await scoreLeague(deps, league, readings, request_id)
    if (result !== NOTHING) totals.leagues_scored++
    for (const key of Object.keys(NOTHING) as (keyof typeof NOTHING)[]) totals[key] += result[key]
  })
  totals.leagues_failed = failed.length
  return {totals, failed}
}

export function runScore(deps: Deps, request_id: string) {
  return run(deps, 'server.score.completed', request_id, async () => {
    // Week-close scores a league as it completes. If that failed, this run makes the last
    // week final, for as long as ingest still reads that week's days.
    const last = deps.now().getTime() - INGEST_DAYS * DAY_MS
    const leagues = (await refs(deps.db).leagues.where('status', 'in', ['active', 'complete']).get()).docs
      .map(doc => ({id: doc.id, data: doc.data() as LeagueDoc}))
      .filter(({data}) => data.current_week > 0 && (data.status === 'active' || last < seasonEnd(data.season_start_date, data.weeks_count).getTime()))
    return (await scoreLeagues(deps, leagues, request_id)).totals
  })
}
