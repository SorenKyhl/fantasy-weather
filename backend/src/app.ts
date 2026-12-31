// The HTTP surface of fs-api. Every request gets a request id, and leaves exactly one
// request line: api.request.completed, or api.request.failed with the error ref the client
// was given. docs/flutter-contract.md describes the routes for the app.

import Fastify from 'fastify'
import type {FastifyInstance, FastifyReply, FastifyRequest} from 'fastify'
import {DEBUG_ACCOUNT_CLAIM, assertMayPlay, bearerToken} from './auth.ts'
import type {Actor, Deps} from './deps.ts'
import {limiter} from './limit.ts'
import type {ClientEvent} from './track.ts'
import {AppError} from './errors.ts'
import type {ErrorBody} from './errors.ts'
import {SLOT_KEYS} from './game.ts'
import type {Slots} from './game.ts'
import {CLIENT_REF_PATTERN, ERROR_REF_PATTERN, newErrorRef, uuidv7} from './ids.ts'
import {runIngest} from './ingest.ts'
import type {CreateLeagueInput} from './leagues.ts'
import {createLeague, draftPick, joinLeague, leaveLeague, markResultSeen, PHOTO_MAX_BYTES, removePhoto, renameTeam, renameUser, saveLineup, setCharacter, setPhoto, startDraft, swapCity} from './leagues.ts'
import {runScore} from './score.ts'
import {runWeekClose} from './week_close.ts'

// What the request's log line and events carry. Routes add to it as they learn more.
interface RequestState {
  started_ms: number
  // Set by the sign-in step of a route that needs one.
  actor: Actor | null
  sign_in_provider: string | null
  is_debug_account: boolean
  league_id: string | null
  week: number | null
  failure: {ref: string; error: AppError} | null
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
    request.state = {started_ms: Date.now(), actor: null, sign_in_provider: null, is_debug_account: false, league_id: (request.params as {league_id?: string}).league_id ?? null, week: null, failure: null}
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
    const {actor, league_id} = request.state
    request.state.failure = {ref, error: known}
    // The event is for a failure a signed-in person met, and for every failure of ours.
    // A caller with no sign-in or an anonymous one gets the log line only: anyone can
    // send those requests, at any rate, and each event is a Firestore write and a Mixpanel call.
    if ((actor && request.state.sign_in_provider !== 'anonymous') || known.status >= 500) {
      const week = request.state.week ?? (typeof known.details.week === 'number' ? known.details.week : null)
      await deps.track('server.request.failed', {user_id: actor?.uid, league_id, week, request_id: request.id},
        {ref, code: known.code, status: known.status, method: request.method, route: request.routeOptions.url ?? null})
    }
    const answer: ErrorBody = {code: known.code, userMessage: known.userMessage, ref}
    return reply.status(known.status).send(answer)
  })

  app.addHook('onResponse', async (request, reply) => {
    const {started_ms, failure, actor, sign_in_provider, league_id, week} = request.state
    // What the request never learned is left out, so an error's own week or league stays.
    const learned = Object.fromEntries(Object.entries({user_id: actor?.uid, sign_in_provider, league_id, week}).filter(([, value]) => value != null))
    const fields = {
      ...learned, request_id: request.id, method: request.method, route: request.routeOptions.url ?? null, path: request.url.split('?')[0],
      status: reply.statusCode, duration_ms: Date.now() - started_ms,
    }
    if (!failure) return deps.log.info('api.request.completed', fields)
    const {ref, error} = failure, cause = error.cause as Error | undefined
    // The error's details go first: they add to the request's fields and never replace one.
    const failed = {...error.details, ...fields, error_ref: ref, code: error.code, error_message: error.message, error_cause: cause?.message}
    // 4xx: the caller can fix it. 5xx: we must, so it carries the stack of the cause.
    if (reply.statusCode < 500) deps.log.warn('api.request.failed', failed)
    else deps.log.error('api.request.failed', {...failed, error_stack: cause?.stack ?? error.stack})
  })

  // Signs the request in. Both steps run before the body is validated, so a caller who
  // is not signed in learns nothing about what a route accepts.
  async function signedIn(request: FastifyRequest): Promise<void> {
    const token = bearerToken(request.headers.authorization)
    if (!token) throw new AppError(401, 'auth/missing_token', 'Not signed in.')
    try {
      const decoded = await deps.auth.verifyIdToken(token)
      request.state.sign_in_provider = decoded.firebase.sign_in_provider
      request.state.is_debug_account = decoded[DEBUG_ACCOUNT_CLAIM] === true
      request.state.actor = {uid: decoded.uid, name: (decoded.name as string | undefined) ?? null, request_id: request.id}
    } catch (error) {
      throw new AppError(401, 'auth/invalid_token', 'Your sign-in has expired. Sign in again.', {}, {cause: error})
    }
  }

  // For each account, in ten minutes.
  const problemAllowed = limiter(20, 600_000, deps.now), photoAllowed = limiter(10, 600_000, deps.now)
  // 120 batches of at most 20 events: far above an app in use, far below a loop.
  const eventsAllowed = limiter(120, 600_000, deps.now)

  async function player(request: FastifyRequest): Promise<void> {
    await signedIn(request)
    assertMayPlay(request.state.sign_in_provider!, request.state.is_debug_account, deps.config.passwordSignIn)
  }

  // A player's action: the service does the work and records it (src/leagues.ts). Its
  // answer goes to the app, and the league and week in it go on the request line.
  function action<B>(method: 'POST' | 'PUT' | 'DELETE', url: string, status: number, schema: object, call: (actor: Actor, input: B, leagueId: string) => Promise<{league_id?: string; week?: number; [more: string]: unknown}>) {
    app.route({method, url, preValidation: player, schema, handler: async (request: FastifyRequest, reply: FastifyReply) => {
      const answer = await call(request.state.actor!, request.body as B, request.state.league_id!)
      request.state.league_id = answer.league_id ?? null
      request.state.week = answer.week ?? null
      return reply.status(status).send(answer)
    }})
  }

  // Not /healthz: Cloud Run's front end keeps that path and answers 404 itself.
  app.get('/health', async () => ({ok: true}))

  const league = '/leagues/:league_id'
  const lineup = body(Object.fromEntries(SLOT_KEYS.map(k => [k, str(64)]))).body
  action('POST', '/leagues', 201, body({name: str(64), team_name: str(64), size: {type: 'integer'}, season_start_date: {type: 'string', pattern: '^\\d{4}-\\d{2}-\\d{2}$'}}, ['name', 'team_name', 'size']),
    (actor, input: CreateLeagueInput) => createLeague(deps, actor, input))
  action('POST', '/leagues/join', 200, body({invite_code: str(64), team_name: str(64)}), (actor, input: {invite_code: string; team_name: string}) => joinLeague(deps, actor, input))
  action('POST', `${league}/draft/start`, 200, {}, (actor, _: unknown, id) => startDraft(deps, actor, id))
  action('POST', `${league}/draft/picks`, 200, body({city_id: str(64)}), (actor, input: {city_id: string}, id) => draftPick(deps, actor, id, input.city_id))
  action('PUT', `${league}/lineup`, 200, body({slots: lineup}), (actor, input: {slots: Slots}, id) => saveLineup(deps, actor, id, input.slots))
  action('POST', `${league}/swaps`, 200, body({drop_city_id: str(64), add_city_id: str(64), undo: {type: 'boolean'}}, ['drop_city_id', 'add_city_id']),
    (actor, input: {drop_city_id: string; add_city_id: string; undo?: boolean}, id) => swapCity(deps, actor, id, input))
  action('DELETE', `${league}/membership`, 200, {}, (actor, _: unknown, id) => leaveLeague(deps, actor, id))
  action('PUT', `${league}/seen`, 200, body({week: {type: 'integer', minimum: 1}}), (actor, input: {week: number}, id) => markResultSeen(deps, actor, id, input.week))
  action('PUT', `${league}/team`, 200, body({name: str(64)}), (actor, input: {name: string}, id) => renameTeam(deps, actor, id, input))
  action('PUT', '/me', 200, body({display_name: str(64)}), (actor, input: {display_name: string}) => renameUser(deps, actor, input))
  action('PUT', '/me/character', 200, body({character: str(32)}), (actor, input: {character: string}) => setCharacter(deps, actor, input.character))
  // The schema allows more than the limit, so that a large picture gets its own answer.
  action('PUT', '/me/photo', 200, body({image_base64: str(4 * PHOTO_MAX_BYTES)}), (actor, input: {image_base64: string}) => {
    if (!photoAllowed(actor.uid)) throw new AppError(429, 'photo/too_many', 'Too many picture changes. Try again later.')
    return setPhoto(deps, actor, input)
  })
  action('DELETE', '/me/photo', 200, {}, actor => removePhoto(deps, actor))

  // A problem the app met (a crash, a failed call, a screen that would not load). The app
  // mints the C- ref and shows it to the person; the same ref is on this log line and event.
  const problem = body({
    ref: {type: 'string', pattern: CLIENT_REF_PATTERN}, kind: str(64), message: str(2000),
    league_id: str(64), screen: str(64), app_version: str(32), platform: str(32), api_error_ref: {type: 'string', pattern: ERROR_REF_PATTERN}, detail: str(8000),
  }, ['ref', 'kind', 'message'])
  app.post('/client-problems', {preValidation: signedIn, schema: problem}, async (request, reply) => {
    const actor = request.state.actor! // an anonymous account may report too
    if (!problemAllowed(actor.uid)) throw new AppError(429, 'problem/too_many', 'Too many reports. Try again later.')
    const {ref, league_id, detail, message, ...rest} = request.body as {ref: string; kind: string; message: string; league_id?: string; detail?: string} & Record<string, string>
    if (league_id) request.state.league_id = league_id
    const context = {user_id: actor.uid, league_id: league_id ?? null, request_id: request.id}
    deps.log.warn('client.problem.reported', {...context, error_ref: ref, ...rest, problem_message: message, detail})
    // An anonymous account gets the log line only, as with a failed request: anyone can
    // make such an account, and each event is a Firestore write and a Mixpanel call.
    if (request.state.sign_in_provider !== 'anonymous') await deps.track('server.client_problem.received', context, {ref, ...rest, problem_message: message})
    return reply.status(202).send({ref})
  })

  // The app's own events (client.<feature>.<action>), in small batches. An anonymous
  // account may send them too, so the schema keeps each one small and each account has a cap.
  const clientEvents = body({events: {type: 'array', minItems: 1, maxItems: 20, items: {
    type: 'object', additionalProperties: false, required: ['event_id', 'event', 'session_id', 'properties'],
    properties: {
      event_id: {type: 'string', pattern: '^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'},
      event: {type: 'string', maxLength: 100, pattern: '^client\\.[a-z][a-z0-9_]*\\.[a-z][a-z0-9_]*$'},
      session_id: str(64), league_id: str(64), week: {type: 'integer'}, platform: str(32), app_version: str(32),
      properties: {type: 'object', maxProperties: 30, propertyNames: {maxLength: 64},
        additionalProperties: {anyOf: [{type: 'string', maxLength: 1000}, {type: 'number'}, {type: 'boolean'}]}},
    },
  }}})
  app.post('/events', {preValidation: signedIn, schema: clientEvents}, async (request, reply) => {
    const actor = request.state.actor!
    if (!eventsAllowed(actor.uid)) throw new AppError(429, 'events/too_many', 'Too many events. Try again later.')
    return reply.status(202).send(await deps.recordClientEvents(actor.uid, request.id, (request.body as {events: ClientEvent[]}).events))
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
