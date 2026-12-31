// Builds the real dependencies from the environment: Firebase, the event sink, the
// weather source. src/server.ts and src/seed.ts start from here; tests build their own.

import {getApps, initializeApp} from 'firebase-admin/app'
import {getAuth} from 'firebase-admin/auth'
import {getFirestore} from 'firebase-admin/firestore'
import {schedulerVerifier} from './auth.ts'
import {loadConfig} from './config.ts'
import type {Config} from './config.ts'
import type {Deps} from './deps.ts'
import {fixtureSource, liveSource} from './ingest.ts'
import {createLogger, stdoutWriter} from './log.ts'
import {createClientEventRecorder, createProfiler, createTracker, fileSink, mixpanelSink} from './track.ts'
import type {EventSink} from './track.ts'

export const FIXTURES_DIR = new URL('../fixtures/cli/', import.meta.url)

export function createDeps(overrides: {config?: Config; now?: () => Date; write?: (line: string) => void} = {}): Deps {
  const config = overrides.config ?? loadConfig(process.env)
  const now = overrides.now ?? (() => new Date())
  const log = createLogger(overrides.write ?? stdoutWriter)
  // With the emulator hosts in the environment, the Admin SDK talks to the emulators
  // and needs no credentials. loadConfig() refuses any other mix of settings.
  const firebase = getApps()[0] ?? initializeApp({projectId: config.projectId})
  const db = getFirestore(firebase)
  let sink: EventSink
  if (config.mixpanelToken) sink = mixpanelSink(config.mixpanelToken)
  else if (config.eventSinkPath) sink = fileSink(config.eventSinkPath)
  else {
    sink = {async send() {}, async profile() {}}
    log.warn('api.mixpanel.off', {reason: 'MIXPANEL_TOKEN is not set. Events go to Firestore /events and to the log only.'})
  }
  return {
    config, db, auth: getAuth(firebase), log, now,
    track: createTracker(db, sink, log, now),
    recordClientEvents: createClientEventRecorder(db, sink, log, now),
    sendProfile: createProfiler(sink, log),
    climateSource: config.ingestSource === 'live' ? liveSource : fixtureSource(FIXTURES_DIR),
    verifySchedulerToken: schedulerVerifier(config, log),
  }
}
