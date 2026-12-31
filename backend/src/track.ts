// track(): every event goes to the log, to the analytics sink (Mixpanel, or a local file on
// the emulator) and to Firestore /events/{uuidv7}. So nothing is an event without also being
// a log line of the same name. Server events are named server.<feature>.<action>. The app
// sends its client.<feature>.<action> events to POST /events, and they go the same way.

import {AsyncLocalStorage} from 'node:async_hooks'
import {appendFileSync, mkdirSync} from 'node:fs'
import {dirname} from 'node:path'
import type {Firestore} from 'firebase-admin/firestore'
import {newErrorRef, uuidv7} from './ids.ts'
import type {Logger} from './log.ts'
import {refs} from './model.ts'

export const EVENT_NAME = /^server\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$/

export type EventProperties = Record<string, string | number | boolean | null>

export interface EventContext {
  user_id?: string | null
  league_id?: string | null
  week?: number | null
  request_id?: string | null
}

// What the app says about itself in the headers of each request (docs/flutter-contract.md).
// It goes on every event and log line of that request, so a server event joins the
// client events of the same session.
export interface ClientContext {
  session_id?: string
  platform?: string
  app_version?: string
  app_build?: string
}

// Set by the API for the time of one request (src/app.ts). Runs have none.
export const requestClient = new AsyncLocalStorage<ClientContext>()

export interface EventRecord {
  event_id: string
  event: string
  source: 'server' | 'client'
  user_id: string | null
  session_id: string | null
  league_id: string | null
  week: number | null
  request_id: string | null
  properties: EventProperties
  created_at: Date
  platform?: string
  app_version?: string
  app_build?: string
  // Client events only: where the person was and in which order things happened.
  seq?: number
  client_ts?: number
  screen?: string
  os_version?: string
  device_model?: string
  past?: boolean
  account?: string
  looking?: boolean
}

// What Mixpanel keeps about a person, by uid. `set` replaces; `set_once` keeps the first value.
export interface Profile {
  set: Record<string, string | number | boolean | string[]>
  set_once: Record<string, string>
}

// The values an event can carry out of a log line's fields: the flat ones, cut to a sane size.
export function flatProperties(fields: Record<string, unknown>): EventProperties {
  const out: EventProperties = {}
  for (const [key, value] of Object.entries(fields).slice(0, 20)) {
    if (typeof value === 'number' || typeof value === 'boolean') out[key] = value
    else if (typeof value === 'string') out[key] = value.slice(0, 300)
  }
  return out
}

export interface EventSink {
  send(record: EventRecord): Promise<void>
  profile(user_id: string, profile: Profile): Promise<void>
}

export type Track = (event: string, context: EventContext, properties?: EventProperties) => Promise<void>

// The emulator's stand-in for Mixpanel: one JSON line per event.
export function fileSink(path: string): EventSink {
  mkdirSync(dirname(path), {recursive: true})
  return {
    async send(record) {
      appendFileSync(path, JSON.stringify(record) + '\n')
    },
    async profile(user_id, profile) {
      appendFileSync(path, JSON.stringify({profile_of: user_id, ...profile}) + '\n')
    },
  }
}

// Mixpanel takes events of the last five days and moves a future time to "now". A phone
// with a wrong clock must not put an event outside that window.
const CLIENT_TIME_PAST_MS = 5 * 86_400_000

export function mixpanelSink(token: string, fetchFn: typeof fetch = fetch): EventSink {
  // verbose=1 makes Mixpanel say why it refused. A "1" still does not prove that the
  // token is the right project's: only the project's own event list does.
  const post = async (path: string, body: object[]) => {
    const res = await fetchFn(`https://api.mixpanel.com/${path}?verbose=1&ip=0`, {
      method: 'POST',
      headers: {'Content-Type': 'application/json', Accept: 'application/json'},
      body: JSON.stringify(body),
      // Short: the request that made the event waits for this.
      signal: AbortSignal.timeout(3000),
    })
    const text = await res.text()
    let status: unknown
    try { status = JSON.parse(text).status } catch { status = text }
    if (!res.ok || String(status) !== '1') throw Error(`Mixpanel refused ${path}: HTTP ${res.status} ${text.slice(0, 200)}`)
  }
  return {
    // The record's own fields win over a property of the same name (`source` of an ingest run).
    async send(record) {
      const {event_id, event, created_at, properties, user_id, client_ts, ...rest} = record
      const at = created_at.getTime()
      const time = client_ts !== undefined && client_ts <= at && at - client_ts < CLIENT_TIME_PAST_MS ? client_ts : at
      await post('track', [{event, properties: {token, distinct_id: user_id ?? 'server', time, $insert_id: event_id, received_at: at, ...properties, ...rest}}])
    },
    async profile(user_id, {set, set_once}) {
      const of = {$token: token, $distinct_id: user_id}
      await post('engage', [{...of, $set: set}, {...of, $set_once: set_once}])
    },
  }
}

export type SendProfile = (user_id: string, request_id: string, profile: Profile) => Promise<void>

// A profile that Mixpanel did not take must not fail the request that caused it. It is loud.
export function createProfiler(sink: EventSink, log: Logger): SendProfile {
  return async (user_id, request_id, profile) => {
    try {
      await sink.profile(user_id, profile)
    } catch (error) {
      log.error('track.failed', {user_id, request_id, error_ref: newErrorRef(), event: 'profile', target: 'sink', error})
    }
  }
}

export function createTracker(db: Firestore, sink: EventSink, log: Logger, now: () => Date): Track {
  return async (event, context, properties = {}) => {
    if (!EVENT_NAME.test(event)) throw Error(`"${event}" is not a server.<feature>.<action> event name`)
    const {session_id, ...client} = requestClient.getStore() ?? {}
    log.info(event, {...properties, ...client, session_id, ...context})
    const created_at = now()
    const record: EventRecord = {
      event_id: uuidv7(created_at), event, source: 'server', session_id: session_id ?? null,
      user_id: context.user_id ?? null, league_id: context.league_id ?? null, week: context.week ?? null,
      request_id: context.request_id ?? null, properties, created_at, ...client,
    }
    const {event_id, ...doc} = record
    // The action this event describes is already committed, so a failed write must not
    // undo it or fail the request. It must be loud: each failure is an ERROR line with a ref.
    const results = await Promise.allSettled([refs(db).events.doc(event_id).create(doc), sink.send(record)])
    results.forEach((result, i) => {
      if (result.status === 'rejected')
        log.error('track.failed', {...context, error_ref: newErrorRef(), event, event_id, target: i === 0 ? 'firestore' : 'sink', error: result.reason})
    })
  }
}

// One event as the app sends it. The app makes the id (a UUIDv7), so a batch that is sent
// again after a lost answer stores nothing twice.
export interface ClientEvent {
  event_id: string
  event: string
  session_id: string
  league_id?: string
  week?: number
  platform?: string
  app_version?: string
  app_build?: string
  seq?: number
  client_ts?: number
  screen?: string
  os_version?: string
  device_model?: string
  past?: boolean
  account?: string
  looking?: boolean
  properties: Record<string, string | number | boolean>
}

export type RecordClientEvents = (user_id: string, request_id: string, events: ClientEvent[]) => Promise<{stored: number; duplicates: number}>

const ALREADY_EXISTS = 6

// A failed Firestore write fails the request, so the app keeps the batch and sends it again.
// A failed sink does not: the event is stored, and the failure is an ERROR line.
export function createClientEventRecorder(db: Firestore, sink: EventSink, log: Logger, now: () => Date): RecordClientEvents {
  return async (user_id, request_id, events) => {
    const created_at = now()
    // What the request's headers say is the default; what the event itself says wins.
    const {session_id: _session, ...client} = requestClient.getStore() ?? {}
    const stored = await Promise.all(events.map(async ({event_id, event, session_id, league_id, week, properties, ...about}) => {
      const record: EventRecord = {
        event_id, event, source: 'client', user_id, session_id, league_id: league_id ?? null, week: week ?? null, request_id, properties, created_at,
        ...client, ...about,
      }
      const {event_id: _, ...doc} = record
      try {
        await refs(db).events.doc(event_id).create(doc)
      } catch (error) {
        if ((error as {code?: unknown}).code === ALREADY_EXISTS) return false
        throw error
      }
      log.info(event, {...properties, ...client, ...about, user_id, league_id: record.league_id, week: record.week, request_id, session_id, event_id})
      await sink.send(record).catch(error =>
        log.error('track.failed', {user_id, request_id, error_ref: newErrorRef(), event, event_id, target: 'sink', error}))
      return true
    }))
    const count = stored.filter(Boolean).length
    return {stored: count, duplicates: events.length - count}
  }
}
