// What the three scheduler runs share: each leaves one record of what it did, and one
// league with bad data never stops the leagues after it.

import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {newErrorRef} from './ids.ts'
import type {EventProperties} from './track.ts'

// Times the run and records its summary as the event (and so the log line) `event`.
// A run in which a league failed still leaves its record, then answers 500 so that Cloud
// Scheduler shows the failure.
export async function run<S extends EventProperties>(deps: Deps, event: string, request_id: string, fn: () => Promise<S>) {
  const started = Date.now()
  const summary = {...await fn(), duration_ms: Date.now() - started}
  await deps.track(event, {request_id}, summary)
  if (summary.leagues_failed) throw new AppError(500, 'run/leagues_failed', 'Something went wrong on our side.', summary)
  return summary
}

// Does `fn` for each league and returns how many failed. A failure is the ERROR line
// `failed`, with the league's id and a ref of its own.
export async function eachLeague<L extends {id: string}>(deps: Deps, failed: string, request_id: string, leagues: L[], fn: (league: L) => Promise<void>): Promise<number> {
  let failures = 0
  for (const league of leagues) {
    try {
      await fn(league)
    } catch (error) {
      failures++
      deps.log.error(failed, {request_id, league_id: league.id, error_ref: newErrorRef(), error})
    }
  }
  return failures
}
