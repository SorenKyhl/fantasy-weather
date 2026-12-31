// Shared by the emulator tests: the API in this process on a free port, with a clock the
// test sets and every log line captured, in front of the real Auth and Firestore emulators.
import {mkdtempSync, readFileSync, existsSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {dirname, join} from 'node:path'
import type {AddressInfo} from 'node:net'
import {buildApp} from '../../src/app.ts'
import {EMULATOR_PROJECT_ID as PROJECT, loadConfig} from '../../src/config.ts'
import type {Config} from '../../src/config.ts'
import type {Deps} from '../../src/deps.ts'
import {createDeps} from '../../src/runtime.ts'
import type {EventRecord} from '../../src/track.ts'

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`
const FIRESTORE = `http://${process.env.FIRESTORE_EMULATOR_HOST}`

export interface LogLine {
  severity: string
  message: string
  'logging.googleapis.com/labels': Record<string, string>
  [field: string]: unknown
}

export type StoredEvent = Omit<EventRecord, 'created_at'>

export interface TestApi {
  deps: Deps
  logs: LogLine[]
  setNow(iso: string): void
  call(method: string, path: string, token?: string | null, body?: unknown, headers?: Record<string, string>): Promise<{status: number; body: any}> // eslint-disable-line @typescript-eslint/no-explicit-any
  // Events in Firestore /events. The test clock stands still, so ids made in the same
  // millisecond have no fixed order: compare by id, not by position.
  events(): Promise<StoredEvent[]>
  // Events the analytics sink received (the local stand-in for Mixpanel).
  sinkEvents(): StoredEvent[]
  // The profiles the sink received, oldest first.
  sinkProfiles(): {profile_of: string; set: Record<string, unknown>; set_once: Record<string, string>}[]
  // Every registered route, as `METHOD /url`.
  routes: string[]
  close(): Promise<void>
}

export async function startApi(startAt: string, configure: (config: Config) => Config = c => c): Promise<TestApi> {
  const sinkPath = join(mkdtempSync(join(tmpdir(), 'fs-api-events-')), 'mixpanel.jsonl')
  const config = configure(loadConfig({...process.env, EVENT_SINK_PATH: sinkPath, WEATHER_MAPS_DIR: join(dirname(sinkPath), 'weather-maps'), PORT: '8090', INGEST_SOURCE: 'fixtures'}))
  let now = new Date(startAt)
  const logs: LogLine[] = []
  const deps = createDeps({config, now: () => now, write: line => {
    logs.push(JSON.parse(line))
    if (process.env.PRINT_LOGS) process.stdout.write(line + '\n')
  }})
  const app = buildApp(deps)
  await app.listen({host: '127.0.0.1', port: 0})
  const base = `http://127.0.0.1:${(app.server.address() as AddressInfo).port}`
  const sinkLines = () => existsSync(sinkPath) ? readFileSync(sinkPath, 'utf8').trim().split('\n').map(l => JSON.parse(l)) : []
  return {
    deps, logs, routes: app.routeList,
    setNow: iso => { now = new Date(iso) },
    async call(method, path, token, body, headers) {
      const res = await fetch(base + path, {
        method,
        headers: {...headers, ...(token ? {Authorization: `Bearer ${token}`} : {}), ...(body === undefined ? {} : {'Content-Type': 'application/json'})},
        body: body === undefined ? undefined : JSON.stringify(body),
      })
      // A stored weather picture is the one answer that is not JSON.
      return {status: res.status, body: res.headers.get('content-type')?.includes('json') ? await res.json() : Buffer.from(await res.arrayBuffer())}
    },
    async events() {
      const snap = await deps.db.collection('events').orderBy('__name__').get()
      return snap.docs.map(d => ({...d.data(), event_id: d.id}) as StoredEvent)
    },
    sinkEvents: () => sinkLines().filter(l => !l.profile_of),
    sinkProfiles: () => sinkLines().filter(l => l.profile_of),
    close: () => app.close(),
  }
}

export interface TestUser {
  uid: string
  token: string
}

async function signUp(body: object, method = 'signUp'): Promise<TestUser> {
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:${method}?key=emulator`, {
    method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({...body, returnSecureToken: true}),
  })
  if (!res.ok) throw Error(`Auth emulator sign-up failed: ${res.status} ${await res.text()}`)
  const {localId, idToken} = await res.json() as {localId: string; idToken: string}
  return {uid: localId, token: idToken}
}

// The debug sign-in: email and password, as agents and the emulator use.
export const emailUser = (email: string) => signUp({email, password: 'emulator-only'})
// A new token for an account that exists, for example after its claims changed.
export const signIn = (email: string) => signUp({email, password: 'emulator-only'}, 'signInWithPassword')
export const anonymousUser = () => signUp({})

// Every test file starts from empty emulators. Only the emulators of firebase.test.json,
// which the test run started itself: on any other port is somebody's `make dev`, and a
// clear there deletes the leagues that person works with.
export async function clearEmulators(): Promise<void> {
  const {auth, firestore} = JSON.parse(readFileSync(new URL('../../firebase.test.json', import.meta.url), 'utf8')).emulators
  for (const [url, own] of [[AUTH, auth], [FIRESTORE, firestore]])
    if (url !== `http://${own.host}:${own.port}`) throw Error(`${url} is not an emulator of this test run (firebase.test.json). Run the tests with make.`)
  for (const url of [`${FIRESTORE}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, `${AUTH}/emulator/v1/projects/${PROJECT}/accounts`]) {
    const res = await fetch(url, {method: 'DELETE'})
    if (!res.ok) throw Error(`Could not clear ${url}: ${res.status}`)
  }
}

export const labelsOf = (line: LogLine) => line['logging.googleapis.com/labels']
