// The HTTP surface of fs-api. Every request gets a request id, and leaves exactly one
// log line: api.request.completed, or api.request.failed with the error ref the client
// was given. docs/flutter-contract.md describes the routes for the app.

import Fastify from 'fastify'
import type {FastifyInstance, FastifyRequest} from 'fastify'
import {assertMayPlay, bearerToken} from './auth.ts'
import type {Actor, Deps} from './deps.ts'
import {AppError} from './errors.ts'
import type {ErrorBody} from './errors.ts'
import {SLOT_KEYS} from './game.ts'
import type {Slots} from './game.ts'
import {CLIENT_REF_PATTERN, newErrorRef, uuidv7} from './ids.ts'
import {runIngest} from './ingest.ts'
import {createLeague, draftPick, joinLeague, saveLineup, startDraft, swapFreeCity, undoSwap} from './leagues.ts'
import {runScore} from './score.ts'
import {runWeekClose} from './week_close.ts'

// What the request's log line and events carry. Routes add to it as they learn more.
interface RequestState {
  started_ms: number
  user_id: string | null
  sign_in_provider: string | null
  league_id: string | null
  week: number | null
  // Set by the sign-in step of a route that needs one.
  actor: Actor | null
  failure: {ref: string; code: string; error: unknown} | null
}

declare module 'fastify' {
  interface FastifyRequest {
    state: RequestState
  }
}

const str = (maxLength: number) => ({type: 'string', minLength: 1, maxLength})
const body = (properties: Record<string, object>, required = Object.keys(properties)) =>
  ({body: {type: 'object', additionalProperties: false, required, properties}})

export function buildApp(deps: Deps): FastifyInstance {
  const app = Fastify({
    logger: false, // src/log.ts writes the lines
    genReqId: () => uuidv7(),
    // A request that does not fit its schema is refused, not quietly trimmed or converted.
    ajv: {customOptions: {removeAdditional: false, coerceTypes: false}},
  })

  app.decorateRequest('state')
  app.addHook('onRequest', async request => {
    request.state = {started_ms: Date.now(), user_id: null, sign_in_provider: null, league_id: null, week: null, actor: null, failure: null}
    const params = request.params as {league_id?: string}
    if (params.league_id) request.state.league_id = params.league_id
  })

  app.setNotFoundHandler(() => {
    throw new AppError(404, 'request/not_found', 'Not found.')
  })

  app.setErrorHandler(async (error: Error & {validation?: unknown; statusCode?: number}, request, reply) => {
    const known = error instanceof AppError ? error
      : error.validation ? new AppError(400, 'request/invalid', 'That request is not valid.', {validation: error.message})
      : error.statusCode && error.statusCode < 500 ? new AppError(error.statusCode, 'request/invalid', 'That request is not valid.', {reason: error.message})
      : new AppError(500, 'server/internal', 'Something went wrong on our side.', {}, {cause: error})
    const ref = newErrorRef()
    request.state.failure = {ref, code: known.code, error: known}
    const {user_id, league_id} = request.state
    const week = request.state.week ?? (typeof known.details.week === 'number' ? known.details.week : null)
    await deps.track('server.request.failed', {user_id, league_id, week, request_id: request.id},
      {ref, code: known.code, status: known.status, method: request.method, route: request.routeOptions.url ?? null})
    const answer: ErrorBody = {code: known.code, userMessage: known.userMessage, ref}
    return reply.status(known.status).send(answer)
  })

  app.addHook('onResponse', async (request, reply) => {
    const {started_ms, failure, actor: _actor, ...state} = request.state
    // Ids the request never learned are left out, so an error's own week or league stays.
    const ids = Object.fromEntries(Object.entries(state).filter(([, value]) => value != null))
    const fields = {
      ...ids, request_id: request.id, method: request.method, route: request.routeOptions.url ?? null, path: request.url.split('?')[0],
      status: reply.statusCode, duration_ms: Date.now() - started_ms,
    }
    if (!failure) return deps.log.info('api.request.completed', fields)
    const known = failure.error as AppError
    // The error's details go first: they add to the request's fields and never replace one.
    const failed = {...known.details, ...fields, error_ref: failure.ref, code: failure.code, error_message: known.message, error_cause: (known.cause as Error | undefined)?.message}
    // 4xx: the caller can fix it. 5xx: we must, so it carries the stack of the cause.
    if (reply.statusCode < 500) deps.log.warn('api.request.failed', failed)
    else deps.log.error('api.request.failed', {...failed, error_stack: (known.cause as Error | undefined)?.stack ?? known.stack})
  })

  // Signs the request in. Roles are not in the token: the services read the member
  // document inside their transaction, so a removed member loses access at once.
  // Both run before the body is validated, so a caller who is not signed in learns
  // nothing about what a route accepts.
  async function signedIn(request: FastifyRequest): Promise<void> {
    const token = bearerToken(request.headers.authorization)
    if (!token) throw new AppError(401, 'auth/missing_token', 'Not signed in.')
    try {
      const decoded = await deps.auth.verifyIdToken(token)
      request.state.user_id = decoded.uid
      request.state.sign_in_provider = decoded.firebase.sign_in_provider
      request.state.actor = {uid: decoded.uid, name: (decoded.name as string | undefined) ?? null, request_id: request.id}
    } catch (error) {
      throw new AppError(401, 'auth/invalid_token', 'Your sign-in has expired. Sign in again.', {}, {cause: error})
    }
  }

  async function player(request: FastifyRequest): Promise<void> {
    await signedIn(request)
    assertMayPlay(request.state.sign_in_provider!, deps.config.allowPasswordSignIn)
  }

  app.get('/healthz', async () => ({ok: true}))

  app.post('/leagues', {preValidation: player, schema: body({name: str(64), team_name: str(64), size: {type: 'integer'}, season_start_date: {type: 'string', pattern: '^\\d{4}-\\d{2}-\\d{2}$'}}, ['name', 'team_name', 'size'])}, async (request, reply) => {
    const actor = request.state.actor!
    const input = request.body as {name: string; team_name: string; size: number; season_start_date?: string}
    const result = await createLeague(deps, actor, input)
    request.state.league_id = result.league_id
    return reply.status(201).send(result)
  })

  app.post('/leagues/join', {preValidation: player, schema: body({invite_code: str(64), team_name: str(64)})}, async request => {
    const actor = request.state.actor!
    const result = await joinLeague(deps, actor, request.body as {invite_code: string; team_name: string})
    request.state.league_id = result.league_id
    return result
  })

  app.post('/leagues/:league_id/draft/start', {preValidation: player}, async request => {
    const actor = request.state.actor!
    return startDraft(deps, actor, request.state.league_id!)
  })

  app.post('/leagues/:league_id/draft/picks', {preValidation: player, schema: body({city_id: str(64)})}, async request => {
    const actor = request.state.actor!
    return draftPick(deps, actor, request.state.league_id!, (request.body as {city_id: string}).city_id)
  })

  app.put('/leagues/:league_id/lineup', {preValidation: player, schema: body({slots: {type: 'object', additionalProperties: false, required: [...SLOT_KEYS], properties: Object.fromEntries(SLOT_KEYS.map(k => [k, str(64)]))}})}, async request => {
    const actor = request.state.actor!
    const result = await saveLineup(deps, actor, request.state.league_id!, (request.body as {slots: Slots}).slots)
    request.state.week = result.week
    return result
  })

  app.post('/leagues/:league_id/swaps', {preValidation: player, schema: body({drop_city_id: str(64), add_city_id: str(64)})}, async (request, reply) => {
    const actor = request.state.actor!
    const result = await swapFreeCity(deps, actor, request.state.league_id!, request.body as {drop_city_id: string; add_city_id: string})
    request.state.week = result.week
    return reply.status(201).send(result)
  })

  app.post('/leagues/:league_id/swaps/:swap_id/undo', {preValidation: player}, async request => {
    const actor = request.state.actor!
    const result = await undoSwap(deps, actor, request.state.league_id!, (request.params as {swap_id: string}).swap_id)
    request.state.week = result.week
    return result
  })

  // A problem the app met (a crash, a failed call, a screen that would not load). The app
  // mints the C- ref and shows it to the person; the same ref is on this log line and event.
  const problem = body({
    ref: {type: 'string', pattern: CLIENT_REF_PATTERN}, kind: str(64), message: str(2000),
    league_id: str(64), screen: str(64), app_version: str(32), platform: str(32), api_error_ref: {type: 'string', pattern: '^R-[2-9A-HJ-NP-Z]{8}$'}, detail: str(8000),
  }, ['ref', 'kind', 'message'])
  app.post('/client-problems', {preValidation: signedIn, schema: problem}, async (request, reply) => {
    const actor = request.state.actor! // an anonymous account may report too
    const {ref, league_id, detail, message, ...rest} = request.body as {ref: string; kind: string; message: string; league_id?: string; detail?: string} & Record<string, string>
    if (league_id) request.state.league_id = league_id
    const context = {user_id: actor.uid, league_id: league_id ?? null, request_id: request.id}
    deps.log.warn('client.problem.reported', {...context, error_ref: ref, ...rest, problem_message: message, detail})
    await deps.track('server.client_problem.received', context, {ref, ...rest, problem_message: message})
    return reply.status(202).send({ref})
  })

  // Cloud Scheduler only.
  const scheduled = (run: (deps: Deps, request_id: string) => Promise<object>) => async (request: FastifyRequest) => {
    await deps.verifySchedulerToken(request.headers.authorization, request.id)
    return run(deps, request.id)
  }
  app.post('/internal/ingest', scheduled(runIngest))
  app.post('/internal/score', scheduled(runScore))
  app.post('/internal/week-close', scheduled(runWeekClose))

  return app
}
