// The changes a person makes. Each is one Firestore transaction, so two people acting at
// once cannot both take a seat, a pick or a free city. Each goes through act(), which
// records it: no action exists without its event and its log line.

import {FieldValue} from 'firebase-admin/firestore'
import type {DocumentReference, QueryDocumentSnapshot, Timestamp, Transaction} from 'firebase-admin/firestore'
import type {Actor, Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {LEAGUE_SIZE_MAX, LEAGUE_SIZE_MIN, ROSTER_SIZE, SLOT_KEYS, WEEKS_COUNT, cleanName, draftTurn, isLeagueSize, newInviteCode, poolCityIds, schedule, readInviteCode, slotsFromRoster, teamId} from './game.ts'
import type {Slots} from './game.ts'
import {newLineup, refs} from './model.ts'
import type {LeagueDoc, LeagueRefs, LineupDoc, MemberDoc, TeamDoc} from './model.ts'
import {recordProblem} from './problems.ts'
import {projectWeek} from './score.ts'
import {isMonday, nextSeasonStart, noonCentral, weekLocksAt, weekStartDate} from './time.ts'
import type {EventProperties} from './track.ts'

// What an action answers is what its event records. The week goes to the event's context.
type Answer = EventProperties & {week?: number}

// Several people changed the same league at the same instant, and Firestore gave up on
// this transaction: ABORTED after its own retries, or (seen on the emulator after about
// 11 s of waiting for a lock) a transaction that was closed under it, which the SDK does
// not retry. Either way the transaction wrote nothing.
const RACE_ATTEMPTS = 3
const lostRace = (error: unknown) => {
  const {code, message} = error as {code?: unknown; message?: string}
  return code === 10 || (code === 3 && /Transaction is invalid or closed/.test(message ?? ''))
}

// One transaction, tried again when it lost a race with another one.
async function transact<T>(deps: Deps, actor: Actor, event: string, context: {league_id?: string}, fn: (tx: Transaction) => Promise<T>): Promise<T> {
  for (let attempt = 1; ; attempt++) {
    // The SDK runs the function again by itself after some errors, and says nothing.
    let runs = 0
    try {
      return await deps.db.runTransaction(tx => (runs++, fn(tx)))
    } catch (error) {
      // A refusal names its league on the log line, also where the route does not (join).
      // A refusal from a second run can be the answer to this action's own first run, if
      // that run was written and its answer was lost: the count is the only sign of it.
      if (error instanceof AppError) Object.assign(error.details, context, runs > 1 ? {transaction_runs: runs} : {})
      if (!lostRace(error)) throw error
      // Nothing was written. A new transaction, after a short random wait, usually goes
      // through; if not, the person is told to try again.
      if (attempt === RACE_ATTEMPTS) throw new AppError(409, 'request/busy', 'That did not go through. Try again.', {...context, attempts: attempt})
      await recordProblem(deps, 'warn', 'api.transaction.retried', {request_id: actor.request_id, user_id: actor.uid, ...context}, {action: event, attempt, error})
      await new Promise(resolve => setTimeout(resolve, 100 + Math.random() * 400))
    }
  }
}

async function act<C extends {league_id?: string}, A extends Answer>(deps: Deps, actor: Actor, event: string, context: C, fn: (tx: Transaction, now: Date) => Promise<A>): Promise<C & A> {
  const now = deps.now()
  const answer = await transact(deps, actor, event, context, tx => fn(tx, now))
  const {week, ...properties} = answer
  await deps.track(event, {user_id: actor.uid, request_id: actor.request_id, week, ...context}, properties as EventProperties)
  return {...context, ...answer}
}

interface Scope {
  tx: Transaction
  now: Date
  r: LeagueRefs
  league: LeagueDoc
  member: MemberDoc
}

// An action in a league by one of its members. The member document is read inside the
// transaction, not taken from the token, so a removed member loses access at once.
function inLeague<A extends Answer>(deps: Deps, actor: Actor, event: string, leagueId: string, fn: (scope: Scope) => Promise<A>) {
  return act(deps, actor, event, {league_id: leagueId}, async (tx, now) => {
    const r = refs(deps.db).league(leagueId)
    const league = await mustGet<LeagueDoc>(tx, r.league, new AppError(404, 'league/not_found', 'That league was not found.'))
    const member = await mustGet<MemberDoc>(tx, r.member(actor.uid), new AppError(403, 'league/not_member', 'You are not in this league.'))
    return fn({tx, now, r, league, member})
  })
}

// Without `error`, a missing document is a fault in our own data: it fails as a 500.
async function mustGet<T>(tx: Transaction, ref: DocumentReference, error?: AppError): Promise<T> {
  const snap = await tx.get(ref)
  if (!snap.exists) throw error ?? Error(`${ref.path} is missing`)
  return snap.data() as T
}

// The person's own document, made on the first write to it. Its leagues map is the
// reverse index the app lists leagues from. Read first, write later: a transaction
// takes no read after a write.
async function userWriter(tx: Transaction, deps: Deps, actor: Actor, now: Date) {
  const ref = refs(deps.db).user(actor.uid)
  const first = (await tx.get(ref)).exists ? {} : {display_name: actor.name ?? '', leagues: {}, created_at: now}
  return (fields: Record<string, unknown>) => tx.set(ref, {...first, ...fields, updated_at: now}, {merge: true})
}

function takeSeat(tx: Transaction, r: LeagueRefs, actor: Actor, now: Date, writeUser: (fields: Record<string, unknown>) => unknown, seat: number, name: string, role: MemberDoc['role']): string {
  const team_id = teamId(seat)
  tx.create(r.member(actor.uid), {role, team_id, joined_at: now})
  tx.create(r.team(team_id), {name, owner_uid: actor.uid, seat, updated_at: now})
  // joined_at lets the app open the league a person joined last.
  writeUser({leagues: {[r.league.id]: {role, team_id, joined_at: now}}})
  return team_id
}

// A person plays in a few leagues, not in hundreds: each league is documents and hourly
// work for the score run.
async function assertRoomForLeague(tx: Transaction, deps: Deps, actor: Actor): Promise<void> {
  const leagues = Object.keys((await tx.get(refs(deps.db).user(actor.uid))).data()?.leagues ?? {}).length, max = deps.config.maxLeaguesPerPerson
  if (leagues >= max) throw new AppError(409, 'league/too_many_leagues', `You can be in ${max} leagues at most. Leave one first.`, {leagues, max})
}

function assertNameFree(others: QueryDocumentSnapshot[], name: string): void {
  if (others.some(t => (t.data() as TeamDoc).name.toLowerCase() === name.toLowerCase()))
    throw new AppError(409, 'league/team_name_taken', 'That team name is taken.')
}

function assertLeagueSize(size: number): void {
  if (!isLeagueSize(size)) throw new AppError(400, 'league/invalid_size', `Choose ${LEAGUE_SIZE_MIN} to ${LEAGUE_SIZE_MAX} players.`, {size})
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
  const name = cleanName(input.name, 'league'), teamName = cleanName(input.team_name, 'team')
  assertLeagueSize(input.size)
  const season_start_date = input.season_start_date ?? nextSeasonStart(deps.now())
  if (!isMonday(season_start_date) || noonCentral(season_start_date) <= deps.now())
    throw new AppError(400, 'league/invalid_start', 'A season starts on a Monday that is still ahead.', {season_start_date})
  const all = refs(deps.db)
  const r = all.league(input.league_id ?? all.leagues.doc().id)
  let invite_code = ''
  const answer = await act(deps, actor, 'server.league.created', {league_id: r.league.id}, async (tx, now) => {
    if ((await tx.get(r.league)).exists) throw new AppError(409, 'league/exists', 'That league already exists.')
    // The code's own document makes it unique: a code in use is drawn again.
    do invite_code = newInviteCode()
    while ((await tx.get(all.inviteCode(invite_code))).exists)
    await assertRoomForLeague(tx, deps, actor)
    const writeUser = await userWriter(tx, deps, actor, now)
    tx.create(all.inviteCode(invite_code), {league_id: r.league.id, created_at: now})
    tx.create(r.league, {
      name, size: input.size, status: 'forming', is_sample: false, invite_code, season_start_date, weeks_count: WEEKS_COUNT,
      current_week: 0, city_ids: poolCityIds(input.size), draft_picks: [], created_by_uid: actor.uid, created_at: now, updated_at: now,
    })
    return {team_id: takeSeat(tx, r, actor, now, writeUser, 0, teamName, 'owner'), size: input.size, season_start_date}
  })
  // The invite code and the link that carries it are not in the event: whoever holds one can join.
  return {...answer, invite_code, share_url: deps.config.inviteUrlBase + invite_code}
}

// Wrong invite codes one account may send in ten minutes.
const JOIN_WRONG_CODES = 5
const JOIN_WINDOW_MS = 10 * 60 * 1000

export async function joinLeague(deps: Deps, actor: Actor, input: {invite_code: string; team_name: string}) {
  const name = cleanName(input.team_name, 'team')
  const all = refs(deps.db)
  // A code is short, so guessing is limited: a few wrong codes, then a wait. The count is
  // read and written in one transaction, so many guesses sent at once count one by one.
  const now = deps.now(), attempts = all.joinAttempts(actor.uid)
  const code = readInviteCode(input.invite_code)
  const found = await transact(deps, actor, 'server.league.joined', {}, async tx => {
    const failed: Timestamp[] = (await tx.get(attempts)).data()?.failed_at ?? []
    const recent = failed.map(t => t.toDate()).filter(at => now.getTime() - at.getTime() < JOIN_WINDOW_MS)
    if (recent.length >= JOIN_WRONG_CODES) return {retry_after_s: Math.ceil((recent[0]!.getTime() + JOIN_WINDOW_MS - now.getTime()) / 1000)}
    const leagueId: string | undefined = code ? (await tx.get(all.inviteCode(code))).data()?.league_id : undefined
    if (leagueId) return {leagueId}
    tx.set(attempts, {failed_at: [...recent, now]})
    return {wrong_codes: recent.length + 1}
  })
  if (found.retry_after_s !== undefined) throw new AppError(429, 'league/too_many_attempts', 'Too many wrong codes. Wait a few minutes, then try again.', {retry_after_s: found.retry_after_s})
  if (!found.leagueId) throw new AppError(404, 'league/invite_not_found', 'That code did not work. Check it and try again.', {wrong_codes: found.wrong_codes})
  const leagueId = found.leagueId
  const r = all.league(leagueId)
  return act(deps, actor, 'server.league.joined', {league_id: leagueId}, async (tx, now) => {
    const league = await mustGet<LeagueDoc>(tx, r.league)
    if ((await tx.get(r.member(actor.uid))).exists) throw new AppError(409, 'league/already_member', 'You are already in this league.')
    const teams = (await tx.get(r.teams)).docs
    if (league.status !== 'forming' || teams.length >= league.size) throw new AppError(409, 'league/full', 'This league has no open seat.')
    assertNameFree(teams, name)
    await assertRoomForLeague(tx, deps, actor)
    const writeUser = await userWriter(tx, deps, actor, now)
    // The write to the league makes two people who join at once take turns.
    tx.update(r.league, {updated_at: now})
    // The lowest free seat: a person who left the lobby may have freed one in the middle.
    const taken = new Set(teams.map(t => (t.data() as TeamDoc).seat))
    const seat = Array.from({length: league.size}, (_, s) => s).find(s => !taken.has(s))!
    return {team_id: takeSeat(tx, r, actor, now, writeUser, seat, name, 'member')}
  })
}

// Leaves a league that has not started its draft: the seat is free again. If the owner
// leaves, the member who joined first becomes the owner. The last person to leave takes
// the league and its invite code with them. After the draft starts a team is part of the
// schedule and of other people's results: that case waits for a product decision.
export function leaveLeague(deps: Deps, actor: Actor, leagueId: string) {
  return inLeague(deps, actor, 'server.league.left', leagueId, async ({tx, now, r, league, member}) => {
    if (league.status !== 'forming')
      throw new AppError(409, 'league/leave_after_draft', 'You can leave a league only before its draft starts.', {league_status: league.status})
    const others = (await tx.get(r.members)).docs.filter(d => d.id !== actor.uid)
    const writeUser = await userWriter(tx, deps, actor, now)
    tx.delete(r.member(actor.uid))
    tx.delete(r.team(member.team_id))
    writeUser({leagues: {[leagueId]: FieldValue.delete()}})
    let new_owner_uid: string | null = null
    if (others.length === 0) {
      tx.delete(r.league)
      tx.delete(refs(deps.db).inviteCode(league.invite_code))
    } else {
      if (member.role === 'owner') {
        const next = others.sort((a, b) => (a.data() as MemberDoc).joined_at.toMillis() - (b.data() as MemberDoc).joined_at.toMillis())[0]!
        new_owner_uid = next.id
        tx.update(next.ref, {role: 'owner'})
        tx.set(refs(deps.db).user(next.id), {leagues: {[leagueId]: {role: 'owner'}}, updated_at: now}, {merge: true})
      }
      // The write to the league makes a leave and a join at the same instant take turns.
      tx.update(r.league, {updated_at: now})
    }
    return {team_id: member.team_id, league_deleted: others.length === 0, new_owner_uid}
  })
}

// The owner changes how many people play, before the draft. Never below the number who
// are in: nobody loses a seat. A seat above the new size moves to a free one below it,
// so the seats are 0 to size-1 again: the draft order and the schedule go by seat.
export function resizeLeague(deps: Deps, actor: Actor, leagueId: string, size: number) {
  return inLeague(deps, actor, 'server.league.resized', leagueId, async ({tx, now, r, league, member}) => {
    if (member.role !== 'owner') throw new AppError(403, 'league/owner_only', 'Only the person who made the league can change its size.')
    if (league.status !== 'forming') throw new AppError(409, 'league/size_locked', 'The size cannot change after the draft starts.', {league_status: league.status})
    assertLeagueSize(size)
    const teams = (await tx.get(r.teams)).docs.map(d => ({ref: d.ref, ...(d.data() as TeamDoc)})).sort((a, b) => a.seat - b.seat)
    if (size < teams.length) throw new AppError(409, 'league/size_below_joined', `${teams.length} players are in this league. Choose ${teams.length} or more.`, {size, teams_joined: teams.length})
    const free = Array.from({length: size}, (_, seat) => seat).filter(seat => !teams.some(t => t.seat === seat))
    const moved = teams.filter(t => t.seat >= size)
    for (const {ref, ...team} of moved) {
      const seat = free.shift()!, team_id = teamId(seat)
      tx.delete(ref)
      tx.create(r.team(team_id), {...team, seat, updated_at: now})
      tx.update(r.member(team.owner_uid), {team_id})
      tx.set(refs(deps.db).user(team.owner_uid), {leagues: {[leagueId]: {team_id}}, updated_at: now}, {merge: true})
    }
    // The pool of cities to draft from goes by the size.
    tx.update(r.league, {size, city_ids: poolCityIds(size), updated_at: now})
    return {size, previous_size: league.size, teams_joined: teams.length, teams_moved: moved.length}
  })
}

export function startDraft(deps: Deps, actor: Actor, leagueId: string) {
  return inLeague(deps, actor, 'server.draft.started', leagueId, async ({tx, now, r, league, member}) => {
    if (member.role !== 'owner') throw new AppError(403, 'draft/owner_only', 'Only the person who made the league can start the draft.')
    if (league.status !== 'forming') throw new AppError(409, 'draft/already_started', 'The draft has already started.')
    const teams_joined = (await tx.get(r.teams)).size
    if (teams_joined < league.size) throw new AppError(409, 'draft/league_not_full', `The draft starts when all ${league.size} players have joined.`, {teams_joined})
    tx.update(r.league, {status: 'drafting', updated_at: now})
    return {status: 'drafting'}
  })
}

export async function draftPick(deps: Deps, actor: Actor, leagueId: string, cityId: string) {
  const answer = await inLeague(deps, actor, 'server.draft.picked', leagueId, async ({tx, now, r, league, member}) => {
    if (league.status !== 'drafting') throw new AppError(409, 'draft/not_open', 'The draft is not open.', {league_status: league.status})
    const pick_number = league.draft_picks.length + 1
    const team_id = teamId(draftTurn(league.size, league.draft_picks.length)!)
    if (team_id !== member.team_id) throw new AppError(409, 'draft/not_your_turn', 'It is not your pick.', {turn_team_id: team_id, pick_number})
    if (!league.city_ids.includes(cityId) || league.draft_picks.some(p => p.city_id === cityId))
      throw new AppError(409, 'draft/city_unavailable', 'That city is not available.', {city_id: cityId, pick_number})
    const draft_picks = [...league.draft_picks, {team_id, city_id: cityId}]
    const complete = draft_picks.length === league.size * ROSTER_SIZE
    // A draft that ends after the planned start would play weeks nobody could set a
    // lineup for, with weather already known. The season moves to the next Monday.
    const season_start_date = complete && noonCentral(league.season_start_date) <= now ? nextSeasonStart(now) : league.season_start_date
    tx.update(r.league, {draft_picks, status: complete ? 'active' : 'drafting', season_start_date, updated_at: now})
    if (complete) {
      // The season exists from here: every week with its games, and each team's lineup
      // for week 1 in draft order. Scores arrive from the score run.
      for (let week = 1; week <= league.weeks_count; week++) {
        tx.create(r.week(week), {week, start_date: weekStartDate(season_start_date, week), locks_at: weekLocksAt(season_start_date, week), ends_at: weekLocksAt(season_start_date, week + 1)})
        const {games, bye} = schedule(league.size, week)
        const game = (home: number, away: number | null) => ({
          week, home_team_id: teamId(home), away_team_id: away == null ? null : teamId(away), status: 'upcoming',
          home_points: null, away_points: null, home_projected_points: null, away_projected_points: null,
          home_expected_points: null, away_expected_points: null, home_win_chance: null, home_slots: [], away_slots: [], home_bench: null, away_bench: null, updated_at: now,
        })
        games.forEach(([home, away], i) => tx.create(r.matchup(week, `m${i + 1}`), game(home, away)))
        // The team that sits out in a league of odd size: scored like a game with one side.
        if (bye != null) tx.create(r.matchup(week, 'bye'), {...game(bye, null), bye: true})
      }
      for (let seat = 0; seat < league.size; seat++) {
        const id = teamId(seat)
        tx.create(r.lineup(1, id), newLineup(1, id, slotsFromRoster(draft_picks.filter(p => p.team_id === id).map(p => p.city_id)), null, now))
      }
    }
    return {team_id, city_id: cityId, pick_number, complete, season_start_date}
  })
  if (answer.complete) {
    await deps.track('server.draft.completed', {user_id: actor.uid, league_id: leagueId, request_id: actor.request_id}, {picks: answer.pick_number, season_start_date: answer.season_start_date})
    await refreshProjection(deps, actor, leagueId, 1)
  }
  return answer
}

// The week a person may still change: the one after the current week, until it locks.
// The clock decides, because it can pass the lock before the week-close run moves the league on.
function openWeek(league: LeagueDoc, now: Date): number {
  if (league.status !== 'active') throw new AppError(409, 'lineup/league_not_active', league.status === 'complete' ? 'The season is over.' : 'The draft is not finished.', {league_status: league.status})
  const week = league.current_week + 1
  if (week > league.weeks_count) throw new AppError(409, 'lineup/season_over', 'There is no next week to set.', {current_week: league.current_week})
  const locks_at = weekLocksAt(league.season_start_date, week)
  if (now >= locks_at) throw new AppError(409, 'lineup/locked', `Week ${week} is locked.`, {week, locks_at: locks_at.toISOString()})
  return week
}

const cities = (slots: Slots) => SLOT_KEYS.map(k => slots[k])

// The person sees next week's projection beside the lineup they just changed. If this
// fails, the change itself stands and the hourly score run writes the projection: the
// failure is logged, not answered.
async function refreshProjection(deps: Deps, actor: Actor, league_id: string, week: number): Promise<void> {
  try {
    await projectWeek(deps, league_id, week)
  } catch (error) {
    await recordProblem(deps, 'error', 'projection.refresh.failed', {request_id: actor.request_id, user_id: actor.uid, league_id, week}, {error})
  }
}

export async function saveLineup(deps: Deps, actor: Actor, leagueId: string, slots: Slots) {
  const answer = await inLeague(deps, actor, 'server.lineup.saved', leagueId, async ({tx, now, r, league, member}) => {
    const week = openWeek(league, now), team_id = member.team_id
    const stored = await mustGet<LineupDoc>(tx, r.lineup(week, team_id))
    if (cities(slots).sort().join() !== cities(stored.slots).sort().join())
      throw new AppError(400, 'lineup/not_your_roster', 'A lineup uses each of your eight cities once.', {week})
    tx.set(r.lineup(week, team_id), newLineup(week, team_id, slots, actor.uid, now))
    return {week, team_id}
  })
  await refreshProjection(deps, actor, leagueId, answer.week)
  return answer
}

// Trades one of the team's cities for a city no team holds, from next week on. The
// current week keeps its locked lineup, so a dropped city still scores there. An undo is
// the same trade with the two cities reversed, under the same rules: `undo` only names the event.
export async function swapCity(deps: Deps, actor: Actor, leagueId: string, input: {drop_city_id: string; add_city_id: string; undo?: boolean}) {
  const {drop_city_id, add_city_id} = input
  const answer = await inLeague(deps, actor, input.undo ? 'server.swap.undone' : 'server.swap.made', leagueId, async ({tx, now, r, league, member}) => {
    const week = openWeek(league, now), team_id = member.team_id
    const lineups = (await tx.get(r.lineups(week))).docs.map(d => d.data() as LineupDoc)
    const mine = lineups.find(l => l.team_id === team_id)
    if (!mine) throw Error(`${r.lineup(week, team_id).path} is missing`)
    if (!cities(mine.slots).includes(drop_city_id)) throw new AppError(409, 'swap/not_on_team', 'That city is not on your team.', {city_id: drop_city_id})
    if (!league.city_ids.includes(add_city_id) || lineups.some(l => cities(l.slots).includes(add_city_id)))
      throw new AppError(409, 'swap/city_taken', 'That city is not free.', {city_id: add_city_id})
    const slots = Object.fromEntries(SLOT_KEYS.map(k => [k, mine.slots[k] === drop_city_id ? add_city_id : mine.slots[k]])) as Slots
    tx.set(r.lineup(week, team_id), newLineup(week, team_id, slots, actor.uid, now))
    return {week, team_id, drop_city_id, add_city_id}
  })
  await refreshProjection(deps, actor, leagueId, answer.week)
  return answer
}

export function renameTeam(deps: Deps, actor: Actor, leagueId: string, input: {name: string}) {
  return inLeague(deps, actor, 'server.team.renamed', leagueId, async ({tx, now, r, member}) => {
    const name = cleanName(input.name, 'team'), team_id = member.team_id
    assertNameFree((await tx.get(r.teams)).docs.filter(t => t.id !== team_id), name)
    tx.update(r.team(team_id), {name, updated_at: now})
    return {team_id}
  })
}

export function renameUser(deps: Deps, actor: Actor, input: {display_name: string}) {
  return act(deps, actor, 'server.user.renamed', {}, async (tx, now) => {
    const write = await userWriter(tx, deps, actor, now)
    write({display_name: cleanName(input.display_name, 'display')})
    return {}
  })
}

// The figure a person shows where they have no picture. League mates read it in
// profiles/{uid}, because nobody reads another person's users/{uid}.
export const CHARACTERS = ['snowman', 'penguin', 'sun', 'drop', 'bolt', 'bear', 'cactus', 'yeti']

export function setCharacter(deps: Deps, actor: Actor, character: string) {
  if (!CHARACTERS.includes(character)) throw new AppError(400, 'profile/invalid_character', 'Choose one of the characters.', {character})
  return act(deps, actor, 'server.user.character_set', {}, async (tx, now) => {
    tx.set(refs(deps.db).profile(actor.uid), {character, updated_at: now}, {merge: true})
    return {character}
  })
}

// Remembers that the person looked at a final week's result, so a second phone does not
// show it as new. It only moves forward.
export function markResultSeen(deps: Deps, actor: Actor, leagueId: string, week: number) {
  return inLeague(deps, actor, 'server.result.seen', leagueId, async ({tx, r, league, member}) => {
    const lastFinal = league.status === 'complete' ? league.current_week : league.current_week - 1
    if (week > lastFinal) throw new AppError(400, 'seen/week_not_final', 'That week has no final result yet.', {week, last_final_week: lastFinal})
    const last_seen_result_week = Math.max(week, member.last_seen_result_week ?? 0)
    tx.update(r.member(actor.uid), {last_seen_result_week})
    return {week, last_seen_result_week}
  })
}

// A profile picture is an avatar: the app shrinks it to 192 x 192, which is a few KB.
// The first bytes decide the type, not a name or a header the sender chose.
export const PHOTO_MAX_BYTES = 40 * 1024
const PHOTO_TYPES = [
  {content_type: 'image/jpeg', starts: [0xff, 0xd8, 0xff]},
  {content_type: 'image/png', starts: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]},
]

export function setPhoto(deps: Deps, actor: Actor, input: {image_base64: string}) {
  const photo = Buffer.from(input.image_base64, 'base64')
  const content_type = PHOTO_TYPES.find(t => t.starts.every((byte, i) => photo[i] === byte))?.content_type
  if (!content_type) throw new AppError(400, 'photo/invalid_type', 'Choose a JPEG or PNG picture.')
  if (photo.length > PHOTO_MAX_BYTES) throw new AppError(413, 'photo/too_large', 'That picture is too large.', {bytes: photo.length, max_bytes: PHOTO_MAX_BYTES})
  // The event says that a picture was set, never the picture.
  return act(deps, actor, 'server.user.photo_set', {}, async (tx, now) => {
    tx.set(refs(deps.db).profile(actor.uid), {photo, content_type, updated_at: now}, {merge: true})
    return {content_type, bytes: photo.length}
  })
}

export function removePhoto(deps: Deps, actor: Actor) {
  return act(deps, actor, 'server.user.photo_removed', {}, async (tx, now) => {
    // The character, if the person chose one, stays.
    tx.set(refs(deps.db).profile(actor.uid), {photo: FieldValue.delete(), content_type: FieldValue.delete(), updated_at: now}, {merge: true})
    return {}
  })
}
