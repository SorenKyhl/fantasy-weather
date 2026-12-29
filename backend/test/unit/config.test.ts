// The config decides whether the process talks to emulators or to the cloud project, and
// whether events reach Mixpanel. A wrong mix must stop the process at start, because the
// alternative is test data in the cloud or a laptop writing to real leagues.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {loadConfig} from '../../src/config.ts'
import {assertMayPlay} from '../../src/auth.ts'
import {AppError} from '../../src/errors.ts'
import {mixpanelSink} from '../../src/track.ts'
import type {EventRecord} from '../../src/track.ts'

const emulator = {
  RUNTIME_ENV: 'emulator', GCLOUD_PROJECT: 'demo-fantasy-snowfall', PORT: '8090', INGEST_SOURCE: 'fixtures',
  FIRESTORE_EMULATOR_HOST: '127.0.0.1:8188', FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9199', EVENT_SINK_PATH: '.local/mixpanel.jsonl',
}
const dev = {
  RUNTIME_ENV: 'dev', GCLOUD_PROJECT: 'some-real-project', PORT: '8080', INGEST_SOURCE: 'live', MIXPANEL_TOKEN: 'token',
  SCHEDULER_AUDIENCE: 'https://fs-api.example', SCHEDULER_SERVICE_ACCOUNT: 'fs-scheduler@some-real-project.iam.gserviceaccount.com',
}

test('the emulator config has no scheduler identity and no Mixpanel token', () => {
  const config = loadConfig(emulator)
  assert.deepEqual([config.scheduler, config.mixpanelToken, config.allowPasswordSignIn], [null, null, true])
})

test('the emulator refuses a real project id, a missing emulator host and a Mixpanel token', () => {
  assert.throws(() => loadConfig({...emulator, GCLOUD_PROJECT: 'some-real-project'}), /demo-fantasy-snowfall/)
  assert.throws(() => loadConfig({...emulator, FIRESTORE_EMULATOR_HOST: ''}), /FIRESTORE_EMULATOR_HOST/)
  assert.throws(() => loadConfig({...emulator, FIREBASE_AUTH_EMULATOR_HOST: undefined}), /FIREBASE_AUTH_EMULATOR_HOST/)
  assert.throws(() => loadConfig({...emulator, MIXPANEL_TOKEN: 'token'}), /never send events to Mixpanel/)
})

test('dev refuses emulator hosts and needs the scheduler identity and the Mixpanel token', () => {
  assert.equal(loadConfig(dev).scheduler!.serviceAccount, dev.SCHEDULER_SERVICE_ACCOUNT)
  assert.equal(loadConfig(dev).allowPasswordSignIn, false) // off unless asked for
  assert.throws(() => loadConfig({...dev, FIRESTORE_EMULATOR_HOST: '127.0.0.1:8188'}), /talks to the cloud project/)
  assert.throws(() => loadConfig({...dev, SCHEDULER_AUDIENCE: ''}), /SCHEDULER_AUDIENCE/)
  assert.throws(() => loadConfig({...dev, MIXPANEL_TOKEN: ''}), /MIXPANEL_TOKEN/)
  assert.throws(() => loadConfig({...dev, GCLOUD_PROJECT: 'demo-anything'}), /real project id/)
})

test('unknown environments, sources and the ports of other work are refused', () => {
  assert.throws(() => loadConfig({...emulator, RUNTIME_ENV: 'prod'}), /emulator or dev/)
  assert.throws(() => loadConfig({...emulator, INGEST_SOURCE: 'archive'}), /fixtures or live/)
  assert.throws(() => loadConfig({...emulator, PORT: '3000'}), /not usable/)
  assert.throws(() => loadConfig({}), /RUNTIME_ENV is not set/)
})

test('people play with Google; email and password only where allowed; anonymous never', () => {
  assert.doesNotThrow(() => assertMayPlay('google.com', false))
  assert.doesNotThrow(() => assertMayPlay('password', true))
  for (const [provider, allowed] of [['password', false], ['anonymous', true], ['apple.com', true]] as const) {
    assert.throws(() => assertMayPlay(provider, allowed), (e: unknown) => e instanceof AppError && e.code === 'auth/google_required' && e.status === 403)
  }
})

const record: EventRecord = {
  event_id: '019b0000-0000-7000-8000-000000000000', event: 'server.score.completed', source: 'server', user_id: null, session_id: null,
  league_id: 'fisher-hall', week: 4, request_id: 'req-1', properties: {documents_written: 3}, created_at: new Date('2026-12-27T18:00:00Z'),
}

test('the Mixpanel sink sends the event with its id for de-duplication, and fails loud on a refusal', async () => {
  const sent: {url: string; body: unknown}[] = []
  const answer = (text: string, status = 200) => (async (url: string | URL | Request, init?: RequestInit) => {
    sent.push({url: String(url), body: JSON.parse(String(init!.body))})
    return new Response(text, {status})
  }) as typeof fetch
  await mixpanelSink('token', answer('1')).send(record)
  assert.equal(sent[0]!.url, 'https://api.mixpanel.com/track')
  assert.deepEqual(sent[0]!.body, [{event: 'server.score.completed', properties: {
    token: 'token', distinct_id: 'server', time: Date.parse('2026-12-27T18:00:00Z'), $insert_id: record.event_id,
    source: 'server', session_id: null, league_id: 'fisher-hall', week: 4, request_id: 'req-1', documents_written: 3,
  }}])
  await assert.rejects(mixpanelSink('token', answer('0')).send(record), /Mixpanel refused/)
  await assert.rejects(mixpanelSink('token', answer('nope', 500)).send(record), /HTTP 500/)
})
