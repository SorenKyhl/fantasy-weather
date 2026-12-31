// What the three scheduler runs share: each leaves one record of what it did, and one
// league with bad data never stops the leagues after it.

import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {recordProblem} from './problems.ts'
import type {League} from './model.ts'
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

// Does `fn` for each league and returns the ids of those that failed. A failure is the
// ERROR line `failed` and an event, with the league's id, its week and a ref of their own.
export async function eachLeague(deps: Deps, failed: string, request_id: string, leagues: League[], fn: (league: League) => Promise<void>): Promise<string[]> {
  const failures: string[] = []
  for (const league of leagues) {
    try {
      await fn(league)
    } catch (error) {
      failures.push(league.id)
      await recordProblem(deps, 'error', failed, {request_id, league_id: league.id, week: league.data.current_week}, {error})
    }
  }
  return failures
}
