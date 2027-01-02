// The score run: scores the week in play to date, makes a week final the first time it is
// scored after it closed, projects next week from its lineups as they stand, and rebuilds
// the standings from the final weeks. A final week
// is never scored again. It writes a document only when its content changed: a second
// run writes nothing.

import {isDeepStrictEqual} from 'node:util'
import type {DocumentData, DocumentReference, Firestore} from 'firebase-admin/firestore'
import {CITY_BY_ID} from './cities.ts'
import type {Deps} from './deps.ts'
import {STARTER_POSITIONS, teamId} from './game.ts'
import {INGEST_DAYS} from './ingest.ts'
import {refs} from './model.ts'
import type {BenchSlot, League, LeagueDoc, LineupDoc, MatchupDoc, MatchupSlot, StandingsRow} from './model.ts'
import {recordProblem} from './problems.ts'
import {eachLeague, run} from './run.ts'
import {DEFAULT_MARGIN_ERROR, expectedPoints, marginError, projectedPoints, winChance} from './projection.ts'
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

type GameStatus = MatchupDoc['status']

function scoreTeam(lineup: LineupDoc, weekStart: string, readings: ReadingsByCity, status: GameStatus): MatchupSlot[] {
  const phase: WeekPhase = status === 'final' ? 'closed' : 'in_progress'
  return STARTER_POSITIONS.map(([slot, position]) => {
    const city_id = lineup.slots[slot]
    const city = CITY_BY_ID.get(city_id)
    if (!city) throw Error(`Lineup of ${lineup.team_id} week ${lineup.week} holds unknown city "${city_id}"`)
    // A game that has not begun has no reports, whatever another league's run loaded.
    const cityReadings = status === 'upcoming' ? [] : readings.get(city_id) ?? []
    const score = scoreSlot(city, position, weekStart, cityReadings, phase)
    const projected_points = projectedPoints(city, position, weekStart)
    const expected_points = status === 'final' ? score.points : status === 'live' ? expectedPoints(city, position, weekStart, cityReadings, phase) ?? score.points : projected_points
    return {slot, city_id, ...score, projected_points, expected_points}
  })
}

function benchOf(lineup: LineupDoc, weekStart: string): BenchSlot {
  const city = CITY_BY_ID.get(lineup.slots.bench)
  if (!city) throw Error(`Lineup of ${lineup.team_id} week ${lineup.week} holds unknown city "${lineup.slots.bench}"`)
  return {city_id: city.city_id, projected_points: projectedPoints(city, 'flex', weekStart)}
}

// One week's game, as the score run and the routes both write it.
function gameContent(before: MatchupDoc, status: GameStatus, lineups: LineupDoc[], weekStart: string, readings: ReadingsByCity, error: number) {
  const lineupOf = (id: string) => {
    const lineup = lineups.find(l => l.team_id === id)
    if (!lineup) throw Error(`Week ${before.week} has no lineup for ${id}`)
    return lineup
  }
  const home = lineupOf(before.home_team_id), away = before.away_team_id == null ? null : lineupOf(before.away_team_id)
  const home_slots = scoreTeam(home, weekStart, readings, status), away_slots = away ? scoreTeam(away, weekStart, readings, status) : []
  const {updated_at: _, ...rest} = before
  return {...rest, status, ...outlook(status, home_slots, away && away_slots, error), home_slots, away_slots, home_bench: benchOf(home, weekStart), away_bench: away && benchOf(away, weekStart)}
}

// One team's totals for the week. A starter with no expected points would count as zero,
// so the week in play gives no expected total instead.
function totals(status: GameStatus, slots: MatchupSlot[]) {
  const points = teamTotal(slots), projected = teamTotal(slots.map(s => ({points: s.projected_points})))
  const expected = status === 'final' ? points : status === 'upcoming' ? projected
    : slots.every(s => s.expected_points != null) ? teamTotal(slots.map(s => ({points: s.expected_points}))) : null
  return {points, projected, expected}
}

// The numbers of one game that both people must see alike. `error` is the league's own
// projection error so far.
// `away` is null in a bye week: the team's own numbers, no opponent and no odds.
function outlook(status: GameStatus, home: MatchupSlot[], away: MatchupSlot[] | null, error: number) {
  const mine = totals(status, home), theirs = away ? totals(status, away) : {points: null, projected: null, expected: null}
  const daysReported = Math.max(...[...home, ...(away ?? [])].map(s => s.days_reported))
  const home_win_chance = mine.expected == null || theirs.expected == null ? null
    : status === 'final' ? Math.sign(mine.expected - theirs.expected) * 50 + 50
    : winChance(mine.expected - theirs.expected, error, status === 'live' ? (7 - daysReported) / 7 : 1)
  return {
    home_points: mine.points, away_points: theirs.points, home_projected_points: mine.projected, away_projected_points: theirs.projected,
    home_expected_points: mine.expected, away_expected_points: theirs.expected, home_win_chance,
  }
}

// Standings count closed weeks only, and skip a game where a team has no scored starter.
// Teams of an odd league have played different numbers of games, so the order is by the
// share of games won, then tied, then by points. With equal games that is the order by
// wins, as before byes existed.
export function standingsFrom(teamIds: string[], games: Pick<MatchupDoc, 'home_team_id' | 'away_team_id' | 'home_points' | 'away_points'>[]): StandingsRow[] {
  const rows = new Map(teamIds.map(team_id => [team_id, {team_id, wins: 0, losses: 0, ties: 0, points_for: 0, points_against: 0, byes: 0}]))
  for (const g of games) {
    if (g.away_team_id == null) {
      // A bye: no result, but the week's points are the team's own.
      const row = rows.get(g.home_team_id)!
      row.byes++
      row.points_for = round(row.points_for + (g.home_points ?? 0), 2)
      continue
    }
    if (g.home_points == null || g.away_points == null) continue
    for (const [mine, theirs, id] of [[g.home_points, g.away_points, g.home_team_id], [g.away_points, g.home_points, g.away_team_id]] as const) {
      const row = rows.get(id)!
      row[mine > theirs ? 'wins' : mine < theirs ? 'losses' : 'ties']++
      row.points_for = round(row.points_for + mine, 2)
      row.points_against = round(row.points_against + theirs, 2)
    }
  }
  const share = (row: StandingsRow, of: 'wins' | 'ties') => row[of] / (row.wins + row.losses + row.ties || 1)
  return [...rows.values()].sort((a, b) => share(b, 'wins') - share(a, 'wins') || share(b, 'ties') - share(a, 'ties') || b.points_for - a.points_for || a.team_id.localeCompare(b.team_id))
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

  // Next week's games get their projection too, from the lineups as they stand now.
  const lastWeek = data.status === 'complete' ? data.current_week : Math.min(data.current_week + 1, data.weeks_count)
  for (let week = 1; week <= lastWeek; week++) {
    const status: GameStatus = week > data.current_week ? 'upcoming' : week < data.current_week || data.status === 'complete' ? 'final' : 'live'
    const weekStart = weekStartDate(data.season_start_date, week)
    const [lineups, matchups] = await Promise.all([r.lineups(week).get(), r.matchups(week).get()])
    const weekLineups = lineups.docs.map(d => d.data() as LineupDoc)
    for (const doc of matchups.docs) {
      const before = doc.data() as MatchupDoc
      // Final is final: a report that arrives or changes after the week closed moves nothing.
      if (before.status === 'final') {
        closedGames.push(before)
        result.documents_unchanged++
        continue
      }
      // Weeks are scored in order, so every final game is known before the open ones need
      // the league's projection error.
      const content = gameContent(before, status, weekLineups, weekStart, readings, marginError(closedGames))
      writeIfChanged(doc.ref, before, content)
      if (status === 'final') closedGames.push({...content, updated_at: before.updated_at})
    }
  }

  const teamIds = Array.from({length: data.size}, (_, seat) => teamId(seat))
  const through_week = data.status === 'complete' ? data.current_week : Math.max(0, data.current_week - 1)
  writeIfChanged(r.standings, (await r.standings.get()).data(), {through_week, margin_error: marginError(closedGames), rows: standingsFrom(teamIds, closedGames)})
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
      await recordProblem(deps, 'warn', 'score.league.skipped', {request_id, league_id: id, week: data.current_week}, {reason: 'the league moved to another week during the run'})
      return NOTHING
    }
  }
  deps.log.info('score.league.completed', {request_id, league_id: id, week: data.current_week, ...result})
  return result
}

// Projects one week that has not begun, from its lineups as they stand now. The routes
// that change such a lineup (the end of the draft, a lineup save, a swap) call it, so
// the app has the numbers at once and not at the next hourly run. It writes the same
// content as the score run, so that run then finds nothing to change.
export async function projectWeek(deps: Deps, leagueId: string, week: number): Promise<void> {
  const r = refs(deps.db).league(leagueId)
  await deps.db.runTransaction(async tx => {
    const league = (await tx.get(r.league)).data() as LeagueDoc
    // The week began meanwhile: the score run owns it now.
    if (week <= league.current_week) return
    const [lineups, matchups, standings] = await Promise.all([tx.get(r.lineups(week)), tx.get(r.matchups(week)), tx.get(r.standings)])
    const weekLineups = lineups.docs.map(d => d.data() as LineupDoc)
    const error: number = standings.data()?.margin_error ?? DEFAULT_MARGIN_ERROR
    for (const doc of matchups.docs) {
      const before = doc.data() as MatchupDoc
      const content = gameContent(before, 'upcoming', weekLineups, weekStartDate(league.season_start_date, week), new Map(), error)
      const {updated_at: _, ...old} = before
      if (!isDeepStrictEqual(old, content)) tx.set(doc.ref, {...content, updated_at: deps.now()})
    }
  })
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
      .filter(({data}) => data.status === 'active' || last < seasonEnd(data.season_start_date, data.weeks_count).getTime())
    return (await scoreLeagues(deps, leagues, request_id)).totals
  })
}
