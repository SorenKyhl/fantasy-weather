// The changes a person makes to a league. Each is one Firestore transaction, so two
// people acting at once cannot both take a seat, a pick or a free city.

import {randomBytes} from 'node:crypto'
import type {DocumentReference, Firestore, Transaction} from 'firebase-admin/firestore'
import type {Actor, Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {LEAGUE_SIZES, ROSTER_SIZE, SLOT_KEYS, WEEKS_COUNT, cleanName, draftTurn, pairings, poolCityIds, slotsFromRoster, teamId} from './game.ts'
import type {Slots} from './game.ts'
import {uuidv7} from './ids.ts'
import type {LeagueDoc, LineupDoc, MemberDoc, SwapDoc, TeamDoc} from './model.ts'
import {isMonday, nextSeasonStart, noonCentral, weekStartDate} from './time.ts'

const refs = (db: Firestore, leagueId: string) => {
  const league = db.collection('leagues').doc(leagueId)
  return {
    league,
    member: (uid: string) => league.collection('members').doc(uid),
    team: (id: string) => league.collection('teams').doc(id),
    teams: league.collection('teams'),
    week: (n: number) => league.collection('weeks').doc(String(n)),
    lineup: (n: number, team: string) => league.collection('weeks').doc(String(n)).collection('lineups').doc(team),
    matchup: (n: number, id: string) => league.collection('weeks').doc(String(n)).collection('matchups').doc(id),
    swap: (id: string) => league.collection('swaps').doc(id),
  }
}
export {refs as leagueRefs}

async function mustGet<T>(tx: Transaction, ref: DocumentReference, error: AppError): Promise<T> {
  const snap = await tx.get(ref)
  if (!snap.exists) throw error
  return snap.data() as T
}

const notFound = () => new AppError(404, 'league/not_found', 'That league was not found.')
const notMember = () => new AppError(403, 'league/not_member', 'You are not in this league.')

// Adds the league to the person's own document, the reverse index the app lists leagues from.
async function indexLeagueOnUser(tx: Transaction, db: Firestore, actor: Actor, leagueId: string, entry: {role: string; team_id: string}, now: Date) {
  const ref = db.collection('users').doc(actor.uid)
  const snap = await tx.get(ref)
  return () => {
    if (snap.exists) tx.update(ref, {[`leagues.${leagueId}`]: entry, updated_at: now})
    else tx.create(ref, {display_name: actor.name ?? '', leagues: {[leagueId]: entry}, created_at: now, updated_at: now})
  }
}

export interface CreateLeagueInput {
  name: string
  team_name: string
  size: number
  // A Monday. Default: the next Monday whose 12:00 Central is still ahead.
  season_start_date?: string
  // The seed gives the sample league a fixed id. Everyone else gets a random one.
  league_id?: string
}

export async function createLeague(deps: Deps, actor: Actor, input: CreateLeagueInput) {
  const now = deps.now()
  const name = cleanName(input.name, 'league'), teamName = cleanName(input.team_name, 'team')
  if (!LEAGUE_SIZES.includes(input.size)) throw new AppError(400, 'league/invalid_size', 'Choose 2, 4, 6 or 8 managers.')
  const season_start_date = input.season_start_date ?? nextSeasonStart(now)
  if (!isMonday(season_start_date) || noonCentral(season_start_date) <= now)
    throw new AppError(400, 'league/invalid_start', 'A season starts on a Monday that is still ahead.', {season_start_date})
  const r = refs(deps.db, input.league_id ?? deps.db.collection('leagues').doc().id)
  const invite_code = randomBytes(16).toString('hex')
  const team_id = teamId(0)
  await deps.db.runTransaction(async tx => {
    if ((await tx.get(r.league)).exists) throw new AppError(409, 'league/exists', 'That league already exists.')
    const writeIndex = await indexLeagueOnUser(tx, deps.db, actor, r.league.id, {role: 'owner', team_id}, now)
    tx.create(r.league, {
      name, size: input.size, status: 'forming', is_sample: false, invite_code, season_start_date, weeks_count: WEEKS_COUNT,
      current_week: 0, team_count: 1, city_ids: poolCityIds(input.size), draft_picks: [], created_by_uid: actor.uid, created_at: now, updated_at: now,
    })
    tx.create(r.member(actor.uid), {role: 'owner', team_id, joined_at: now})
    tx.create(r.team(team_id), {name: teamName, owner_uid: actor.uid, seat: 0, city_ids: [], updated_at: now})
    writeIndex()
  })
  await deps.track('server.league.created', {user_id: actor.uid, league_id: r.league.id, request_id: actor.request_id}, {size: input.size, season_start_date})
  return {league_id: r.league.id, team_id, invite_code, season_start_date}
}

export async function joinLeague(deps: Deps, actor: Actor, input: {invite_code: string; team_name: string}) {
  const now = deps.now()
  const teamName = cleanName(input.team_name, 'team')
  const found = await deps.db.collection('leagues').where('invite_code', '==', input.invite_code).limit(1).get()
  const leagueId = found.docs[0]?.id
  if (!leagueId) throw new AppError(404, 'league/invite_not_found', 'That invite link is not valid.')
  const r = refs(deps.db, leagueId)
  const team_id = await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    if ((await tx.get(r.member(actor.uid))).exists) throw new AppError(409, 'league/already_member', 'You are already in this league.', {league_id: leagueId})
    const teams = (await tx.get(r.teams)).docs.map(d => d.data() as TeamDoc)
    if (league.status !== 'forming' || teams.length >= league.size) throw new AppError(409, 'league/full', 'This league has no open seat.', {league_id: leagueId})
    if (teams.some(t => t.name.toLowerCase() === teamName.toLowerCase())) throw new AppError(409, 'league/team_name_taken', 'That team name is taken.', {league_id: leagueId})
    const id = teamId(teams.length)
    const writeIndex = await indexLeagueOnUser(tx, deps.db, actor, leagueId, {role: 'member', team_id: id}, now)
    tx.create(r.member(actor.uid), {role: 'member', team_id: id, joined_at: now})
    tx.create(r.team(id), {name: teamName, owner_uid: actor.uid, seat: teams.length, city_ids: [], updated_at: now})
    tx.update(r.league, {team_count: teams.length + 1, updated_at: now})
    writeIndex()
    return id
  })
  await deps.track('server.league.joined', {user_id: actor.uid, league_id: leagueId, request_id: actor.request_id}, {team_id})
  return {league_id: leagueId, team_id}
}

export async function startDraft(deps: Deps, actor: Actor, leagueId: string) {
  const r = refs(deps.db, leagueId)
  await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), notMember())
    if (member.role !== 'owner') throw new AppError(403, 'draft/owner_only', 'Only the person who made the league can start the draft.')
    if (league.status !== 'forming') throw new AppError(409, 'draft/already_started', 'The draft has already started.')
    if (league.team_count < league.size) throw new AppError(409, 'draft/league_not_full', `The draft starts when all ${league.size} managers have joined.`, {team_count: league.team_count})
    tx.update(r.league, {status: 'drafting', updated_at: deps.now()})
  })
  await deps.track('server.draft.started', {user_id: actor.uid, league_id: leagueId, request_id: actor.request_id})
  return {status: 'drafting'}
}

export async function draftPick(deps: Deps, actor: Actor, leagueId: string, cityId: string) {
  const now = deps.now()
  const r = refs(deps.db, leagueId)
  const result = await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), notMember())
    const teams = (await tx.get(r.teams)).docs.map(d => ({id: d.id, ...(d.data() as TeamDoc)})).sort((a, b) => a.seat - b.seat)
    if (league.status !== 'drafting') throw new AppError(409, 'draft/not_open', 'The draft is not open.', {league_status: league.status})
    const pick_number = league.draft_picks.length + 1
    const turn = teamId(draftTurn(league.size, league.draft_picks.length)!)
    if (turn !== member.team_id) throw new AppError(409, 'draft/not_your_turn', 'It is not your pick.', {turn_team_id: turn, pick_number})
    if (!league.city_ids.includes(cityId) || league.draft_picks.some(p => p.city_id === cityId))
      throw new AppError(409, 'draft/city_unavailable', 'That city is not available.', {city_id: cityId, pick_number})
    const draft_picks = [...league.draft_picks, {team_id: turn, city_id: cityId}]
    const complete = draft_picks.length === league.size * ROSTER_SIZE
    const rosters = new Map(teams.map(t => [t.id, t.id === turn ? [...t.city_ids, cityId] : t.city_ids]))
    tx.update(r.team(turn), {city_ids: rosters.get(turn), updated_at: now})
    // A draft that ends after the planned start would play weeks nobody could set a
    // lineup for, with weather already known. The season moves to the next Monday.
    const season_start_date = complete && noonCentral(league.season_start_date) <= now ? nextSeasonStart(now) : league.season_start_date
    tx.update(r.league, {draft_picks, status: complete ? 'active' : 'drafting', season_start_date, updated_at: now})
    if (complete) {
      // The season exists from here: every week with its games, and each team's lineup
      // for week 1 in draft order. Scores arrive from the score run.
      for (let week = 1; week <= league.weeks_count; week++) {
        const start_date = weekStartDate(season_start_date, week)
        tx.create(r.week(week), {week, start_date, locks_at: noonCentral(start_date), ends_at: noonCentral(weekStartDate(season_start_date, week + 1)), status: 'upcoming'})
        pairings(league.size, week).forEach(([home, away], i) => tx.create(r.matchup(week, `m${i + 1}`), {
          week, home_team_id: teamId(home), away_team_id: teamId(away), status: 'upcoming',
          home_points: null, away_points: null, home_slots: [], away_slots: [], updated_at: now,
        }))
      }
      for (const [id, cityIds] of rosters) tx.create(r.lineup(1, id), {week: 1, team_id: id, slots: slotsFromRoster(cityIds), locked_at: null, updated_by_uid: null, updated_at: now})
    }
    return {team_id: turn, pick_number, complete, season_start_date}
  })
  const context = {user_id: actor.uid, league_id: leagueId, request_id: actor.request_id}
  await deps.track('server.draft.picked', context, {team_id: result.team_id, city_id: cityId, pick_number: result.pick_number})
  if (result.complete) await deps.track('server.draft.completed', context, {picks: result.pick_number, season_start_date: result.season_start_date})
  return result
}

// The week a person may still change: the one after the current week, until it locks.
// The lineup of the current week is locked.
async function openWeek(tx: Transaction, r: ReturnType<typeof refs>, league: LeagueDoc, now: Date): Promise<number> {
  if (league.status !== 'active') throw new AppError(409, 'lineup/league_not_active', league.status === 'complete' ? 'The season is over.' : 'The draft is not finished.', {league_status: league.status})
  const week = league.current_week + 1
  if (week > league.weeks_count) throw new AppError(409, 'lineup/season_over', 'There is no next week to set.', {current_week: league.current_week})
  const locks_at = noonCentral(weekStartDate(league.season_start_date, week))
  // The clock can pass the lock before the week-close run moves the league on.
  if (now >= locks_at) throw new AppError(409, 'lineup/locked', `Week ${week} is locked.`, {week, locks_at: locks_at.toISOString()})
  await mustGet(tx, r.week(week), new AppError(500, 'league/week_missing', 'Something went wrong on our side.', {week}))
  return week
}

export async function saveLineup(deps: Deps, actor: Actor, leagueId: string, slots: Slots) {
  const now = deps.now()
  const r = refs(deps.db, leagueId)
  const result = await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), notMember())
    const week = await openWeek(tx, r, league, now)
    const team = await mustGet<TeamDoc>(tx, r.team(member.team_id), notFound())
    const chosen = SLOT_KEYS.map(k => slots[k])
    if ([...chosen].sort().join() !== [...team.city_ids].sort().join())
      throw new AppError(400, 'lineup/not_your_roster', 'A lineup uses each of your eight cities once.', {week})
    tx.set(r.lineup(week, member.team_id), {week, team_id: member.team_id, slots, locked_at: null, updated_by_uid: actor.uid, updated_at: now})
    return {week, team_id: member.team_id}
  })
  await deps.track('server.lineup.saved', {user_id: actor.uid, league_id: leagueId, week: result.week, request_id: actor.request_id}, {team_id: result.team_id})
  return result
}

const replaceCity = (slots: Slots, from: string, to: string) =>
  Object.fromEntries(SLOT_KEYS.map(k => [k, slots[k] === from ? to : slots[k]])) as Slots

// Trades one of the team's cities for a city no team holds, from next week on. The
// current week keeps its locked lineup, so a dropped city still scores there.
export async function swapFreeCity(deps: Deps, actor: Actor, leagueId: string, input: {drop_city_id: string; add_city_id: string}) {
  const now = deps.now()
  const r = refs(deps.db, leagueId)
  const swap_id = uuidv7(now)
  const result = await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), notMember())
    const week = await openWeek(tx, r, league, now)
    const teams = (await tx.get(r.teams)).docs.map(d => ({id: d.id, ...(d.data() as TeamDoc)}))
    const lineup = await mustGet<LineupDoc>(tx, r.lineup(week, member.team_id), notFound())
    const team = teams.find(t => t.id === member.team_id)!
    if (!team.city_ids.includes(input.drop_city_id)) throw new AppError(409, 'swap/not_on_team', 'That city is not on your team.', {city_id: input.drop_city_id})
    if (!league.city_ids.includes(input.add_city_id) || teams.some(t => t.city_ids.includes(input.add_city_id)))
      throw new AppError(409, 'swap/city_taken', 'That city is not free.', {city_id: input.add_city_id})
    tx.update(r.team(team.id), {city_ids: team.city_ids.map(c => (c === input.drop_city_id ? input.add_city_id : c)), updated_at: now})
    tx.update(r.lineup(week, team.id), {slots: replaceCity(lineup.slots, input.drop_city_id, input.add_city_id), updated_by_uid: actor.uid, updated_at: now})
    tx.create(r.swap(swap_id), {team_id: team.id, week, dropped_city_id: input.drop_city_id, added_city_id: input.add_city_id, created_by_uid: actor.uid, created_at: now, undone_at: null})
    return {swap_id, week, team_id: team.id}
  })
  await deps.track('server.free_city.swapped', {user_id: actor.uid, league_id: leagueId, week: result.week, request_id: actor.request_id},
    {swap_id, team_id: result.team_id, dropped_city_id: input.drop_city_id, added_city_id: input.add_city_id})
  return result
}

export async function undoSwap(deps: Deps, actor: Actor, leagueId: string, swapId: string) {
  const now = deps.now()
  const r = refs(deps.db, leagueId)
  const result = await deps.db.runTransaction(async tx => {
    const league = await mustGet<LeagueDoc>(tx, r.league, notFound())
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), notMember())
    const swap = await mustGet<SwapDoc>(tx, r.swap(swapId), new AppError(404, 'swap/not_found', 'That swap was not found.'))
    if (swap.team_id !== member.team_id) throw new AppError(403, 'swap/not_yours', 'That swap belongs to another team.')
    if (swap.undone_at) throw new AppError(409, 'swap/already_undone', 'That swap is already undone.')
    const week = await openWeek(tx, r, league, now)
    if (week !== swap.week) throw new AppError(409, 'swap/locked', `Week ${swap.week} is locked, so this swap stays.`, {week: swap.week})
    const teams = (await tx.get(r.teams)).docs.map(d => ({id: d.id, ...(d.data() as TeamDoc)}))
    const lineup = await mustGet<LineupDoc>(tx, r.lineup(week, member.team_id), notFound())
    const team = teams.find(t => t.id === member.team_id)!
    // A later swap can have moved either city. Then the two no longer trade back cleanly.
    if (!team.city_ids.includes(swap.added_city_id) || teams.some(t => t.city_ids.includes(swap.dropped_city_id)))
      throw new AppError(409, 'swap/not_undoable', 'This swap can no longer be undone: one of its cities has moved since.', {swap_id: swapId})
    tx.update(r.team(team.id), {city_ids: team.city_ids.map(c => (c === swap.added_city_id ? swap.dropped_city_id : c)), updated_at: now})
    tx.update(r.lineup(week, team.id), {slots: replaceCity(lineup.slots, swap.added_city_id, swap.dropped_city_id), updated_by_uid: actor.uid, updated_at: now})
    tx.update(r.swap(swapId), {undone_at: now})
    return {swap_id: swapId, week, team_id: team.id}
  })
  await deps.track('server.swap.undone', {user_id: actor.uid, league_id: leagueId, week: result.week, request_id: actor.request_id}, {swap_id: swapId, team_id: result.team_id})
  return result
}
