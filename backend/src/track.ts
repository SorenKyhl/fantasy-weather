// track(): every event goes to the log, to the analytics sink (Mixpanel, or a local file on
// the emulator) and to Firestore /events/{uuidv7}. So nothing is an event without also being
// a log line of the same name. Server events are named server.<feature>.<action>; the app
// writes client.<feature>.<action> itself (docs/flutter-contract.md).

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

export interface EventRecord {
  event_id: string
  event: string
  source: 'server'
  user_id: string | null
  session_id: null
  league_id: string | null
  week: number | null
  request_id: string | null
  properties: EventProperties
  created_at: Date
}

export interface EventSink {
  send(record: EventRecord): Promise<void>
}

export type Track = (event: string, context: EventContext, properties?: EventProperties) => Promise<void>

// The emulator's stand-in for Mixpanel: one JSON line per event.
export function fileSink(path: string): EventSink {
  mkdirSync(dirname(path), {recursive: true})
  return {
    async send(record) {
      appendFileSync(path, JSON.stringify(record) + '\n')
    },
  }
}

export function mixpanelSink(token: string, fetchFn: typeof fetch = fetch): EventSink {
  return {
    async send(record) {
      const {event_id, event, created_at, properties, user_id, ...rest} = record
      const res = await fetchFn('https://api.mixpanel.com/track', {
        method: 'POST',
        headers: {'Content-Type': 'application/json', Accept: 'text/plain'},
        body: JSON.stringify([{event, properties: {token, distinct_id: user_id ?? 'server', time: created_at.getTime(), $insert_id: event_id, ...rest, ...properties}}]),
        signal: AbortSignal.timeout(10000),
      })
      const body = await res.text()
      if (!res.ok || body !== '1') throw Error(`Mixpanel refused the event: HTTP ${res.status} ${body.slice(0, 200)}`)
    },
  }
}

export function createTracker(db: Firestore, sink: EventSink, log: Logger, now: () => Date): Track {
  return async (event, context, properties = {}) => {
    if (!EVENT_NAME.test(event)) throw Error(`"${event}" is not a server.<feature>.<action> event name`)
    log.info(event, {...properties, ...context})
    const created_at = now()
    const record: EventRecord = {
      event_id: uuidv7(created_at), event, source: 'server', session_id: null,
      user_id: context.user_id ?? null, league_id: context.league_id ?? null, week: context.week ?? null,
      request_id: context.request_id ?? null, properties, created_at,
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
