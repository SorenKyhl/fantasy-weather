// What the API refuses, and what it says when it does. A refusal must give the app a
// stable code, give the person a sentence, and leave a log line and an event that carry
// the same ref, so that a screenshot of the ref is enough to find the cause.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {SLOT_KEYS, slotsFromRoster} from '../../src/game.ts'
import {DEBUG_ACCOUNT_CLAIM} from '../../src/auth.ts'
import {anonymousUser, clearEmulators, emailUser, labelsOf, signIn, startApi} from './support.ts'
import type {LeagueDoc} from '../../src/model.ts'
import type {TestApi, TestUser} from './support.ts'

let api: TestApi
let owner: TestUser, friend: TestUser, outsider: TestUser
let n = 0

before(async () => {
  await clearEmulators()
  // These tests make many leagues with two accounts. The limit has its own test.
  api = await startApi('2026-12-01T15:00:00Z', c => ({...c, maxLeaguesPerPerson: 1000}))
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
  // A team's cities are its lineup for the week it can still change.
  const roster = async (team: string, week = 1): Promise<string[]> => {
    const slots = (await api.deps.db.doc(`leagues/${id}/weeks/${week}/lineups/${team}`).get()).data()!.slots
    return SLOT_KEYS.map(k => slots[k])
  }
  return {id, pool, free: pool.slice(16), roster, invite_code: created.invite_code as string}
}

// The refusal reached the client, the log and the event log under one ref. `event` is
// false only past the cap on refusal events.
async function assertRefused(res: {status: number; body: {code: string; userMessage: string; ref: string}}, status: number, code: string, event = true, on: TestApi = api) {
  assert.deepEqual([res.status, res.body.code], [status, code], JSON.stringify(res.body))
  assert.deepEqual(Object.keys(res.body).sort(), ['code', 'ref', 'userMessage'])
  assert.match(res.body.ref, /^R-[2-9A-HJ-NP-Z]{8}$/)
  assert.ok(res.body.userMessage.length > 0)
  const line = on.logs.find(l => labelsOf(l).error_ref === res.body.ref)
  assert.ok(line, `no log line carries ${res.body.ref}`)
  assert.deepEqual([line.message, line.code, line.status], ['api.request.failed', code, status])
  assert.equal(line.severity, status >= 500 ? 'ERROR' : 'WARNING')
  const found = (await on.events()).find(e => e.properties.ref === res.body.ref)
  assert.equal(Boolean(found), event, `event for ${res.body.ref}`)
  if (found) assert.deepEqual([found.event, found.properties.code, found.request_id], ['server.request.failed', code, labelsOf(line).request_id])
  return line
}

test('a call without a token is refused with code, userMessage and ref', async () => {
  // It leaves a log line and an event: a person whose sign-in broke must be findable in
  // the events, not only in the log.
  await assertRefused(await api.call('POST', '/leagues', null, {name: 'A', team_name: 'B', size: 2}), 401, 'auth/missing_token')
  const line = await assertRefused(await api.call('POST', '/leagues', 'not-a-token', {name: 'A', team_name: 'B', size: 2}), 401, 'auth/invalid_token')
  // The line says why the token was refused, not only that it was.
  assert.match(String(line.error_cause), /token/i)
})

test('every event and log line of a request says which app, build and session sent it', async () => {
  // A server event with no session cannot be put in line with the taps before it, and a
  // failure with no build cannot be tied to a release. The app says it once, in headers.
  const about = {'X-Session-Id': '019b0000-0000-7000-8000-00000000aaaa', 'X-Platform': 'ios', 'X-App-Version': '1.2.0', 'X-App-Build': '57'}
  const expected = {session_id: about['X-Session-Id'], platform: 'ios', app_version: '1.2.0', app_build: '57'}
  const pick = (o: Record<string, unknown>) => ({session_id: o.session_id, platform: o.platform, app_version: o.app_version, app_build: o.app_build})

  const made = await api.call('POST', '/leagues', owner.token, {name: 'Headers', team_name: 'Header Team', size: 2}, about)
  assert.equal(made.status, 201)
  const event = (await api.events()).find(e => e.event === 'server.league.created' && e.league_id === made.body.league_id)!
  assert.deepEqual(pick(event as never), expected)
  const done = api.logs.find(l => l.message === 'api.request.completed' && labelsOf(l).league_id === made.body.league_id)!
  assert.deepEqual(pick(done), expected)

  // A refusal carries them too, with the details that say why: not only that a pick failed.
  const refused = await api.call('POST', `/leagues/${made.body.league_id}/draft/start`, owner.token, {}, about)
  const line = await assertRefused(refused, 409, 'draft/league_not_full')
  const failed = (await api.events()).find(e => e.properties.ref === refused.body.ref)!
  assert.deepEqual(pick(failed as never), expected)
  assert.deepEqual([failed.properties.route, failed.properties.sign_in_provider, failed.properties.teams_joined, line.teams_joined], ['/leagues/:league_id/draft/start', 'password', 1, 1])

  // A header that is not a plain version or id is left out, not stored.
  const odd = await api.call('PUT', '/me', owner.token, {display_name: 'Owner'}, {'X-Platform': '<script>', 'X-App-Version': 'x'.repeat(65)})
  assert.equal(odd.status, 200)
  const renamed = (await api.events()).filter(e => e.event === 'server.user.renamed' && e.user_id === owner.uid).at(-1)!
  assert.deepEqual([renamed.platform, renamed.app_version], [undefined, undefined])
})

test('refusals cannot be used to fill the database: after the cap an account gets the log line only', async () => {
  // Every refusal is an event, and anyone can make an account and send bad requests in a
  // loop. Sixty in ten minutes for one account is far above a person; the log keeps all.
  const noisy = await anonymousUser()
  let last = await api.call('POST', '/leagues', noisy.token, {})
  for (let i = 1; i < 60; i++) last = await api.call('POST', '/leagues', noisy.token, {})
  await assertRefused(last, 403, 'auth/google_required')
  await assertRefused(await api.call('POST', '/leagues', noisy.token, {}), 403, 'auth/google_required', false)
  // Another account still gets its event.
  await assertRefused(await api.call('POST', '/leagues', (await anonymousUser()).token, {}), 403, 'auth/google_required')
})

test('an anonymous account cannot create or join a league: that needs Google', async () => {
  const anon = await anonymousUser()
  // A person who only looks around and taps "Create league" is telemetry too.
  const line = await assertRefused(await api.call('POST', '/leagues', anon.token, {name: 'A', team_name: 'B', size: 2}), 403, 'auth/google_required')
  assert.equal(labelsOf(line).user_id, anon.uid)
  assert.equal(line.sign_in_provider, 'anonymous')
})

test('email and password sign-in is refused where the config does not allow it (a release)', async () => {
  const release = await startApi('2026-12-01T15:00:00Z', c => ({...c, passwordSignIn: 'off'}))
  try {
    const res = await release.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2})
    assert.deepEqual([res.status, res.body.code], [403, 'auth/google_required'])
  } finally {
    await release.close()
  }
})

test('with sign-up closed, only an email account that we marked may play', async () => {
  // In the cloud anyone with the app's API key can make an email and password account.
  // The mark is a claim in the token, which only the project's admin API can set.
  const closed = await startApi('2026-12-01T15:00:00Z', c => ({...c, passwordSignIn: 'our_accounts'}))
  try {
    const create = (token: string) => closed.call('POST', '/leagues', token, {name: `Closed ${++n}`, team_name: 'B', size: 2})
    const stranger = await emailUser('stranger@example.test')
    const refused = await create(stranger.token)
    assert.deepEqual([refused.status, refused.body.code], [403, 'auth/google_required'])
    // The log line says why, so "I cannot sign in" is answered from the logs alone.
    const line = closed.logs.find(l => labelsOf(l).error_ref === refused.body.ref)!
    assert.deepEqual([line.password_sign_in, line.debug_account], ['our_accounts', false])

    await closed.deps.auth.setCustomUserClaims(stranger.uid, {[DEBUG_ACCOUNT_CLAIM]: true})
    const marked = await signIn('stranger@example.test')
    assert.equal((await create(marked.token)).status, 201)
  } finally {
    await closed.close()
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
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 9}), 400, 'league/invalid_size')
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2, season_start_date: '2026-12-08'}), 400, 'league/invalid_start')
  // A season cannot start in the past: its weather would be known at the draft.
  await assertRefused(await api.call('POST', '/leagues', owner.token, {name: 'A', team_name: 'B', size: 2, season_start_date: '2026-11-30'}), 400, 'league/invalid_start')
  // No route, so no sign-in step ran: a log line, no event.
  await assertRefused(await api.call('GET', '/nothing-here', owner.token), 404, 'request/not_found')
})

test('two people racing for the last seat: one gets it', async () => {
  const l = await league(false)
  // The league is full with owner and friend. Make room by using a four-team league instead.
  const four = (await api.call('POST', '/leagues', owner.token, {name: 'Four', team_name: 'One', size: 4})).body
  const racers = await Promise.all(['a', 'b', 'c', 'd'].map(x => emailUser(`racer-${x}@example.test`)))
  const join = (i: number) => api.call('POST', '/leagues/join', racers[i]!.token, {invite_code: four.invite_code, team_name: `Racer ${i}`})
  const results = await Promise.all(racers.map((_, i) => join(i)))
  // Under load Firestore can give up on a racer after its retries. That answer is
  // request/busy, it wrote nothing, and the same request then goes through or finds the
  // league full. What must never happen: four racers in three seats.
  for (const [i, r] of results.entries()) {
    if (r.body.code !== 'request/busy') continue
    assert.equal(r.body.code, 'request/busy')
    results[i] = await join(i)
  }
  assert.deepEqual(results.map(r => r.status).sort(), [200, 200, 200, 409])
  assert.equal(results.find(r => r.status === 409)!.body.code, 'league/full')
  const teams = await api.deps.db.collection(`leagues/${four.league_id}/teams`).get()
  assert.deepEqual(teams.docs.map(d => d.data().seat).sort(), [0, 1, 2, 3])
  // And the plain refusals of join.
  const full = await assertRefused(await api.call('POST', '/leagues/join', outsider.token, {invite_code: l.invite_code, team_name: 'Three'}), 409, 'league/full')
  // The join route has no league in its path: the line still names the league.
  assert.equal(labelsOf(full).league_id, l.id)
  await assertRefused(await api.call('POST', '/leagues/join', outsider.token, {invite_code: 'NOSUCH', team_name: 'Three'}), 404, 'league/invite_not_found')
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
  assert.equal((await api.events()).find(e => e.properties.ref === labelsOf(line).error_ref)!.week, 1)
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
  assert.deepEqual(race.map(r => r.status).sort(), [200, 409])
  const holders = [await l.roster('team-1'), await l.roster('team-2')].filter(r => r.includes(l.free[0]!))
  assert.equal(holders.length, 1)
})

test('an undo is the swap in reverse, under the same rules', async () => {
  const l = await league()
  const mine = await l.roster('team-1')
  const swap = (drop_city_id: string, add_city_id: string, undo?: true) => api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id, add_city_id, undo})
  assert.equal((await swap(mine[0]!, l.free[0]!)).status, 200)
  // A second swap sends the added city away again: the first can no longer be reversed.
  await swap(l.free[0]!, l.free[1]!)
  await assertRefused(await swap(l.free[0]!, mine[0]!, true), 409, 'swap/not_on_team')
  // The second can, and the record says it was an undo.
  const undone = await swap(l.free[1]!, l.free[0]!, true)
  assert.deepEqual([undone.status, undone.body.week], [200, 1])
  const event = (await api.events()).find(e => e.league_id === l.id && e.event === 'server.swap.undone')!
  assert.deepEqual([event.event, event.week, event.properties], ['server.swap.undone', 1, {team_id: 'team-1', drop_city_id: l.free[1], add_city_id: l.free[0]}])
  // Past the lock, week 1 keeps the first swap. The same call now changes week 2 only.
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  assert.equal((await swap(l.free[0]!, mine[0]!, true)).body.week, 2)
  assert.deepEqual([(await l.roster('team-1'))[0], (await l.roster('team-1', 2))[0]], [l.free[0], mine[0]])
})

test('a rename goes through the API, which refuses a taken name and records the change', async () => {
  const l = await league()
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/team`, friend.token, {name: 'ONE'}), 409, 'league/team_name_taken')
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/team`, outsider.token, {name: 'Three'}), 403, 'league/not_member')
  await assertRefused(await api.call('PUT', `/leagues/${l.id}/team`, friend.token, {name: '   '}), 400, 'request/invalid_name')
  // A team may change the letter case of its own name.
  assert.deepEqual((await api.call('PUT', `/leagues/${l.id}/team`, owner.token, {name: ' one '})).body, {league_id: l.id, team_id: 'team-1'})
  assert.equal((await api.deps.db.doc(`leagues/${l.id}/teams/team-1`).get()).data()!.name, 'one')
  const renamed = (await api.events()).find(e => e.league_id === l.id && e.event === 'server.team.renamed')!
  assert.deepEqual([renamed.event, renamed.user_id, renamed.properties], ['server.team.renamed', owner.uid, {team_id: 'team-1'}])
  assert.ok(api.logs.some(m => m.message === 'server.team.renamed' && labelsOf(m).request_id === renamed.request_id))

  // A display name: the person's document is made on the first write, and a later write keeps its leagues.
  const stranger = await emailUser('renamer@example.test')
  assert.equal((await api.call('PUT', '/me', stranger.token, {display_name: 'Ren'})).status, 200)
  assert.deepEqual([(await api.deps.db.doc(`users/${stranger.uid}`).get()).data()!.display_name, (await api.deps.db.doc(`users/${stranger.uid}`).get()).data()!.leagues], ['Ren', {}])
  assert.deepEqual((await api.events()).filter(e => e.user_id === stranger.uid).map(e => e.event), ['server.user.renamed'])
  await api.call('PUT', '/me', owner.token, {display_name: 'The Owner'})
  const me = (await api.deps.db.doc(`users/${owner.uid}`).get()).data()!
  assert.deepEqual([me.display_name, me.leagues[l.id].role, me.leagues[l.id].team_id], ['The Owner', 'owner', 'team-1'])
  await assertRefused(await api.call('PUT', '/me', (await anonymousUser()).token, {display_name: 'Anon'}), 403, 'auth/google_required')
})

test('a client problem leaves a log line and an event under the client\'s own ref', async () => {
  const reporter = await emailUser('reporter@example.test')
  const report = {ref: 'C-ABCD2345', kind: 'api_call_failed', message: 'PUT /lineup returned 409', screen: 'lineup', app_version: '1.0.0', platform: 'ios', api_error_ref: 'R-ABCD2345', detail: 'stack...'}
  const res = await api.call('POST', '/client-problems', reporter.token, report)
  assert.deepEqual([res.status, res.body], [202, {ref: 'C-ABCD2345'}])
  const line = api.logs.find(l => l.message === 'client.problem.reported' && labelsOf(l).error_ref === 'C-ABCD2345')!
  assert.deepEqual([line.severity, labelsOf(line).user_id, line.kind, line.screen, line.api_error_ref, line.problem_message, line.detail], ['WARNING', reporter.uid, 'api_call_failed', 'lineup', 'R-ABCD2345', 'PUT /lineup returned 409', 'stack...'])
  const event = (await api.events()).find(e => e.event === 'server.client_problem.received' && e.properties.ref === 'C-ABCD2345')!
  assert.deepEqual([event.user_id, event.properties.kind, event.properties.api_error_ref], [reporter.uid, 'api_call_failed', 'R-ABCD2345'])
  await assertRefused(await api.call('POST', '/client-problems', reporter.token, {...report, ref: 'made-up'}), 400, 'request/invalid')
  await assertRefused(await api.call('POST', '/client-problems', null, report), 401, 'auth/missing_token')
})

test('problem reports cannot be used to fill the database: every account has a cap, and an anonymous report is an event too', async () => {
  // Anyone can make an anonymous account with the app's public key. If each of its
  // reports were a Firestore write and a Mixpanel call, a loop would cost money.
  const anon = await anonymousUser()
  const report = (ref: string) => ({ref, kind: 'crash', message: 'It stopped'})
  assert.equal((await api.call('POST', '/client-problems', anon.token, report('C-ANQN2345'))).status, 202)
  assert.ok(api.logs.some(l => l.message === 'client.problem.reported' && labelsOf(l).error_ref === 'C-ANQN2345'))
  // A person who only looks around is a person too: their problem is an event.
  assert.equal((await api.events()).find(e => e.properties.ref === 'C-ANQN2345')?.user_id, anon.uid)

  // Twenty in ten minutes for one account; the next is refused and stores no report.
  for (let i = 1; i < 20; i++) assert.equal((await api.call('POST', '/client-problems', anon.token, report('C-ANQN2346'))).status, 202)
  await assertRefused(await api.call('POST', '/client-problems', anon.token, report('C-ANQN2347')), 429, 'problem/too_many')
  assert.equal(api.logs.some(l => l.message === 'client.problem.reported' && labelsOf(l).error_ref === 'C-ANQN2347'), false)
  // Another account is not affected, and the cap ends with its ten minutes.
  assert.equal((await api.call('POST', '/client-problems', owner.token, report('C-QWNR2345'))).status, 202)
  api.setNow('2026-12-01T15:10:01Z')
  assert.equal((await api.call('POST', '/client-problems', anon.token, report('C-ANQN2348'))).status, 202)
  api.setNow('2026-12-01T15:00:00Z')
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
    assert.deepEqual([run.stations_read, run.stations_missing], [71, 1])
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
  const track = createTracker(api.deps.db, {profile: async () => {}, send: async () => { throw Error('Mixpanel is down') }}, createLogger(l => lines.push(JSON.parse(l))), () => new Date())
  await track('server.score.completed', {request_id: 'req-outage', league_id: 'l1'}, {documents_written: 1})
  // The event's own line is there whatever happens to the two writes.
  assert.deepEqual(lines.map(l => [l.message, l.severity]), [['server.score.completed', 'INFO'], ['track.failed', 'ERROR']])
  assert.deepEqual([lines[1]!.target, lines[1]!.error_message], ['sink', 'Mixpanel is down'])
  assert.match(lines[1]!['logging.googleapis.com/labels'].error_ref!, /^R-/)
  // Firestore still has the event.
  assert.ok((await api.events()).some(e => e.request_id === 'req-outage'))
  // A name outside server.<feature>.<action> is a programming error and stops at once.
  await assert.rejects(track('client.page.viewed', {}), /not a server\./)
  await assert.rejects(track('server.scored', {}), /not a server\./)
})

test('a draft that ends after the planned start moves the season to the next Monday', async () => {
  // Otherwise week 1 would be played with draft-order lineups nobody could change, on
  // weather already known at the draft.
  api.setNow('2026-12-01T15:00:00Z')
  const created = (await api.call('POST', '/leagues', owner.token, {name: 'Late draft', team_name: 'One', size: 2})).body
  await api.call('POST', '/leagues/join', friend.token, {invite_code: created.invite_code, team_name: 'Two'})
  assert.equal(created.season_start_date, '2026-12-07')
  api.setNow('2026-12-08T15:00:00Z') // Tuesday after the planned start
  await api.call('POST', `/leagues/${created.league_id}/draft/start`, owner.token)
  const pool: string[] = (await api.deps.db.doc(`leagues/${created.league_id}`).get()).data()!.city_ids
  for (let i = 0; i < 16; i++) await api.call('POST', `/leagues/${created.league_id}/draft/picks`, [owner, friend, friend, owner][i % 4]!.token, {city_id: pool[i]})
  const league = (await api.deps.db.doc(`leagues/${created.league_id}`).get()).data()!
  const week1 = (await api.deps.db.doc(`leagues/${created.league_id}/weeks/1`).get()).data()!
  assert.deepEqual([league.status, league.season_start_date, week1.start_date, week1.locks_at.toDate().toISOString()], ['active', '2026-12-14', '2026-12-14', '2026-12-14T18:00:00.000Z'])
  // Week 1 can still be set.
  const slots = (await api.deps.db.doc(`leagues/${created.league_id}/weeks/1/lineups/team-1`).get()).data()!.slots
  assert.deepEqual((await api.call('PUT', `/leagues/${created.league_id}/lineup`, owner.token, {slots})).body.week, 1)
})

test('a score run that started before week-close does not write its stale scores over the final week', async () => {
  const {loadReadings, scoreLeague} = await import('../../src/score.ts')
  const l = await league()
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  api.setNow('2026-12-14T18:05:00Z')
  await api.call('POST', '/internal/ingest')
  // The score run reads the league in week 1 ...
  const stale = (await api.deps.db.collection('leagues').where('invite_code', '==', l.invite_code).get()).docs[0]!
  const readings = await loadReadings(api.deps.db, '2026-12-07', '2026-12-13')
  // ... week-close makes week 1 final ...
  await api.call('POST', '/internal/week-close')
  // ... and then the score run reaches its write.
  const result = await scoreLeague(api.deps, {id: l.id, data: stale.data() as LeagueDoc}, readings, 'req-stale')
  assert.equal(result.documents_written, 0)
  assert.equal((await api.deps.db.doc(`leagues/${l.id}/weeks/1/matchups/m1`).get()).data()!.status, 'final')
  assert.equal((await api.deps.db.doc(`leagues/${l.id}/standings/current`).get()).data()!.through_week, 1)
  const line = api.logs.find(m => m.message === 'score.league.skipped' && labelsOf(m).request_id === 'req-stale')!
  assert.deepEqual([line.severity, labelsOf(line).league_id], ['WARNING', l.id])
})

test('one league with bad data fails loud and does not stop the other leagues', async () => {
  const good = await league(), bad = await league()
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  const lineup = api.deps.db.doc(`leagues/${bad.id}/weeks/1/lineups/team-1`)
  const slots = (await lineup.get()).data()!.slots
  await lineup.update({'slots.flex': 'atlantis'})
  try {
    api.setNow('2026-12-10T15:00:00Z')
    await api.call('POST', '/internal/ingest')
    const before = api.logs.length
    const line = await assertRefused(await api.call('POST', '/internal/score'), 500, 'run/leagues_failed')
    assert.equal(line.leagues_failed, 1)
    const failed = api.logs.slice(before).filter(m => m.message === 'score.league.failed')
    assert.deepEqual(failed.map(m => [m.severity, labelsOf(m).league_id, labelsOf(m).week]), [['ERROR', bad.id, '1']])
    assert.match(String(failed[0]!.error_message), /atlantis/)
    assert.match(labelsOf(failed[0]!).error_ref!, /^R-/)
    // The failure is an event too, under the ref of its log line.
    const problem = (await api.events()).find(e => e.properties.ref === labelsOf(failed[0]!).error_ref)!
    assert.deepEqual([problem.event, problem.league_id, problem.week, problem.properties.name, problem.properties.severity], ['server.problem.recorded', bad.id, 1, 'score.league.failed', 'error'])
    assert.match(String(problem.properties.error_message), /atlantis/)
    // The good league was scored in the same run, and the run still left its summary.
    assert.equal((await api.deps.db.doc(`leagues/${good.id}/weeks/1/matchups/m1`).get()).data()!.status, 'live')
    assert.ok(api.logs.slice(before).some(m => m.message === 'server.score.completed' && m.leagues_failed === 1))
  } finally {
    await lineup.update({slots})
  }
})

test('week-close runs every hour and moves a league only at its Monday noon', async () => {
  // The scheduler calls it hourly, so one failed call costs an hour and not a week. That
  // is safe only if every other hour changes nothing.
  const l = await league()
  const week = async () => (await api.deps.db.doc(`leagues/${l.id}`).get()).data()!.current_week
  const close = async (at: string) => {
    api.setNow(at)
    const res = await api.call('POST', '/internal/week-close')
    assert.equal(res.status, 200, JSON.stringify(res.body))
    return res.body.weeks_opened as number
  }
  assert.deepEqual([await close('2026-12-07T17:00:00Z'), await week()], [0, 0]) // 11:00 Central
  assert.ok(await close('2026-12-07T18:00:00Z') >= 1) // noon (other leagues of this file move too)
  assert.equal(await week(), 1)
  for (const hour of ['2026-12-07T19:00:00Z', '2026-12-10T06:00:00Z', '2026-12-14T17:00:00Z']) assert.deepEqual([await close(hour), await week()], [0, 1], hour)
  // A run that was missed for hours catches up at the next one.
  await close('2026-12-14T23:00:00Z')
  assert.equal(await week(), 2)
})

test('a final week never changes: a report corrected after week-close moves no score', async () => {
  // Michael's ruling. A person must not see last week's result change days later.
  const l = await league()
  api.setNow('2026-12-07T18:05:00Z')
  await api.call('POST', '/internal/week-close')
  api.setNow('2026-12-14T18:05:00Z')
  await api.call('POST', '/internal/ingest')
  await api.call('POST', '/internal/week-close')
  const game = api.deps.db.doc(`leagues/${l.id}/weeks/1/matchups/m1`), table = api.deps.db.doc(`leagues/${l.id}/standings/current`)
  const before = [(await game.get()).data()!, (await table.get()).data()!]
  assert.equal(before[0]!.status, 'final')
  // The source corrects a day of week 1 for a city that started: two feet of rain.
  const starter: string = before[0]!.home_slots[0].city_id
  const reading = api.deps.db.doc(`cities/${starter}/readings/2026-12-10`), original = (await reading.get()).data()!
  await reading.update({precip_in: 24})
  try {
    assert.equal((await api.call('POST', '/internal/score')).status, 200)
    assert.deepEqual([(await game.get()).data()!, (await table.get()).data()!], before)
  } finally {
    await reading.set(original)
  }
})

test('an invite code is short, forgiving to type, and cannot be guessed at speed', async () => {
  // People read the code aloud and type it on a phone. Six characters would be easy to
  // guess by machine, so wrong codes are counted for each account.
  const created = (await api.call('POST', '/leagues', owner.token, {name: 'Codes', team_name: 'One', size: 4})).body
  assert.match(created.invite_code, /^[2-9A-HJKMNP-Z]{6}$/)
  const guesser = await emailUser('guesser@example.test'), typist = await emailUser('typist@example.test')
  const join = (user: TestUser, invite_code: string) => api.call('POST', '/leagues/join', user.token, {invite_code, team_name: `Team ${user.uid.slice(0, 6)}`})

  // Lower case, a space and a hyphen are what a person types or a message app adds.
  const typed = ` ${created.invite_code.slice(0, 3).toLowerCase()}-${created.invite_code.slice(3).toLowerCase()} `
  assert.equal((await join(typist, typed)).status, 200)

  api.setNow('2026-12-01T15:00:00Z')
  for (let i = 0; i < 5; i++) await assertRefused(await join(guesser, `WRONG${i + 2}`), 404, 'league/invite_not_found')
  // The sixth try is refused even with the right code, and says how long to wait.
  const limited = await assertRefused(await join(guesser, created.invite_code), 429, 'league/too_many_attempts')
  assert.equal(limited.retry_after_s, 600)
  api.setNow('2026-12-01T15:10:01Z')
  assert.equal((await join(guesser, created.invite_code)).status, 200)
  api.setNow('2026-12-01T15:00:00Z')
  // Many guesses sent at the same instant count one by one. If each read the count before
  // any wrote it, all of them would be allowed.
  const burst = await emailUser('burst@example.test')
  const answers = await Promise.all(Array.from({length: 8}, (_, i) => join(burst, `WRQNG${i + 2}`)))
  const kinds = answers.map(a => a.body.code)
  assert.deepEqual(kinds.filter(k => !['league/invite_not_found', 'league/too_many_attempts', 'request/busy'].includes(k)), [])
  const counted = kinds.filter(k => k === 'league/invite_not_found').length
  assert.ok(counted <= 5, `${counted} wrong codes were answered as "not found"`)
  assert.equal((await api.deps.db.doc(`join_attempts/${burst.uid}`).get()).data()!.failed_at.length, counted)
})

test('a person can be in five leagues at most', async () => {
  // Each league is documents and hourly work. Without a limit one account could make thousands.
  const limited = await startApi('2026-12-01T15:00:00Z')
  try {
    const keen = await emailUser('keen@example.test')
    const create = () => limited.call('POST', '/leagues', keen.token, {name: `Keen ${++n}`, team_name: 'Mine', size: 2})
    const made = []
    for (let i = 0; i < 5; i++) made.push((await create()).body)
    assert.deepEqual(made.map(m => typeof m.league_id), Array(5).fill('string'))
    const sixth = await create()
    assert.deepEqual([sixth.status, sixth.body.code], [409, 'league/too_many_leagues'])
    // Joining counts the same as making one.
    const host = await emailUser('host@example.test')
    const other = (await limited.call('POST', '/leagues', host.token, {name: `Other ${++n}`, team_name: 'One', size: 2})).body
    const join = () => limited.call('POST', '/leagues/join', keen.token, {invite_code: other.invite_code, team_name: 'Two'})
    assert.equal((await join()).body.code, 'league/too_many_leagues')
    // Leaving one makes room.
    assert.equal((await limited.call('DELETE', `/leagues/${made[0].league_id}/membership`, keen.token)).status, 200)
    assert.equal((await join()).status, 200)
  } finally {
    await limited.close()
  }
})

test('a profile picture goes through the API, which keeps it small and a real image', async () => {
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(2000, 7)])
  const put = (image: Buffer | string) => api.call('PUT', '/me/photo', friend.token, {image_base64: typeof image === 'string' ? image : image.toString('base64')})
  const profile = async () => (await api.deps.db.doc(`profiles/${friend.uid}`).get()).data()

  const set = await put(jpeg)
  assert.deepEqual([set.status, set.body], [200, {content_type: 'image/jpeg', bytes: 2004}])
  const stored = await profile()
  assert.deepEqual([stored!.content_type, Buffer.compare(stored!.photo, jpeg)], ['image/jpeg', 0])
  // The event records that it happened, not the picture.
  const event = (await api.events()).find(e => e.event === 'server.user.photo_set')!
  assert.deepEqual([event.user_id, event.properties], [friend.uid, {content_type: 'image/jpeg', bytes: 2004}])

  // A file that only claims to be an image, and one that is too large for an avatar.
  await assertRefused(await put(Buffer.from('<html>not a picture</html>')), 400, 'photo/invalid_type')
  await assertRefused(await put(Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(41 * 1024)])), 413, 'photo/too_large')
  assert.equal(Buffer.compare((await profile())!.photo, jpeg), 0) // the refused ones changed nothing

  // The character a person chose is theirs with or without a picture.
  const chosen = await api.call('PUT', '/me/character', friend.token, {character: 'yeti'})
  assert.deepEqual([chosen.status, chosen.body, (await profile())!.character], [200, {character: 'yeti'}, 'yeti'])
  await assertRefused(await api.call('PUT', '/me/character', friend.token, {character: 'dragon'}), 400, 'profile/invalid_character')

  // Ten picture changes in ten minutes: each one is up to 40 KB written.
  let last = set
  for (let i = 0; i < 10 && last.status === 200; i++) last = await put(jpeg)
  await assertRefused(last, 429, 'photo/too_many')

  assert.equal((await api.call('DELETE', '/me/photo', friend.token)).status, 200)
  const removed = (await profile())!
  assert.deepEqual([removed.photo, removed.content_type, removed.character], [undefined, undefined, 'yeti'])
})

test('a result that a person has looked at stays looked at, on every phone', async () => {
  // The app shows "your result is in" once. The mark lives with the membership, so a
  // second phone or a reinstall does not show it again.
  const l = await league()
  const seen = (week: number) => api.call('PUT', `/leagues/${l.id}/seen`, owner.token, {week})
  const stored = async () => (await api.deps.db.doc(`leagues/${l.id}/members/${owner.uid}`).get()).data()!.last_seen_result_week
  // No week is final before the season begins.
  await assertRefused(await seen(1), 400, 'seen/week_not_final')

  await api.deps.db.doc(`leagues/${l.id}`).update({current_week: 3})
  assert.deepEqual((await seen(2)).body, {league_id: l.id, week: 2, last_seen_result_week: 2})
  // An old phone that reports week 1 later does not move the mark back.
  assert.deepEqual((await seen(1)).body, {league_id: l.id, week: 1, last_seen_result_week: 2})
  assert.equal(await stored(), 2)
  await assertRefused(await seen(3), 400, 'seen/week_not_final') // week 3 is in play
  const event = (await api.events()).find(e => e.event === 'server.result.seen' && e.league_id === l.id && e.week === 1)!
  assert.deepEqual([event.user_id, event.week, event.properties.last_seen_result_week], [owner.uid, 1, 2])
  // This league was moved to week 3 by hand and has no lineups there: take it back, so a later score run does not fail on it.
  await api.deps.db.doc(`leagues/${l.id}`).update({current_week: 0})
})

test('next week has its projection at once after the draft, a lineup save and a swap', async () => {
  // The app shows the projection beside the lineup a person just changed. Waiting for the
  // hourly score run would show old numbers, or none after a draft.
  const l = await league()
  const game = async () => (await api.deps.db.doc(`leagues/${l.id}/weeks/1/matchups/m1`).get()).data()!
  const drafted = await game()
  const mine = drafted.home_team_id === 'team-1' ? 'home' : 'away'
  assert.equal(drafted.status, 'upcoming')
  assert.deepEqual(drafted[`${mine}_slots`].map((s: {city_id: string}) => s.city_id), (await l.roster('team-1')).slice(0, 7))
  assert.ok(drafted.home_projected_points > 0 && drafted.home_win_chance >= 1 && drafted.home_win_chance <= 99)
  // The city that sits out shows what it would score, and counts in no total.
  assert.equal(drafted[`${mine}_bench`].city_id, (await l.roster('team-1'))[7])
  assert.equal(typeof drafted[`${mine}_bench`].projected_points, 'number')

  // Save: the bench city and the flex city change places.
  const before = await l.roster('team-1')
  const order = [...before.slice(0, 6), before[7]!, before[6]!]
  assert.equal((await api.call('PUT', `/leagues/${l.id}/lineup`, owner.token, {slots: slotsFromRoster(order)})).status, 200)
  const saved = await game()
  assert.deepEqual([saved[`${mine}_slots`][6].city_id, saved[`${mine}_bench`].city_id], [before[7], before[6]])

  // Swap: the new city is in the game document, with its projection.
  assert.equal((await api.call('POST', `/leagues/${l.id}/swaps`, owner.token, {drop_city_id: before[0], add_city_id: l.free[0]})).status, 200)
  const swapped = await game()
  assert.equal(swapped[`${mine}_slots`][0].city_id, l.free[0])
  assert.equal(swapped[`${mine}_projected_points`], Math.round(swapped[`${mine}_slots`].reduce((sum: number, s: {projected_points: number | null}) => sum + (s.projected_points ?? 0), 0) * 100) / 100)

  // The routes wrote what the score run would write: that run then changes nothing here.
  assert.equal((await api.call('POST', '/internal/score')).status, 200)
  assert.deepEqual((await game()).updated_at, swapped.updated_at)
})

test('a person can leave a league before its draft, and the seat is free again', async () => {
  // Someone who joined the wrong league, or changed their mind, must not block a seat
  // that the owner wants to give to a friend.
  const third = await emailUser('third@example.test')
  const created = (await api.call('POST', '/leagues', owner.token, {name: `Lobby ${++n}`, team_name: 'One', size: 4})).body
  const id: string = created.league_id, db = api.deps.db
  const join = (who: {token: string}, team_name: string) => api.call('POST', '/leagues/join', who.token, {invite_code: created.invite_code, team_name})
  const leave = (who: {token: string}) => api.call('DELETE', `/leagues/${id}/membership`, who.token)
  const seats = async () => (await db.collection(`leagues/${id}/teams`).get()).docs.map(d => [d.id, d.data().owner_uid])
  await join(friend, 'Two')
  await join(third, 'Three')

  // The middle seat leaves: member, team and the entry in their own list go.
  const left = await leave(friend)
  assert.deepEqual([left.status, left.body], [200, {league_id: id, team_id: 'team-2', league_deleted: false, new_owner_uid: null}])
  assert.deepEqual(await seats(), [['team-1', owner.uid], ['team-3', third.uid]])
  assert.equal((await db.doc(`leagues/${id}/members/${friend.uid}`).get()).exists, false)
  assert.equal((await db.doc(`users/${friend.uid}`).get()).data()!.leagues[id], undefined)
  await assertRefused(await leave(friend), 403, 'league/not_member')
  // The freed seat is the one the next person gets, as a member.
  api.setNow('2026-12-01T15:01:00Z') // the test clock stands still: this join is later than the third person's
  assert.equal((await join(friend, 'Two again')).body.team_id, 'team-2')

  // The owner leaves: the member who joined first owns the league now, so it can still start.
  const ownerLeft = await leave(owner)
  assert.deepEqual([ownerLeft.body.league_deleted, ownerLeft.body.new_owner_uid], [false, third.uid])
  assert.equal((await db.doc(`leagues/${id}/members/${third.uid}`).get()).data()!.role, 'owner')
  assert.equal((await db.doc(`users/${third.uid}`).get()).data()!.leagues[id].role, 'owner')
  // A person who takes the first seat later is not a second owner.
  assert.equal((await join(owner, 'One back')).body.team_id, 'team-1')
  assert.equal((await db.doc(`leagues/${id}/members/${owner.uid}`).get()).data()!.role, 'member')
  const event = (await api.events()).find(e => e.event === 'server.league.left' && e.league_id === id && e.user_id === owner.uid)!
  assert.deepEqual(event.properties, {team_id: 'team-1', league_deleted: false, new_owner_uid: third.uid})

  // The last person out takes the league and its invite code with them.
  await leave(owner)
  await leave(friend)
  assert.deepEqual((await leave(third)).body.league_deleted, true)
  assert.equal((await db.doc(`leagues/${id}`).get()).exists, false)
  assert.equal((await db.doc(`invite_codes/${created.invite_code}`).get()).exists, false)
  assert.deepEqual(await seats(), [])
  await assertRefused(await join(friend, 'Late'), 404, 'league/invite_not_found')
  api.setNow('2026-12-01T15:00:00Z')
})

test('after the draft starts nobody can leave: the team is part of the schedule', async () => {
  const l = await league()
  const line = await assertRefused(await api.call('DELETE', `/leagues/${l.id}/membership`, friend.token), 409, 'league/leave_after_draft')
  assert.equal(line.league_status, 'active')
  assert.equal((await api.deps.db.doc(`leagues/${l.id}/members/${friend.uid}`).get()).exists, true)
})

test('the app sends its events to the API, which stores each one once and keeps them small', async () => {
  // Client events used to be direct Firestore writes, where nothing can limit how many an
  // account writes. Through the API they get a schema, a cap, a log line and the analytics sink.
  const anon = await anonymousUser()
  const event = (n: number, over: object = {}) => ({event_id: `019b0000-0000-7000-8000-0000000002${String(n).padStart(2, '0')}`, event: 'client.page.viewed', session_id: 's1', properties: {screen: 'league', count: n, ok: true}, ...over})
  const send = (events: object[], who = anon) => api.call('POST', '/events', who.token, {events})

  const first = await send([event(1), event(2, {league_id: 'l1', week: 3, platform: 'ios', app_version: '1.0.0+1'})])
  assert.deepEqual([first.status, first.body], [202, {stored: 2, duplicates: 0}])
  const stored = (await api.events()).find(e => e.event_id === event(2).event_id)!
  // The server decides who sent it and when: the app cannot write another person's event.
  assert.deepEqual([stored.source, stored.user_id, stored.session_id, stored.league_id, stored.week, stored.platform, stored.properties], ['client', anon.uid, 's1', 'l1', 3, 'ios', {screen: 'league', count: 2, ok: true}])
  assert.ok(api.logs.some(l => l.message === 'client.page.viewed' && l.event_id === event(1).event_id && labelsOf(l).user_id === anon.uid))
  assert.ok(api.sinkEvents().some(e => e.event_id === event(1).event_id && e.source === 'client'))

  // A batch sent again after a lost answer stores nothing twice.
  const sinkBefore = api.sinkEvents().length
  assert.deepEqual((await send([event(2), event(3)])).body, {stored: 1, duplicates: 1})
  assert.equal(api.sinkEvents().length, sinkBefore + 1)

  // Not an event of the app, too large, nested, or with a field the app may not set.
  for (const bad of [event(4, {event: 'server.score.completed'}), event(5, {properties: {note: 'x'.repeat(1001)}}), event(6, {properties: {deep: {a: 1}}}), event(7, {user_id: 'someone-else'}), event(8, {event_id: 'not-a-uuid'})])
    await assertRefused(await send([event(9), bad]), 400, 'request/invalid')
  assert.equal((await api.events()).some(e => e.event_id === event(9).event_id), false) // one bad event refuses the batch
  await assertRefused(await send(Array.from({length: 21}, (_, i) => event(30 + i))), 400, 'request/invalid')
  await assertRefused(await api.call('POST', '/events', null, {events: [event(10)]}), 401, 'auth/missing_token')

  // The cap counts events, not batches: 3,000 in ten minutes for one account. An app that
  // sends a small batch every few seconds never reaches it; a loop does.
  const loud = await anonymousUser()
  const full = Array.from({length: 20}, (_, i) => event(70 + i))
  for (let round = 0; round < 15; round++) {
    const answers = await Promise.all(Array.from({length: 10}, () => send(full, loud)))
    assert.deepEqual(answers.map(a => a.status), Array(10).fill(202))
  }
  // The refusal says how many events were lost, in the log line and in the event.
  const dropped = await send([event(61), event(62)], loud)
  const line = await assertRefused(dropped, 429, 'events/too_many')
  assert.equal(line.events_dropped, 2)
  assert.equal((await api.events()).find(e => e.properties.ref === dropped.body.ref)!.properties.events_dropped, 2)
  assert.equal((await send([event(11)])).status, 202) // another account is not affected
})

test('the native globe\'s events fit: positions as decimal numbers, flags as true or false', async () => {
  // The globe reports each gesture with where the camera was before and after. If the
  // schema refused a negative longitude or a 24-key event, every gesture would be lost.
  const anon = await anonymousUser()
  const gesture = {kind: 'pinch', target: 'bar', city_id: 'cheyenne', duration_ms: 412, fingers: 2,
    start_lat: 41.14, start_lon: -104.82, start_zoom: 1.5, start_tilt: 0, start_bearing: -12.25,
    end_lat: 41.2, end_lon: -104.9, end_zoom: 2.75, end_tilt: 30.5, end_bearing: 0,
    rubber_band: false, cancelled: false, duel: false, pinch_exit: true, coast: false, panned: false, pinched: true, tilted: false, rotated: false}
  const budget = {duration_ms: 10000, frames: 1187, over_budget: 9, missed: 2, requested_hz: 120, gpu_ms: 3.4, max_ms: 21.7, thermal: 'fair'}
  const res = await api.call('POST', '/events', anon.token, {events: [
    {event_id: '019b0000-0000-7000-8000-0000000005aa', event: 'client.globe.gesture', session_id: 's', properties: gesture},
    {event_id: '019b0000-0000-7000-8000-0000000005ab', event: 'client.globe.frame_budget', session_id: 's', properties: budget},
  ]})
  assert.deepEqual([res.status, res.body], [202, {stored: 2, duplicates: 0}])
  assert.deepEqual((await api.events()).find(e => e.event_id === '019b0000-0000-7000-8000-0000000005aa')!.properties, gesture)
})

test('the analytics tool knows who a person is: a profile under the same id as their events', async () => {
  // An event says what happened. To answer "who had this problem" Michael needs the
  // person's email and name beside it, and what they play.
  api.setNow('2026-12-01T15:00:00Z')
  const ann = await emailUser('ann-profile@example.test')
  const mine = () => api.sinkProfiles().filter(p => p.profile_of === ann.uid)
  await api.call('PUT', '/me', ann.token, {display_name: 'Ann P'})
  assert.deepEqual(mine().at(-1), {profile_of: ann.uid,
    set: {$email: 'ann-profile@example.test', $name: 'Ann P', sign_in_provider: 'password', leagues_count: 0, league_ids: [], team_names: []},
    set_once: {$created: '2026-12-01T15:00:00.000Z'}}) // the first time the API saw her, by the server clock

  // What changes the profile sends it again at once; a tap does not, within the hour.
  const created = (await api.call('POST', '/leagues', ann.token, {name: 'Profile League', team_name: 'Ann Team', size: 2})).body
  assert.deepEqual([mine().at(-1)!.set.league_ids, mine().at(-1)!.set.team_names], [[created.league_id], ['Ann Team']])
  const sent = mine().length
  await api.call('POST', '/events', ann.token, {events: [{event_id: '019b0000-0000-7000-8000-0000000004aa', event: 'client.ui.tapped', session_id: 's', properties: {}}]})
  assert.equal(mine().length, sent)
  assert.ok(api.logs.some(l => l.message === 'profile.refreshed' && labelsOf(l).user_id === ann.uid))

  // An anonymous person gets a profile too, on their first batch of events: no email, no name.
  const anon = await anonymousUser()
  await api.call('POST', '/events', anon.token, {events: [{event_id: '019b0000-0000-7000-8000-0000000004ab', event: 'client.page.viewed', session_id: 's', properties: {}}]})
  assert.deepEqual(api.sinkProfiles().find(p => p.profile_of === anon.uid)!.set, {sign_in_provider: 'anonymous', leagues_count: 0, league_ids: [], team_names: []})
  // Never in a profile: the invite code.
  assert.equal(JSON.stringify(mine()).includes(created.invite_code), false)
})

test('every route leaves an event and a log line, when it works and when it refuses', async () => {
  // Michael's rule: every action is recorded, for debugging. A new route that forgets its
  // event, or a refusal that only the log knows, fails here: the list of routes comes from
  // the server itself, and a route with no case in the table below is a failure.
  const stranger = await emailUser('cover-stranger@example.test')
  const l = await league(false), spare = await league(false)
  const at = `/leagues/${l.id}`
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 7)]).toString('base64')
  const clientEvent = {event_id: '019b0000-0000-7000-8000-0000000003aa', event: 'client.ui.tapped', session_id: 's-cover', properties: {control: 'tab.week'}}
  const cloud = await startApi('2026-12-01T15:00:00Z', c => ({...c, scheduler: {audience: 'https://fs-api.example', serviceAccount: 'fs-scheduler@example.iam.gserviceaccount.com'}}))
  type Res = Awaited<ReturnType<TestApi['call']>>
  // A refusal: a stranger who sends nothing useful. `not_member` where the route takes no body.
  const invalid = (method: string, path: string) => ({refused: () => api.call(method, path, stranger.token, {}), refusal: [400, 'request/invalid'] as const})
  const notMember = (method: string, path: string) => ({refused: () => api.call(method, path, stranger.token), refusal: [403, 'league/not_member'] as const})
  const scheduler = (path: string, event: string) => ({ok: () => api.call('POST', path), event, refused: () => cloud.call('POST', path), refusal: [401, 'auth/missing_token'] as const, on: cloud})

  // In the order a season runs, because each step needs the one before it.
  const cases: Record<string, {ok: () => Promise<Res>; event: string | null; refused?: () => Promise<Res>; refusal?: readonly [number, string]; on?: TestApi; before?: () => Promise<unknown>; after?: () => Promise<unknown>}> = {
    // A health check is asked for by machines, many times a minute: a log line, no event.
    'GET /health': {ok: () => api.call('GET', '/health'), event: null},
    'POST /leagues': {ok: () => api.call('POST', '/leagues', owner.token, {name: 'Cover', team_name: 'One', size: 2}), event: 'server.league.created', ...invalid('POST', '/leagues')},
    'POST /leagues/join': {ok: () => api.call('POST', '/leagues/join', outsider.token, {invite_code: spare.invite_code, team_name: 'Three'}), event: 'server.league.joined', ...invalid('POST', '/leagues/join'),
      before: () => api.call('DELETE', `/leagues/${spare.id}/membership`, friend.token)},
    'DELETE /leagues/:league_id/membership': {ok: () => api.call('DELETE', `/leagues/${spare.id}/membership`, outsider.token), event: 'server.league.left', ...notMember('DELETE', `${at}/membership`)},
    'PUT /leagues/:league_id/team': {ok: () => api.call('PUT', `${at}/team`, owner.token, {name: 'Cover One'}), event: 'server.team.renamed', ...invalid('PUT', `${at}/team`)},
    'PUT /leagues/:league_id/size': {ok: () => api.call('PUT', `${at}/size`, owner.token, {size: 2}), event: 'server.league.resized', ...invalid('PUT', `${at}/size`)},
    'POST /leagues/:league_id/draft/start': {ok: () => api.call('POST', `${at}/draft/start`, owner.token), event: 'server.draft.started', ...notMember('POST', `${at}/draft/start`)},
    'POST /leagues/:league_id/draft/picks': {ok: () => api.call('POST', `${at}/draft/picks`, owner.token, {city_id: l.pool[0]}), event: 'server.draft.picked', ...invalid('POST', `${at}/draft/picks`),
      after: async () => { for (let i = 1; i < 16; i++) await api.call('POST', `${at}/draft/picks`, [owner, friend, friend, owner][i % 4]!.token, {city_id: l.pool[i]}) }},
    'PUT /leagues/:league_id/lineup': {ok: async () => api.call('PUT', `${at}/lineup`, owner.token, {slots: slotsFromRoster(await l.roster('team-1'))}), event: 'server.lineup.saved', ...invalid('PUT', `${at}/lineup`)},
    'POST /leagues/:league_id/swaps': {ok: async () => api.call('POST', `${at}/swaps`, owner.token, {drop_city_id: (await l.roster('team-1'))[0], add_city_id: l.free[0]}), event: 'server.swap.made', ...invalid('POST', `${at}/swaps`)},
    // A week is final only after week-close. The league is put in week 3 by hand for this call and taken back.
    'PUT /leagues/:league_id/seen': {ok: () => api.call('PUT', `${at}/seen`, owner.token, {week: 2}), event: 'server.result.seen', ...invalid('PUT', `${at}/seen`),
      before: () => api.deps.db.doc(`leagues/${l.id}`).update({current_week: 3}), after: () => api.deps.db.doc(`leagues/${l.id}`).update({current_week: 0})},
    'PUT /me': {ok: () => api.call('PUT', '/me', owner.token, {display_name: 'Owner'}), event: 'server.user.renamed', ...invalid('PUT', '/me')},
    'PUT /me/character': {ok: () => api.call('PUT', '/me/character', owner.token, {character: 'yeti'}), event: 'server.user.character_set', ...invalid('PUT', '/me/character')},
    'PUT /me/photo': {ok: () => api.call('PUT', '/me/photo', owner.token, {image_base64: jpeg}), event: 'server.user.photo_set', ...invalid('PUT', '/me/photo')},
    'DELETE /me/photo': {ok: () => api.call('DELETE', '/me/photo', owner.token), event: 'server.user.photo_removed', refused: () => api.call('DELETE', '/me/photo', 'not-a-token'), refusal: [401, 'auth/invalid_token']},
    'POST /team-names/suggest': {ok: () => api.call('POST', '/team-names/suggest', owner.token, {}), event: 'server.team_name.suggested',
      refused: () => api.call('POST', '/team-names/suggest', owner.token, {name: 7}), refusal: [400, 'request/invalid']},
    'POST /client-problems': {ok: () => api.call('POST', '/client-problems', owner.token, {ref: 'C-CQVR2345', kind: 'crash', message: 'It stopped'}), event: 'server.client_problem.received', ...invalid('POST', '/client-problems')},
    'POST /events': {ok: () => api.call('POST', '/events', owner.token, {events: [clientEvent]}), event: 'client.ui.tapped', ...invalid('POST', '/events')},
    'POST /internal/ingest': {...scheduler('/internal/ingest', 'server.ingest.completed'), before: async () => api.setNow('2026-12-10T15:00:00Z')},
    'POST /internal/score': scheduler('/internal/score', 'server.score.completed'),
    'POST /internal/week-close': scheduler('/internal/week-close', 'server.week_close.completed'),
    'POST /internal/weather-maps': scheduler('/internal/weather-maps', 'server.weather_maps.completed'),
    // A picture download, by any phone, many times: a log line, no event. The route exists on the emulator only.
    'GET /weather-maps/files/:layer/:file': {ok: async () => api.call('GET', new URL((await api.deps.db.doc('weather_maps/lightning').get()).data()!.url).pathname), event: null,
      refused: () => api.call('GET', '/weather-maps/files/radar/nothing.png'), refusal: [404, 'weather_maps/not_found']},
  }
  try {
    assert.deepEqual(Object.keys(cases).sort(), api.routes.filter(r => !r.startsWith('HEAD ')).sort())

    for (const [route, c] of Object.entries(cases)) {
      const [method, url] = route.split(' ') as [string, string]
      await c.before?.()
      const res = await c.ok()
      assert.ok(res.status >= 200 && res.status < 300, `${route}: ${JSON.stringify(res.body)}`)
      const line = api.logs.findLast(m => m.message === 'api.request.completed' && m.method === method && m.route === url)
      assert.ok(line, `${route}: no api.request.completed line`)
      if (c.event) {
        // The event and the request line carry one request id: from either you find the other.
        const request_id = labelsOf(line).request_id
        assert.ok((await api.events()).some(e => e.event === c.event && e.request_id === request_id), `${route}: no ${c.event} event for the request`)
        assert.ok(api.logs.some(m => m.message === c.event && labelsOf(m).request_id === request_id), `${route}: no log line for ${c.event}`)
      }
      await c.after?.()

      if (c.refused) {
        const refusedLine = await assertRefused(await c.refused(), c.refusal![0], c.refusal![1], true, c.on)
        assert.equal(refusedLine.route, url, route)
      }
    }
    // A path that is no route is recorded too.
    await assertRefused(await api.call('POST', '/nothing-here', stranger.token, {}), 404, 'request/not_found')
  } finally {
    await cloud.close()
    api.setNow('2026-12-01T15:00:00Z')
  }
})
