// The HTTP surface of fs-api. Every request gets a request id, and leaves exactly one
// request line: api.request.completed, or api.request.failed with the error ref the client
// was given. docs/flutter-contract.md describes the routes for the app.

import {readFile} from 'node:fs/promises'
import {join} from 'node:path'
import Fastify from 'fastify'
import type {FastifyInstance, FastifyReply, FastifyRequest} from 'fastify'
import {DEBUG_ACCOUNT_CLAIM, assertMayPlay, bearerToken} from './auth.ts'
import type {Actor, Deps} from './deps.ts'
import {limiter} from './limit.ts'
import {flatProperties, requestClient} from './track.ts'
import type {ClientContext, ClientEvent} from './track.ts'
import {AppError} from './errors.ts'
import type {ErrorBody} from './errors.ts'
import {SLOT_KEYS} from './game.ts'
import type {Slots} from './game.ts'
import {CLIENT_REF_PATTERN, ERROR_REF_PATTERN, newErrorRef, uuidv7} from './ids.ts'
import {runIngest} from './ingest.ts'
import {LAYERS, runWeatherMaps} from './weather_maps.ts'
import type {CreateLeagueInput} from './leagues.ts'
import {createLeague, draftPick, joinLeague, leaveLeague, markResultSeen, resizeLeague, PHOTO_MAX_BYTES, removePhoto, renameTeam, renameUser, saveLineup, setCharacter, setPhoto, startDraft, swapCity} from './leagues.ts'
import {refreshProfile} from './profile.ts'
import {runScore} from './score.ts'
import {suggestTeamName} from './team_names.ts'
import type {SuggestInput} from './team_names.ts'
import {runWeekClose} from './week_close.ts'

// What the request's log line and events carry. Routes add to it as they learn more.
interface RequestState {
  started_ms: number
  // Set by the sign-in step of a route that needs one.
  actor: Actor | null
  sign_in_provider: string | null
  email: string | null
  is_debug_account: boolean
  league_id: string | null
  week: number | null
  failure: {ref: string; error: AppError} | null
  client: ClientContext
}

// docs/flutter-contract.md, "Headers". A value that does not look like a version, a
// platform name or an id is left out, not stored.
const CLIENT_HEADERS: [keyof ClientContext, string][] = [['session_id', 'x-session-id'], ['platform', 'x-platform'], ['app_version', 'x-app-version'], ['app_build', 'x-app-build']]
const CLIENT_HEADER_VALUE = /^[\w.+-]{1,64}$/

declare module 'fastify' {
  interface FastifyInstance {
    // Every route as `METHOD /url`. A test goes through it to prove that each leaves its records.
    routeList: string[]
  }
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

  const routeList: string[] = []
  app.decorate('routeList', routeList)
  app.addHook('onRoute', route => { routeList.push(`${String(route.method)} ${route.url}`) })

  app.decorateRequest('state')
  app.addHook('onRequest', (request, _reply, done) => {
    // What the app says about itself. Everything this request tracks or logs carries it.
    const client: ClientContext = {}
    for (const [field, header] of CLIENT_HEADERS) {
      const value = request.headers[header]
      if (typeof value === 'string' && CLIENT_HEADER_VALUE.test(value)) client[field] = value
    }
    request.state = {started_ms: Date.now(), actor: null, sign_in_provider: null, email: null, is_debug_account: false, league_id: (request.params as {league_id?: string}).league_id ?? null, week: null, failure: null, client}
    requestClient.run(client, done)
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
    // Every refusal is an event, with what the log line says about it. Anyone can send
    // requests that fail, at any rate, and each event is a Firestore write and a Mixpanel
    // call: so an account (and all callers with no sign-in together) has a cap, after
    // which the log line is the only record. A failure of ours is always an event.
    if (known.status >= 500 || failureEventAllowed(actor?.uid ?? 'no-sign-in')) {
      const week = request.state.week ?? (typeof known.details.week === 'number' ? known.details.week : null)
      await deps.track('server.request.failed', {user_id: actor?.uid, league_id, week, request_id: request.id},
        {...flatProperties(known.details), ref, code: known.code, status: known.status, method: request.method, route: request.routeOptions.url ?? null,
          sign_in_provider: request.state.sign_in_provider})
    }
    const answer: ErrorBody = {code: known.code, userMessage: known.userMessage, ref}
    return reply.status(known.status).send(answer)
  })

  app.addHook('onResponse', async (request, reply) => {
    const {started_ms, failure, actor, sign_in_provider, league_id, week} = request.state
    // What the request never learned is left out, so an error's own week or league stays.
    const learned = Object.fromEntries(Object.entries({user_id: actor?.uid, sign_in_provider, league_id, week}).filter(([, value]) => value != null))
    const fields = {
      ...learned, ...request.state.client, request_id: request.id, method: request.method, route: request.routeOptions.url ?? null, path: request.url.split('?')[0],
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
      request.state.email = decoded.email ?? null
      request.state.is_debug_account = decoded[DEBUG_ACCOUNT_CLAIM] === true
      request.state.actor = {uid: decoded.uid, name: (decoded.name as string | undefined) ?? null, request_id: request.id}
    } catch (error) {
      throw new AppError(401, 'auth/invalid_token', 'Your sign-in has expired. Sign in again.', {}, {cause: error})
    }
  }

  // For each account, in ten minutes.
  const problemAllowed = limiter(20, 600_000, deps.now), photoAllowed = limiter(10, 600_000, deps.now)
  // Each suggestion can be a paid model call. 20 is far more than a person asks for.
  const teamNameAllowed = limiter(20, 600_000, deps.now)
  // 3,000 events in ten minutes is five a second without a pause: far above a person in
  // the app, far below a loop. It counts events, so a timer that sends small batches often
  // never reaches it.
  const eventsAllowed = limiter(3000, 600_000, deps.now)
  // Refusals that become events, for each account. Callers with no sign-in share one count.
  const failureEvents = limiter(60, 600_000, deps.now), anonymousFailureEvents = limiter(300, 600_000, deps.now)
  // The analytics profile: once an hour for each account, and after what changes it.
  const profileDue = limiter(1, 3_600_000, deps.now)
  const CHANGES_PROFILE = new Set(['/me', '/leagues', '/leagues/join', '/leagues/:league_id/membership', '/leagues/:league_id/team'])
  async function keepProfile(request: FastifyRequest): Promise<void> {
    const {actor, email, sign_in_provider} = request.state
    if (profileDue(actor!.uid) || CHANGES_PROFILE.has(request.routeOptions.url!))
      await refreshProfile(deps, {uid: actor!.uid, email, name: actor!.name, sign_in_provider: sign_in_provider!}, request.id)
  }
  const failureEventAllowed = (key: string) => key === 'no-sign-in' ? anonymousFailureEvents(key) : failureEvents(key)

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
      await keepProfile(request)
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
  action('PUT', `${league}/size`, 200, body({size: {type: 'integer'}}), (actor, input: {size: number}, id) => resizeLeague(deps, actor, id, input.size))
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
  // A funny team name for the person: docs/team-names.md.
  action('POST', '/team-names/suggest', 200, body({name: str(64), not_these: {type: 'array', maxItems: 20, items: str(64)}}, []), (actor, input: SuggestInput) => {
    if (!teamNameAllowed(actor.uid)) throw new AppError(429, 'team_name/too_many', 'Too many name ideas. Try again later.')
    return suggestTeamName(deps, actor, input)
  })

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
    await deps.track('server.client_problem.received', context, {ref, ...rest, problem_message: message})
    return reply.status(202).send({ref})
  })

  // The app's own events (client.<feature>.<action>), in small batches. An anonymous
  // account may send them too, so the schema keeps each one small and each account has a cap.
  const clientEvents = body({events: {type: 'array', minItems: 1, maxItems: 20, items: {
    type: 'object', additionalProperties: false, required: ['event_id', 'event', 'session_id', 'properties'],
    properties: {
      event_id: {type: 'string', pattern: '^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'},
      event: {type: 'string', maxLength: 100, pattern: '^client\\.[a-z][a-z0-9_]*\\.[a-z][a-z0-9_]*$'},
      session_id: str(64), league_id: str(64), week: {type: 'integer'}, platform: str(32), app_version: str(32), app_build: str(32),
      // Where the person was and in which order: the app's tracker adds these to every event.
      seq: {type: 'integer', minimum: 0}, client_ts: {type: 'integer', minimum: 0}, screen: str(64), os_version: str(32), device_model: str(64),
      past: {type: 'boolean'}, account: {enum: ['anonymous', 'google', 'password']}, looking: {type: 'boolean'},
      properties: {type: 'object', maxProperties: 30, propertyNames: {maxLength: 64},
        additionalProperties: {anyOf: [{type: 'string', maxLength: 1000}, {type: 'number'}, {type: 'boolean'}]}},
    },
  }}})
  app.post('/events', {preValidation: signedIn, schema: clientEvents}, async (request, reply) => {
    const actor = request.state.actor!
    const {events} = request.body as {events: ClientEvent[]}
    if (!eventsAllowed(actor.uid, events.length)) throw new AppError(429, 'events/too_many', 'Too many events. Try again later.', {events_dropped: events.length})
    const answer = await deps.recordClientEvents(actor.uid, request.id, events)
    await keepProfile(request)
    return reply.status(202).send(answer)
  })

  // Cloud Scheduler only.
  const scheduled = (run: (deps: Deps, request_id: string) => Promise<object>) => async (request: FastifyRequest) => {
    await deps.verifySchedulerToken(request.headers.authorization, request.id)
    return run(deps, request.id)
  }
  app.post('/internal/ingest', scheduled(runIngest))
  app.post('/internal/score', scheduled(runScore))
  app.post('/internal/week-close', scheduled(runWeekClose))
  app.post('/internal/weather-maps', scheduled(runWeatherMaps))

  // The emulator has no bucket: the API serves the stored pictures itself.
  if ('dir' in deps.config.weatherMaps) {
    const dir = deps.config.weatherMaps.dir
    app.get('/weather-maps/files/:layer/:file', async (request, reply) => {
      const {layer, file} = request.params as {layer: string; file: string}
      if (!Object.hasOwn(LAYERS, layer) || !/^[a-z0-9-]+\.(png|jpg|grib2)$/.test(file)) throw new AppError(404, 'weather_maps/not_found', 'That picture was not found.')
      const bytes = await readFile(join(dir, layer, file)).catch(() => { throw new AppError(404, 'weather_maps/not_found', 'That picture was not found.') })
      return reply.header('Cache-Control', 'public, max-age=31536000, immutable').type(file.endsWith('.png') ? 'image/png' : file.endsWith('.jpg') ? 'image/jpeg' : 'application/octet-stream').send(bytes)
    })
  }

  return app
}
