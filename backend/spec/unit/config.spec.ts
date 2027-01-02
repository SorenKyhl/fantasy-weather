// The config decides whether the process talks to emulators or to the cloud project, and
// whether events reach Mixpanel. A wrong mix must stop the process at start, because the
// alternative is test data in the cloud or a laptop writing to real leagues.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {loadConfig} from '../../src/config.ts'
import {assertMayPlay, schedulerVerifier} from '../../src/auth.ts'
import {createLogger} from '../../src/log.ts'
import {AppError} from '../../src/errors.ts'
import {mixpanelSink} from '../../src/track.ts'
import type {EventRecord} from '../../src/track.ts'

const emulator = {
  RUNTIME_ENV: 'emulator', GCLOUD_PROJECT: 'demo-fantasy-snowfall', PORT: '8090', INGEST_SOURCE: 'fixtures',
  FIRESTORE_EMULATOR_HOST: '127.0.0.1:8188', FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9199', EVENT_SINK_PATH: '.local/mixpanel.jsonl', INVITE_URL_BASE: 'https://invite.example/j/',
}
const dev = {
  RUNTIME_ENV: 'dev', GCLOUD_PROJECT: 'some-real-project', PORT: '8080', INGEST_SOURCE: 'live', MIXPANEL_TOKEN: 'token',
  SCHEDULER_AUDIENCE: 'https://fs-api.example', SCHEDULER_SERVICE_ACCOUNT: 'fs-scheduler@some-real-project.iam.gserviceaccount.com', WEATHER_MAPS_BUCKET: 'some-real-project-weather-maps', INVITE_URL_BASE: 'https://invite.example/j/',
}

test('the emulator config has no scheduler identity and no Mixpanel token', () => {
  const config = loadConfig(emulator)
  assert.deepEqual([config.scheduler, config.mixpanelToken, config.passwordSignIn], [null, null, 'open'])
})

test('the emulator refuses a real project id, a missing emulator host and a Mixpanel token', () => {
  assert.throws(() => loadConfig({...emulator, GCLOUD_PROJECT: 'some-real-project'}), /demo-fantasy-snowfall/)
  assert.throws(() => loadConfig({...emulator, FIRESTORE_EMULATOR_HOST: ''}), /FIRESTORE_EMULATOR_HOST/)
  assert.throws(() => loadConfig({...emulator, FIREBASE_AUTH_EMULATOR_HOST: undefined}), /FIREBASE_AUTH_EMULATOR_HOST/)
  assert.throws(() => loadConfig({...emulator, MIXPANEL_TOKEN: 'token'}), /never send events to Mixpanel/)
})

test('an invite link starts with a setting, and a paid model is never called from a laptop', () => {
  // The app joins this text and an invite code. Without the last "/" or with http, every
  // link the app shares is broken, so the process must not start.
  assert.equal(loadConfig(dev).inviteUrlBase, 'https://invite.example/j/')
  for (const bad of ['', 'https://invite.example/j', 'http://invite.example/j/', 'invite.example/j/'])
    assert.throws(() => loadConfig({...dev, INVITE_URL_BASE: bad}), /INVITE_URL_BASE/, bad)
  // No key: names come from the built-in generator. A key needs the model's name with it.
  assert.equal(loadConfig(dev).punModel, null)
  assert.deepEqual(loadConfig({...dev, OPENROUTER_API_KEY: 'key', PUN_MODEL: 'some/model'}).punModel, {key: 'key', model: 'some/model'})
  assert.throws(() => loadConfig({...dev, OPENROUTER_API_KEY: 'key'}), /PUN_MODEL/)
  assert.throws(() => loadConfig({...emulator, OPENROUTER_API_KEY: 'key'}), /paid model/)
})

test('dev refuses emulator hosts and needs the scheduler identity and the Mixpanel token', () => {
  assert.equal(loadConfig(dev).scheduler!.serviceAccount, dev.SCHEDULER_SERVICE_ACCOUNT)
  assert.equal(loadConfig(dev).passwordSignIn, 'off') // off unless asked for
  // The pictures go to a bucket in the cloud and to a folder on the emulator, never the other way round.
  assert.deepEqual(loadConfig(dev).weatherMaps, {bucket: 'some-real-project-weather-maps'})
  assert.throws(() => loadConfig({...dev, WEATHER_MAPS_BUCKET: ''}), /WEATHER_MAPS_BUCKET/)
  assert.throws(() => loadConfig({...emulator, WEATHER_MAPS_BUCKET: 'some-bucket'}), /cloud bucket/)
  assert.equal(loadConfig({...dev, PASSWORD_SIGN_IN: 'our_accounts'}).passwordSignIn, 'our_accounts')
  assert.throws(() => loadConfig({...dev, PASSWORD_SIGN_IN: 'true'}), /open, our_accounts, off/) // a wrong word must not read as off or on
  assert.throws(() => loadConfig({...dev, FIRESTORE_EMULATOR_HOST: '127.0.0.1:8188'}), /talks to the cloud project/)
  assert.throws(() => loadConfig({...dev, SCHEDULER_AUDIENCE: ''}), /SCHEDULER_AUDIENCE/)
  // Dev may run before a Mixpanel project exists: events still reach Firestore and the log.
  assert.equal(loadConfig({...dev, MIXPANEL_TOKEN: ''}).mixpanelToken, null)
  assert.throws(() => loadConfig({...dev, GCLOUD_PROJECT: 'demo-anything'}), /real project id/)
})

test('unknown environments and sources are refused', () => {
  assert.throws(() => loadConfig({...emulator, RUNTIME_ENV: 'prod'}), /emulator or dev/)
  assert.throws(() => loadConfig({...emulator, INGEST_SOURCE: 'archive'}), /fixtures or live/)
  assert.throws(() => loadConfig({...emulator, PORT: 'http'}), /whole number/)
  assert.throws(() => loadConfig({}), /RUNTIME_ENV is not set/)
})

test('people play with Google; email and password only where allowed; anonymous never', () => {
  // Anyone who has the app's API key can sign up with an email and a password. "our_accounts"
  // lets in only the accounts we marked, so that open door leads nowhere.
  const may = (provider: string, debug: boolean, mode: 'open' | 'our_accounts' | 'off') => {
    try {
      assertMayPlay(provider, debug, mode)
      return true
    } catch (e) {
      assert.ok(e instanceof AppError && e.code === 'auth/google_required' && e.status === 403)
      return false
    }
  }
  assert.deepEqual([may('google.com', false, 'off'), may('password', false, 'open'), may('password', true, 'our_accounts')], [true, true, true])
  assert.deepEqual([may('password', false, 'our_accounts'), may('password', true, 'off'), may('password', false, 'off')], [false, false, false])
  // The claim opens nothing for another provider.
  assert.deepEqual([may('anonymous', true, 'open'), may('apple.com', true, 'open')], [false, false])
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
  const ok = '{"status":1,"error":null}', at = Date.parse('2026-12-27T18:00:00Z')
  await mixpanelSink('token', answer(ok)).send(record)
  assert.equal(sent[0]!.url, 'https://api.mixpanel.com/track?verbose=1&ip=0')
  assert.deepEqual(sent[0]!.body, [{event: 'server.score.completed', properties: {
    token: 'token', distinct_id: 'server', time: at, $insert_id: record.event_id, received_at: at,
    source: 'server', session_id: null, league_id: 'fisher-hall', week: 4, request_id: 'req-1', documents_written: 3,
  }}])
  await assert.rejects(mixpanelSink('token', answer('{"status":0,"error":"token"}')).send(record), /Mixpanel refused track.*token/)
  await assert.rejects(mixpanelSink('token', answer('nope', 500)).send(record), /HTTP 500/)

  // A client event keeps the time of the tap, so order and gaps survive a batch. A phone
  // with a wrong clock must not move the event outside what Mixpanel accepts.
  const time = async (client_ts: number) => {
    await mixpanelSink('token', answer(ok)).send({...record, client_ts})
    return (sent.at(-1)!.body as {properties: {time: number}}[])[0]!.properties.time
  }
  assert.equal(await time(at - 4000), at - 4000)
  assert.equal(await time(at + 60_000), at) // the future
  assert.equal(await time(at - 6 * 86_400_000), at) // older than Mixpanel takes

  // The person's profile, under the same id as their events: one request.
  await mixpanelSink('token', answer(ok)).profile('u1', {set: {$email: 'a@example.test', $name: 'Ann', team_names: ['One']}, set_once: {$created: '2026-12-01T15:00:00.000Z'}})
  assert.equal(sent.at(-1)!.url, 'https://api.mixpanel.com/engage?verbose=1&ip=0')
  assert.deepEqual(sent.at(-1)!.body, [
    {$token: 'token', $distinct_id: 'u1', $set: {$email: 'a@example.test', $name: 'Ann', team_names: ['One']}},
    {$token: 'token', $distinct_id: 'u1', $set_once: {$created: '2026-12-01T15:00:00.000Z'}},
  ])
})

test('a scheduler route accepts only a Google-signed token for our scheduler account and our URL', async () => {
  // These routes close weeks and write scores. A token for another service account, or
  // one whose signature or audience Google does not confirm, must not get in.
  const asked: {idToken: string; audience: string}[] = []
  const answers = (payload: object | Error) => ({
    verifyIdToken: async (options: {idToken: string; audience: string}) => {
      asked.push(options)
      if (payload instanceof Error) throw payload
      return {getPayload: () => payload}
    },
  }) as never
  const config = loadConfig(dev)
  const verify = (payload: object | Error, header = 'Bearer token-1') =>
    schedulerVerifier(config, createLogger(() => {}), answers(payload))(header, 'req-1')
  const code = (wanted: string, status: number) => (e: unknown) => e instanceof AppError && e.code === wanted && e.status === status

  await verify({email: dev.SCHEDULER_SERVICE_ACCOUNT, email_verified: true})
  assert.deepEqual(asked[0], {idToken: 'token-1', audience: dev.SCHEDULER_AUDIENCE})
  await assert.rejects(verify({email: 'someone-else@example.iam.gserviceaccount.com', email_verified: true}), code('auth/not_scheduler', 403))
  await assert.rejects(verify({email: dev.SCHEDULER_SERVICE_ACCOUNT, email_verified: false}), code('auth/not_scheduler', 403))
  await assert.rejects(verify(Error('Wrong recipient, payload audience != requiredAudience')), (e: unknown) => code('auth/invalid_scheduler_token', 401)(e) && /audience/.test(((e as AppError).cause as Error).message))
  await assert.rejects(verify({}, ''), code('auth/missing_token', 401))
})
