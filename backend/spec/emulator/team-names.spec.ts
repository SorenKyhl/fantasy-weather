// POST /team-names/suggest: the team name a person is offered. The model is an outside
// service that can be slow, down or hateful. The person must get a good name in every case,
// and the records must say which case it was.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {acceptable} from '../../src/team_names.ts'
import type {PunModel} from '../../src/team_names.ts'
import {anonymousUser, clearEmulators, emailUser, labelsOf, startApi} from './support.ts'
import type {TestApi, TestUser} from './support.ts'

let api: TestApi
let person: TestUser
// What the model was asked, newest last.
const asked: {system: string; user: string; timeoutMs: number}[] = []
const model = (answer: () => Promise<string>): PunModel => ({model: 'test/model', suggest: (system, user, timeoutMs) => { asked.push({system, user, timeoutMs}); return answer() }})
// The clock moves a second with each call: event ids made in the same millisecond have no order.
let clock = Date.parse('2026-12-01T15:00:00Z')
const suggest = (body: object = {}, who = person) => { api.setNow(new Date(clock += 1000).toISOString()); return api.call('POST', '/team-names/suggest', who.token, body) }
const lastEvent = async () => (await api.events()).filter(e => e.event === 'server.team_name.suggested').at(-1)!

before(async () => {
  await clearEmulators()
  api = await startApi('2026-12-01T15:00:00Z')
  person = await emailUser('ann@example.test')
})
after(() => api.close())

test('without a key the built-in generator answers, and the event says so', async () => {
  const res = await suggest({name: 'Ann Lee'})
  assert.equal(res.status, 200)
  assert.equal(res.body.source, 'fallback')
  assert.equal(acceptable(res.body.team_name), res.body.team_name)
  const event = await lastEvent()
  assert.equal(event.user_id, person.uid)
  assert.deepEqual({...event.properties, duration_ms: 0}, {team_name: res.body.team_name, source: 'fallback', fallback_reason: 'no_key', model: null, regenerate: false, duration_ms: 0})
})

test('with a key the model writes the name, from the first and last name and the names to avoid', async () => {
  api.deps.punModel = model(async () => '"Ann of Green Gales"\n')
  const res = await suggest({name: 'Ann Lee', not_these: ['Partly Ann', 'Polar Lee']})
  assert.deepEqual(res.body, {team_name: 'Ann of Green Gales', source: 'model'})
  const {user, timeoutMs} = asked.at(-1)!
  assert.equal(user, 'First name: Ann\nLast name: Lee\nNot these: Partly Ann; Polar Lee')
  // The app already shows a name of its own: a slow answer is worth nothing.
  assert.ok(timeoutMs <= 1500)
  const {properties} = await lastEvent()
  assert.deepEqual([properties.source, properties.fallback_reason, properties.model, properties.regenerate], ['model', null, 'test/model', true])
})

test('a model that is slow, down or hateful never reaches the person: the generator answers and the log says why', async () => {
  const timeout = Object.assign(Error('The operation was aborted due to timeout'), {name: 'TimeoutError'})
  const cases: [PunModel, string, string][] = [
    [model(() => Promise.reject(timeout)), 'timeout', 'team_name.model.failed'],
    [model(() => Promise.reject(Error('OpenRouter answered HTTP 402: no credit'))), 'error', 'team_name.model.failed'],
    [model(async () => 'Nazi Snow Squall'), 'rejected', 'team_name.model.rejected'],
    [model(async () => 'Here are five great ideas for your team name: 1. Snow'), 'rejected', 'team_name.model.rejected'],
    [model(async () => 'Partly Ann'), 'rejected', 'team_name.model.rejected'], // the person passed over it
  ]
  for (const [punModel, reason, line] of cases) {
    api.deps.punModel = punModel
    api.logs.length = 0
    const res = await suggest({name: 'Ann Lee', not_these: ['Partly Ann']})
    assert.equal(res.status, 200, reason)
    assert.equal(res.body.source, 'fallback')
    assert.ok(acceptable(res.body.team_name, ['Partly Ann']), res.body.team_name)
    assert.equal((await lastEvent()).properties.fallback_reason, reason)
    // One warning with a ref, and the same ref on a problem event: enough to find the cause.
    const warning = api.logs.find(l => l.message === line)!
    assert.equal(warning.severity, 'WARNING', reason)
    assert.equal(warning.model, 'test/model')
    const problem = (await api.events()).find(e => e.event === 'server.problem.recorded' && e.properties.ref === labelsOf(warning).error_ref)!
    assert.equal(problem.properties.name, line)
  }
})

test('the name comes from the sign-in when the app sends none', async () => {
  api.deps.punModel = model(async () => 'Sleet Dreams')
  await suggest() // an email account has no name
  assert.equal(asked.at(-1)!.user, 'First name: (unknown)\nLast name: (unknown)')
  await suggest({name: 'Cher'})
  assert.equal(asked.at(-1)!.user, 'First name: Cher\nLast name: (unknown)')
})

test('only a person who can play may ask, and only so often', async () => {
  // Each call can cost money. An anonymous account is free to make, so it gets none.
  const res = await suggest({}, await anonymousUser())
  assert.deepEqual([res.status, res.body.code], [403, 'auth/google_required'])
  assert.equal((await api.call('POST', '/team-names/suggest', null, {})).status, 401)
  assert.equal((await suggest({not_these: Array(21).fill('x')})).status, 400)
  const keen = await emailUser('keen@example.test')
  api.deps.punModel = null
  let last = await suggest({}, keen)
  for (let i = 0; i < 20 && last.status === 200; i++) last = await suggest({}, keen)
  assert.deepEqual([last.status, last.body.code], [429, 'team_name/too_many'])
})

test('a new league answers with the link to share, and the app can build the link for any league', async () => {
  const created = (await api.call('POST', '/leagues', person.token, {name: 'Share', team_name: 'One', size: 2})).body
  assert.equal(created.share_url, `${api.deps.config.inviteUrlBase}${created.invite_code}`)
  assert.match(created.share_url, /^https:\/\/[a-z0-9.-]+\/j\/[2-9A-HJKMNP-Z]{6}$/)
  // Whoever holds the link can join: like the code, it is in no event and no log line.
  const records = JSON.stringify([await api.events(), api.logs])
  assert.ok(!records.includes(created.invite_code))
})
