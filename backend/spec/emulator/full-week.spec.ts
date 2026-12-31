// One full week of the game, end to end, against the emulators: sign in with the debug
// email users, create a league, join, draft, set a lineup, swap a free city and undo it,
// ingest recorded climate reports, score, close the week, read the standings.
//
// Why this matters: Michael's rule is that a failure must be diagnosable from the logs
// and events alone. So every step here also states which log lines and events it must
// leave, and the test fails when one is missing or lacks its ids.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {CITY_BY_ID} from '../../src/cities.ts'
import {STARTER_POSITIONS, slotsFromRoster} from '../../src/game.ts'
import {FIXTURES_DIR} from '../../src/runtime.ts'
import {scoreSlot, teamTotal} from '../../src/scoring.ts'
import type {DailyReading} from '../../src/scoring.ts'
import {clearEmulators, emailUser, labelsOf, startApi} from './support.ts'
import type {TestApi, TestUser} from './support.ts'

let api: TestApi
let owner: TestUser, friend: TestUser
let leagueId: string

before(async () => {
  await clearEmulators()
  // Tuesday of the week before the season: the league is made, filled and drafted in time.
  api = await startApi('2026-12-01T15:00:00Z')
})
after(() => api.close())

interface Expect {
  logs: string[]
  events: string[]
  // Ids that every one of those lines and events must carry.
  user_id?: string
  league?: boolean
  week?: number
}

// Runs one step and checks what it left behind: the new log lines and the new events,
// in Firestore /events and in the analytics sink alike.
async function step<T>(name: string, expect: Expect, run: () => Promise<T>): Promise<T> {
  const logsBefore = api.logs.length, sinkBefore = api.sinkEvents().length
  const seen = new Set((await api.events()).map(e => e.event_id))
  const result = await run()
  const logs = api.logs.slice(logsBefore), sink = api.sinkEvents().slice(sinkBefore)
  const events = (await api.events()).filter(e => !seen.has(e.event_id))
  assert.deepEqual(logs.map(l => l.message).filter(m => expect.logs.includes(m)).sort(), [...expect.logs].sort(), `${name}: log lines (got ${logs.map(l => l.message).join(', ')})`)
  assert.deepEqual(events.map(e => e.event).sort(), [...expect.events].sort(), `${name}: events in Firestore`)
  assert.deepEqual(sink.map(e => e.event).sort(), [...expect.events].sort(), `${name}: events in the analytics sink`)
  for (const line of logs.filter(l => expect.logs.includes(l.message))) {
    const labels = labelsOf(line)
    assert.ok(labels.request_id, `${name}: ${line.message} has no request_id`)
    assert.equal(labels.service_name, 'fs-api')
    assert.ok(line.timestamp && line.severity, `${name}: ${line.message} is not in Cloud Logging shape`)
    if (expect.user_id && line.message.startsWith('api.')) assert.equal(labels.user_id, expect.user_id, `${name}: ${line.message} user_id`)
    if (expect.league && (line.message === 'score.league.completed' || (expect.user_id && line.message === 'api.request.completed'))) assert.equal(labels.league_id, leagueId, `${name}: ${line.message} league_id`)
    if (expect.week != null && line.message === 'api.request.completed') assert.equal(labels.week, String(expect.week), `${name}: ${line.message} week`)
  }
  for (const event of events) {
    assert.ok(event.request_id, `${name}: ${event.event} has no request_id`)
    // Nothing is an event without also being a log line of the same name and request.
    assert.ok(logs.some(l => l.message === event.event && labelsOf(l).request_id === event.request_id), `${name}: ${event.event} has no log line`)
    if (expect.user_id) assert.equal(event.user_id, expect.user_id, `${name}: ${event.event} user_id`)
  }
  return result
}

const ok = (res: {status: number; body: unknown}, status = 200) => {
  assert.equal(res.status, status, JSON.stringify(res.body))
  return res.body as any // eslint-disable-line @typescript-eslint/no-explicit-any
}

const doc = async (path: string) => (await api.deps.db.doc(path).get()).data()!

test('a full week leaves the expected state, log lines and events at every step', async () => {
  // --- Sign in: the debug email users (the emulator's stand-in for Google).
  owner = await emailUser('owner@example.test')
  friend = await emailUser('friend@example.test')

  // --- Create the league.
  const created = await step('create league', {logs: ['api.request.completed'], events: ['server.league.created'], user_id: owner.uid}, async () =>
    ok(await api.call('POST', '/leagues', owner.token, {name: 'Test Hall', team_name: 'Lake Effect Mob', size: 2}), 201))
  leagueId = created.league_id
  assert.equal(created.season_start_date, '2026-12-07')
  assert.equal(labelsOf(api.logs.at(-1)!).league_id, leagueId)

  // --- Join with the invite code.
  await step('join league', {logs: ['api.request.completed'], events: ['server.league.joined'], user_id: friend.uid, league: true}, async () =>
    ok(await api.call('POST', '/leagues/join', friend.token, {invite_code: created.invite_code, team_name: 'Dew Point Dynasty'})))
  const {joined_at, ...mine} = (await doc(`users/${friend.uid}`)).leagues[leagueId]
  assert.deepEqual([mine, typeof joined_at.toMillis()], [{role: 'member', team_id: 'team-2'}, 'number'])

  // --- Draft: the owner starts it, then the two seats pick in snake order.
  await step('start draft', {logs: ['api.request.completed'], events: ['server.draft.started'], user_id: owner.uid, league: true}, async () =>
    ok(await api.call('POST', `/leagues/${leagueId}/draft/start`, owner.token)))
  const pool: string[] = (await doc(`leagues/${leagueId}`)).city_ids
  const order = [owner, friend, friend, owner]
  for (let n = 0; n < 16; n++) {
    const picker = order[n % 4]!
    const last = n === 15
    await step(`pick ${n + 1}`, {logs: ['api.request.completed'], events: last ? ['server.draft.picked', 'server.draft.completed'] : ['server.draft.picked'], user_id: picker.uid, league: true}, async () =>
      ok(await api.call('POST', `/leagues/${leagueId}/draft/picks`, picker.token, {city_id: pool[n]})))
  }
  const league = await doc(`leagues/${leagueId}`)
  assert.equal(league.status, 'active')
  assert.equal(league.current_week, 0)
  const [free1, free2] = pool.slice(16) as [string, string]

  // --- Lineup for next week (week 1): the draft left it in pick order. Move the bench
  // city into the flex slot.
  const slots = (await doc(`leagues/${leagueId}/weeks/1/lineups/team-1`)).slots
  assert.deepEqual(slots, slotsFromRoster([0, 3, 4, 7, 8, 11, 12, 15].map(i => pool[i]!)))
  const lineup = {...slots, flex: slots.bench, bench: slots.flex}
  await step('save lineup', {logs: ['api.request.completed'], events: ['server.lineup.saved'], user_id: owner.uid, league: true, week: 1}, async () =>
    ok(await api.call('PUT', `/leagues/${leagueId}/lineup`, owner.token, {slots: lineup})))
  assert.deepEqual((await doc(`leagues/${leagueId}/weeks/1/lineups/team-1`)).slots, lineup)

  // --- Free-city swap, then undo (the same swap in reverse): the lineup comes back as it was.
  await step('swap', {logs: ['api.request.completed'], events: ['server.swap.made'], user_id: owner.uid, league: true, week: 1}, async () =>
    ok(await api.call('POST', `/leagues/${leagueId}/swaps`, owner.token, {drop_city_id: lineup.bench, add_city_id: free1})))
  assert.equal((await doc(`leagues/${leagueId}/weeks/1/lineups/team-1`)).slots.bench, free1)
  await step('undo swap', {logs: ['api.request.completed'], events: ['server.swap.undone'], user_id: owner.uid, league: true, week: 1}, async () =>
    ok(await api.call('POST', `/leagues/${leagueId}/swaps`, owner.token, {drop_city_id: free1, add_city_id: lineup.bench, undo: true})))
  assert.deepEqual((await doc(`leagues/${leagueId}/weeks/1/lineups/team-1`)).slots, lineup)
  // The other team takes the second free city and keeps it, to prove a swap carries into the week.
  const friendFirst: string = (await doc(`leagues/${leagueId}/weeks/1/lineups/team-2`)).slots.rain_1
  ok(await api.call('POST', `/leagues/${leagueId}/swaps`, friend.token, {drop_city_id: friendFirst, add_city_id: free2}))

  // --- Monday 12:05 Central: week 1 begins and its lineups lock.
  api.setNow('2026-12-07T18:05:00Z')
  const opened = await step('week-close opens week 1', {logs: ['api.request.completed', 'auth.oidc.bypassed', 'server.week.closed', 'score.league.completed', 'server.week_close.completed'], events: ['server.week.closed', 'server.week_close.completed']}, async () =>
    ok(await api.call('POST', '/internal/week-close')))
  assert.deepEqual([opened.weeks_opened, opened.weeks_closed], [1, 0])
  assert.equal((await doc(`leagues/${leagueId}`)).current_week, 1)
  // Next week's lineup exists now, as a copy to edit.
  assert.deepEqual((await doc(`leagues/${leagueId}/weeks/2/lineups/team-1`)).slots, lineup)

  // --- Thursday: ingest the recorded reports and score the week to date.
  api.setNow('2026-12-10T14:00:00Z')
  const ingestLogs = ['api.request.completed', 'auth.oidc.bypassed', 'server.ingest.completed', ...Array(8).fill('ingest.day.read')]
  const ingested = await step('ingest', {logs: ingestLogs, events: ['server.ingest.completed']}, async () => ok(await api.call('POST', '/internal/ingest')))
  assert.deepEqual([ingested.source, ingested.from_date, ingested.to_date, ingested.days_failed], ['fixtures', '2026-12-03', '2026-12-10', 0])
  // 71 of the 72 cities have a climate report station (not Jackson); all were read.
  assert.deepEqual([ingested.stations_expected, ingested.stations_read, ingested.stations_missing], [71, 71, 0])
  assert.equal(ingested.readings_written, 8 * 71)
  const ingestLine = api.logs.find(l => l.message === 'server.ingest.completed')!
  for (const field of ['stations_read', 'stations_missing', 'duration_ms', 'readings_written']) assert.equal(typeof ingestLine[field], 'number', `ingest log line: ${field}`)

  const scoreLogs = ['api.request.completed', 'auth.oidc.bypassed', 'score.league.completed', 'server.score.completed']
  await step('score', {logs: scoreLogs, events: ['server.score.completed'], league: true}, async () => ok(await api.call('POST', '/internal/score')))
  const live = await doc(`leagues/${leagueId}/weeks/1/matchups/m1`)
  assert.equal(live.status, 'live')
  assert.equal(live.home_slots.length, 7)
  assert.ok(live.home_points > 0)

  // --- The next Monday 12:05 Central: Sunday's reports are in. Ingest, score, close.
  api.setNow('2026-12-14T18:05:00Z')
  await step('ingest before close', {logs: ingestLogs, events: ['server.ingest.completed']}, async () => ok(await api.call('POST', '/internal/ingest')))
  await step('score before close', {logs: scoreLogs, events: ['server.score.completed'], league: true}, async () => ok(await api.call('POST', '/internal/score')))
  const closed = await step('week-close closes week 1', {logs: ['api.request.completed', 'auth.oidc.bypassed', 'server.week.closed', 'score.league.completed', 'server.week_close.completed'], events: ['server.week.closed', 'server.week_close.completed']}, async () =>
    ok(await api.call('POST', '/internal/week-close')))
  assert.deepEqual([closed.weeks_closed, closed.weeks_opened], [1, 1])
  const closeEvent = (await api.events()).findLast(e => e.event === 'server.week.closed')!
  assert.deepEqual([closeEvent.league_id, closeEvent.week, closeEvent.properties.opened_week], [leagueId, 1, 2])

  // --- The week is final, and its numbers are the scoring function's numbers for the
  // recorded reports and the locked lineups.
  const readingsFor = (cityId: string): DailyReading[] => ['07', '08', '09', '10', '11', '12', '13'].flatMap(day => {
    const station = CITY_BY_ID.get(cityId)!.nws_cli_id
    const report = JSON.parse(readFileSync(new URL(`2026-12-${day}.json`, FIXTURES_DIR), 'utf8')).features.find((f: {properties: {station: string}}) => f.properties.station === station)?.properties
    const n = (v: unknown) => v === 'T' ? 0 : typeof v === 'number' ? v : null
    return report ? [{date: `2026-12-${day}`, high_f: n(report.high), low_f: n(report.low), precip_in: n(report.precip), snow_in: n(report.snow)}] : []
  })
  const expectedTotal = (teamSlots: Record<string, string>) => teamTotal(STARTER_POSITIONS.map(([slot, position]) =>
    scoreSlot(CITY_BY_ID.get(teamSlots[slot]!)!, position, '2026-12-07', readingsFor(teamSlots[slot]!), 'closed')))
  const final = await doc(`leagues/${leagueId}/weeks/1/matchups/m1`)
  const friendLineup = (await doc(`leagues/${leagueId}/weeks/1/lineups/team-2`)).slots
  assert.equal(final.status, 'final')
  assert.equal(final.home_points, expectedTotal(lineup))
  assert.equal(final.away_points, expectedTotal(friendLineup))
  assert.equal(friendLineup.rain_1, free2, 'the kept swap plays in week 1')

  // --- Standings: one game played, one winner.
  const standings = await doc(`leagues/${leagueId}/standings/current`)
  assert.equal(standings.through_week, 1)
  assert.notEqual(final.home_points, final.away_points)
  const winner = final.home_points! > final.away_points! ? 'team-1' : 'team-2'
  assert.equal(standings.rows[0].team_id, winner)
  assert.deepEqual([standings.rows[0].wins, standings.rows[0].losses, standings.rows[1].wins, standings.rows[1].losses], [1, 0, 0, 1])
  assert.equal(standings.rows[0].points_for, Math.max(final.home_points!, final.away_points!))
  assert.equal(standings.rows[0].points_against, Math.min(final.home_points!, final.away_points!))

  // --- The three scheduler runs are idempotent: a second run changes nothing.
  const snapshot = async () => JSON.stringify(await Promise.all([
    `leagues/${leagueId}`, `leagues/${leagueId}/standings/current`, `leagues/${leagueId}/weeks/1`, `leagues/${leagueId}/weeks/2`,
    `leagues/${leagueId}/weeks/1/matchups/m1`, `leagues/${leagueId}/weeks/2/matchups/m1`, `leagues/${leagueId}/weeks/2/lineups/team-1`,
    `leagues/${leagueId}/weeks/3/lineups/team-1`, 'cities/buffalo/readings/2026-12-13',
  ].map(doc)))
  const state = await snapshot()
  const again = {
    ingest: ok(await api.call('POST', '/internal/ingest')),
    score: ok(await api.call('POST', '/internal/score')),
    close: ok(await api.call('POST', '/internal/week-close')),
  }
  assert.equal(again.ingest.readings_written, 0)
  assert.equal(again.ingest.readings_unchanged, 8 * 71)
  assert.equal(again.score.documents_written, 0)
  assert.deepEqual([again.close.weeks_closed, again.close.weeks_opened, again.close.leagues_changed], [0, 0, 0])
  assert.equal(await snapshot(), state)

  // --- Week 1 is locked for good; week 2 is the current week; only week 3 can change.
  const saved = ok(await api.call('PUT', `/leagues/${leagueId}/lineup`, owner.token, {slots}))
  assert.equal(saved.week, 3)
  assert.deepEqual((await doc(`leagues/${leagueId}/weeks/2/lineups/team-1`)).slots, lineup)

  // No step logged an error.
  assert.deepEqual(api.logs.filter(l => l.severity === 'ERROR'), [])
})
