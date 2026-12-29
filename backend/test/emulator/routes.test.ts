// What the API refuses, and what it says when it does. A refusal must give the app a
// stable code, give the person a sentence, and leave a log line and an event that carry
// the same ref, so that a screenshot of the ref is enough to find the cause.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {slotsFromRoster} from '../../src/game.ts'
import {anonymousUser, clearEmulators, emailUser, labelsOf, startApi} from './support.ts'
import type {TestApi, TestUser} from './support.ts'

let api: TestApi
let owner: TestUser, friend: TestUser, outsider: TestUser
let n = 0

before(async () => {
  await clearEmulators()
  api = await startApi('2026-12-01T15:00:00Z')
  owner = await emailUser('owner@example.test')
  friend = await emailUser('friend@example.test')
  outsider = await emailUser('outsider@example.test')
})
after(() => api.close())

// A two-team league. With `drafted`, every pick is made and week 1 can be edited.
async function league(drafted = true) {
  api.setNow('2026-12-01T15:00:00Z')
  const created = (await api.call('POST', '/leagues', owner.token, {name: `League ${++n}`, team_name: 'One', size: 2})).body
  await api.call('POST', '/leagues/join', friend.token, {invite_code: created.invite_code, team_name: 'Two'})
  const id: string = created.league_id
  const pool: string[] = (await api.deps.db.doc(`leagues/${id}`).get()).data()!.city_ids
  if (drafted) {
    await api.call('POST', `/leagues/${id}/draft/start`, owner.token)
    for (let i = 0; i < 16; i++) {
      const res = await api.call('POST', `/leagues/${id}/draft/picks`, [owner, friend, friend, owner][i % 4]!.token, {city_id: pool[i]})
      assert.equal(res.status, 200, JSON.stringify(res.body))
    }
  }
  const roster = async (team: string): Promise<string[]> => (await api.deps.db.doc(`leagues/${id}/teams/${team}`).get()).data()!.city_ids
  return {id, pool, free: pool.slice(16), roster, invite_code: created.invite_code as string}
}

// The refusal reached the client, the log and the event log under one ref.
async function assertRefused(res: {status: number; body: {code: string; userMessage: string; ref: string}}, status: number, code: string) {
  assert.deepEqual([res.status, res.body.code], [status, code], JSON.stringify(res.body))
  assert.deepEqual(Object.keys(res.body).sort(), ['code', 'ref', 'userMessage'])
  assert.match(res.body.ref, /^R-[2-9A-HJ-NP-Z]{8}$/)
  assert.ok(res.body.userMessage.length > 0)
  const line = api.logs.find(l => labelsOf(l).error_ref === res.body.ref)
  assert.ok(line, `no log line carries ${res.body.ref}`)
  assert.deepEqual([line.message, line.code, line.status], ['api.request.failed', code, status])
  assert.equal(line.severity, status >= 500 ? 'ERROR' : 'WARNING')
  const event = (await api.events()).find(e => e.properties.ref === res.body.ref)
  assert.ok(event, `no event carries ${res.body.ref}`)
  assert.deepEqual([event.event, event.properties.code, event.request_id], ['server.request.failed', code, labelsOf(line).request_id])
  return line
}

test('a call without a token is refused with code, userMessage and ref', async () => {
  await assertRefused(await api.call('POST', '/leagues', null, {name: 'A', team_name: 'B', size: 2}), 401, 'auth/missing_token')
  await assertRefused(await api.call('POST', '/leagues', 'not-a-token', {name: 'A', team_name: 'B', size: 2}), 401, 'auth/invalid_token')
})

test('an anonymous account cannot create or join a league: that needs Google', async () => {
  const anon = await anonymousUser()
  const line = await assertRefused(await api.call('POST', '/leagues', anon.token, {name: 'A', team_name: 'B', size: 2}), 403, 'auth/google_required')
  assert.equal(labelsOf(line).user_id, anon.uid)
  assert.equal(line.sign_in_provider, 'anonymous')
})

test('email and password sign-in is refused where the config does not allow it (a release)', async () => {
  const release = await startApi('2026-12-01T15:00:00Z', c => ({...c, allowPasswordSignIn: false}))
  try {
    const res = await release.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2})
    assert.deepEqual([res.status, res.body.code], [403, 'auth/google_required'])
  } finally {
    await release.close()
  }
})

test('outside the emulator the scheduler routes are closed without a Cloud Scheduler token', async () => {
  // On the emulator the OIDC check is bypassed. If that bypass leaked into the cloud,
  // anyone could close a week early.
  const cloud = await startApi('2026-12-01T15:00:00Z', c => ({...c, scheduler: {audience: 'https://fs-api.example', serviceAccount: 'fs-scheduler@example.iam.gserviceaccount.com'}}))
  try {
    for (const route of ['ingest', 'score', 'week-close']) {
      const res = await cloud.call('POST', `/internal/${route}`)
      assert.deepEqual([res.status, res.body.code], [401, 'auth/missing_token'], route)
    }
    assert.equal(cloud.logs.filter(l => l.message === 'auth.oidc.bypassed').length, 0)
  } finally {
    await cloud.close()
  }
})

test('a request that does not fit its schema is refused, not trimmed or converted', async () => {
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: '2'}), 400, 'request/invalid')
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2, is_sample: true}), 400, 'request/invalid')
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 3}), 400, 'league/invalid_size')
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2, season_start_date: '2026-12-08'}), 400, 'league/invalid_start')
  await assertRefused(await api.call('GET', '/nothing-here', owner.token), 404, 'request/not_found')
})

test('two people racing for the last seat: one gets it', async () => {
  const l = await league(false)
  // The league is full with owner and friend. Make room by using a four-team league instead.
  const four = (await api.call('POST', '/leagues', owner.token, {name: 'Four', team_name: 'One', size: 4})).body
  const racers = await Promise.all(['a', 'b', 'c', 'd'].map(x => emailUser(`racer-${x}@example.test`)))
  const results = await Promise.all(racers.map((r, i) => api.call('POST', '/leagues/join', r.token, {invite_code: four.invite_code, team_name: `Racer ${i}`})))
  assert.deepEqual(results.map(r => r.status).sort(), [200, 200, 200, 409])
  assert.equal(results.find(r => r.status === 409)!.body.code, 'league/full')
  const teams = await api.deps.db.collection(`leagues/${four.league_id}/teams`).get()
  assert.deepEqual(teams.docs.map(d => d.data().seat).sort(), [0, 1, 2, 3])
  // And the plain refusals of join.
  await assertRefused(await api.call('POST', '/leagues/join', outsider.token, {invite_code: l.invite_code, team_name: 'Three'}), 409, 'league/full')
  await assertRefused(await api.call('POST', '/leagues/join', outsider.token, {invite_code: 'no-such-code', team_name: 'Three'}), 404, 'league/invite_not_found')
})

test('the draft refuses a pick out of turn, a taken city and an early start', async () => {
  const created = (await api.call('POST', '/leagues', owner.token, {name: 'Draft', team_name: 'One', size: 2})).body
  const id = created.league_id
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/start`, owner.token), 409, 'draft/league_not_full')
  await api.call('POST', '/leagues/join', friend.token, {invite_code: created.invite_code, team_name: 'one'.toUpperCase() + '!'})
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/start`, friend.token), 403, 'draft/owner_only')
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/picks`, owner.token, {city_id: 'buffalo'}), 409, 'draft/not_open')
  await api.call('POST', `/leagues/${id}/draft/start`, owner.token)
  const line = await assertRefused(await api.call('POST', `/leagues/${id}/draft/picks`, friend.token, {city_id: 'buffalo'}), 409, 'draft/not_your_turn')
  // The log line alone says whose turn it was.
  assert.deepEqual([line.turn_team_id, line.pick_number, labelsOf(line).league_id], ['team-1', 1, id])
  await api.call('POST', `/leagues/${id}/draft/picks`, owner.token, {city_id: 'buffalo'})
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/picks`, friend.token, {city_id: 'buffalo'}), 409, 'draft/city_unavailable')
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/picks`, friend.token, {city_id: 'honolulu'}), 409, 'draft/city_unavailable') // not in a two-team pool
  await assertRefused(await api.call('POST', `/leagues/${id}/draft/picks`, outsider.token, {city_id: 'denver'}), 403, 'league/not_member')
})

test('a team name already used in the league is refused, whatever the letter case', async () => {
  const created = (await api.call('POST', '/leagues', owner.token, {name: 'Names', team_name: 'Cold Front', size: 2})).body
  await assertRefused(await api.call('POST', '/leagues/join', friend.token, {invite_code: created.invite_code, team_name: 'cold front'}), 409, 'league/team_name_taken')
})

test('the lineup locks at Monday 12:00 Central by the server clock, also before week-close has run', async () => {
  const l = await league()
  const slots = slotsFromRoster(await l.roster('team-1'))
  api.setNow('2026-12-07T17:59:59Z') // 11:59:59 Central
  assert.equal((await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots})).status, 200)
  api.setNow('2026-12-07T18:00:00Z') // noon: locked, though the league still says week 0
  const line = await assertRefused(await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots}), 409, 'lineup/locked')
  assert.deepEqual([labelsOf(line).week, line.locks_at], ['1', '2026-12-07T18:00:00.000Z'])
  // After week-close the same call edits week 2: only next week can change.
  await api.call('POST', '/internal/week-close')
  const saved = await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots})
  assert.deepEqual([saved.status, saved.body.week], [200, 2])
})

test('a lineup must be exactly the team\'s eight cities', async () => {
  const l = await league()
  const mine = slotsFromRoster(await l.roster('team-1')), theirs = await l.roster('team-2')
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots: {...mine, flex: theirs[0]}}), 400, 'lineup/not_your_roster')
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots: {...mine, flex: mine.bench}}), 400, 'lineup/not_your_roster')
  const {bench: _, ...short} = mine
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots: short}), 400, 'request/invalid')
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/lineup`, outsider.token, {slots: mine}), 403, 'league/not_member')
})

test('a free-city swap cannot take a city a team holds, and two teams cannot take the same free city', async () => {
  const l = await league()
  const mine = await l.roster('team-1'), theirs = await l.roster('team-2')
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: mine[0], add_city_id: theirs[0]}), 409, 'swap/city_taken')
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: theirs[0], add_city_id: l.free[0]}), 409, 'swap/not_on_team')
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: mine[0], add_city_id: 'honolulu'}), 409, 'swap/city_taken')
  const race = await Promise.all([
    api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: mine[0], add_city_id: l.free[0]}),
    api.call('POST', `/leagues/${l.id}/swaps`, friend.token, {drop_city_id: theirs[0], add_city_id: l.free[0]}),
  ])
  assert.deepEqual(race.map(r => r.status).sort(), [201, 409])
  const holders = [await l.roster('team-1'), await l.roster('team-2')].filter(r => r.includes(l.free[0]!))
  assert.equal(holders.length, 1)
})

test('undo works until the week locks, and not after a later swap moved the cities', async () => {
  const l = await league()
  const mine = await l.roster('team-1')
  const first = (await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: mine[0], add_city_id: l.free[0]})).body
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps/${first.swap_id}/undo`, friend.token), 403, 'swap/not_yours')
  // A second swap sends the added city away again: the first can no longer be reversed.
  const second = (await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: l.free[0], add_city_id: l.free[1]})).body
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps/${first.swap_id}/undo`, owner.token), 409, 'swap/not_undoable')
  assert.equal((await api.call('POST', `/leagues/${l.id}/swaps/${second.swap_id}/undo`, owner.token)).status, 200)
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps/${second.swap_id}/undo`, owner.token), 409, 'swap/already_undone')
  // Past the lock the first swap is part of a locked lineup.
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps/${first.swap_id}/undo`, owner.token), 409, 'swap/locked')
  await assertRefused(await api.call('POST', `/leagues/${l.id}/swaps/nope/undo`, owner.token), 404, 'swap/not_found')
})

test('a client problem leaves a log line and an event under the client\'s own ref', async () => {
  const anon = await anonymousUser()
  const report = {ref: 'C-ABCD2345', kind: 'api_call_failed', message: 'PUT /lineup returned 409', screen: 'lineup', app_version: '1.0.0', platform: 'ios', api_error_ref: 'R-ABCD2345', detail: 'stack...'}
  const res = await api.call('POST', '/client-problems', anon.token, report)
  assert.deepEqual([res.status, res.body], [202, {ref: 'C-ABCD2345'}])
  const line = api.logs.find(l => l.message === 'client.problem.reported' && labelsOf(l).error_ref === 'C-ABCD2345')!
  assert.deepEqual([line.severity, labelsOf(line).user_id, line.kind, line.screen, line.api_error_ref, line.problem_message, line.detail], ['WARNING', anon.uid, 'api_call_failed', 'lineup', 'R-ABCD2345', 'PUT /lineup returned 409', 'stack...'])
  const event = (await api.events()).find(e => e.event === 'server.client_problem.received' && e.properties.ref === 'C-ABCD2345')!
  assert.deepEqual([event.user_id, event.properties.kind, event.properties.api_error_ref], [anon.uid, 'api_call_failed', 'R-ABCD2345'])
  await assertRefused(await api.call('POST', '/client-problems', anon.token, {...report, ref: 'made-up'}), 400, 'request/invalid')
  await assertRefused(await api.call('POST', '/client-problems', null, report), 401, 'auth/missing_token')
})

test('when the weather source fails, the run says which day failed and why', async () => {
  api.setNow('2027-03-03T15:00:00Z') // no recorded reports for these days
  const before = api.logs.length
  const line = await assertRefused(await api.call('POST', '/internal/ingest'), 502, 'ingest/source_unavailable')
  assert.deepEqual([line.days_requested, line.days_failed, line.source], [8, 8, 'fixtures'])
  const days = api.logs.slice(before).filter(l => l.message === 'ingest.day.failed')
  assert.equal(days.length, 8)
  for (const day of days) {
    assert.equal(day.severity, 'ERROR')
    assert.match(labelsOf(day).error_ref!, /^R-/)
    assert.match(String(day.error_message), /ENOENT/)
    assert.ok(day.date && day.error_stack)
  }
})

test('a station with no report is listed as missing and its city waits: it is not scored as a dry week', async () => {
  const l = await league()
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  // Buffalo's station sends nothing for this window.
  const real = api.deps.climateSource
  api.deps.climateSource = {name: 'fixtures', fetchDay: async date => (await real.fetchDay(date)).filter(r => r.station !== 'KBUF')}
  try {
    await api.deps.db.recursiveDelete(api.deps.db.collection('cities/buffalo/readings'))
    api.setNow('2026-12-14T18:05:00Z')
    const before = api.logs.length
    const run = (await api.call('POST', '/internal/ingest')).body
    assert.deepEqual([run.stations_read, run.stations_missing], [68, 1])
    for (const day of api.logs.slice(before).filter(m => m.message === 'ingest.day.read')) assert.equal(day.missing_station_ids, 'KBUF')
    await api.call('POST', '/internal/week-close')
    const game = (await api.deps.db.doc(`leagues/${l.id}/weeks/1/matchups/m1`).get()).data()!
    const buffalo = [...game.home_slots, ...game.away_slots].find((s: {city_id: string}) => s.city_id === 'buffalo')
    assert.deepEqual([buffalo.points, buffalo.status, buffalo.reason], [null, 'pending', 'No complete report this week'])
  } finally {
    api.deps.climateSource = real
  }
})

test('an analytics outage does not undo the action, and is loud in the log', async () => {
  // The league change is already committed when its event is sent. Failing the request
  // would tell the person their pick failed when it did not.
  const {createTracker} = await import('../../src/track.ts')
  const {createLogger} = await import('../../src/log.ts')
  const lines: {message: string; severity: string; target: string; error_message: string; 'logging.googleapis.com/labels': Record<string, string>}[] = []
  const track = createTracker(api.deps.db, {send: async () => { throw Error('Mixpanel is down') }}, createLogger(l => lines.push(JSON.parse(l))), () => new Date())
  await track('server.score.completed', {request_id: 'req-outage', league_id: 'l1'}, {documents_written: 1})
  assert.deepEqual([lines.length, lines[0]!.message, lines[0]!.severity, lines[0]!.target, lines[0]!.error_message], [1, 'track.failed', 'ERROR', 'sink', 'Mixpanel is down'])
  assert.match(lines[0]!['logging.googleapis.com/labels'].error_ref!, /^R-/)
  // Firestore still has the event.
  assert.ok((await api.events()).some(e => e.request_id === 'req-outage'))
  // A name outside server.<feature>.<action> is a programming error and stops at once.
  await assert.rejects(track('client.page.viewed', {}), /not a server\./)
  await assert.rejects(track('server.scored', {}), /not a server\./)
})
