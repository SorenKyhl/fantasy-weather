// A failure that does not end the request or the run: a retried transaction, a league a
// run failed on or skipped, a day of weather that did not load. Each is a log line under
// its own name (the stack is there) and an event `server.problem.recorded` with the same
// ref, so it is also where the person's other events are.

import type {Deps} from './deps.ts'
import {newErrorRef} from './ids.ts'
import {flatProperties} from './track.ts'
import type {EventContext} from './track.ts'

export async function recordProblem(deps: Deps, severity: 'warn' | 'error', name: string, context: EventContext, fields: Record<string, unknown> = {}): Promise<void> {
  const ref = newErrorRef()
  deps.log[severity](name, {...fields, ...context, error_ref: ref})
  const {error, ...rest} = fields
  await deps.track('server.problem.recorded', context, {
    ...flatProperties(rest), name, ref, severity,
    ...(error instanceof Error && {error_message: error.message.slice(0, 300)}),
  })
}
