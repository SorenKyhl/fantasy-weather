// Everything the process reads from the environment, checked once at start. A missing or
// contradictory value stops the process: a default here could point the API at the cloud
// from a laptop, or send test events to Mixpanel.

export const EMULATOR_PROJECT_ID = 'demo-fantasy-snowfall'

export const PASSWORD_SIGN_IN = ['open', 'our_accounts', 'off'] as const
export type PasswordSignIn = (typeof PASSWORD_SIGN_IN)[number]

// Unset is off: a deploy that forgets the setting must not open a way in.
function passwordSignIn(value: string | undefined): PasswordSignIn {
  if (!value) return 'off'
  if (!PASSWORD_SIGN_IN.includes(value as PasswordSignIn)) throw Error(`PASSWORD_SIGN_IN must be ${PASSWORD_SIGN_IN.join(', ')} (got "${value}")`)
  return value as PasswordSignIn
}

const MAX_LEAGUES_PER_PERSON = 5

export interface Config {
  runtimeEnv: 'emulator' | 'dev'
  projectId: string
  port: number
  // Email and password sign-in is for debugging and agents. Never on in a release.
  //   open          any email and password account may play (the emulator; dev while only we use it)
  //   our_accounts  only an account that carries the claim debug_account, which only we can set
  //   off           none
  passwordSignIn: PasswordSignIn
  maxLeaguesPerPerson: number
  ingestSource: 'fixtures' | 'live'
  // Local file that stands in for Mixpanel on the emulator.
  eventSinkPath: string | null
  mixpanelToken: string | null
  // Where the weather map pictures go: a Cloud Storage bucket, or a folder on the emulator
  // that the API serves itself.
  weatherMaps: {bucket: string} | {dir: string}
  // What an invite link starts with: the invite code follows it. Ends with "/". The host
  // is ours (backend/hosting); a custom domain later is a change of this one value.
  inviteUrlBase: string
  // The small model that writes team-name puns, through OpenRouter. null: no key, and
  // every name comes from the built-in generator (src/team_names.ts).
  punModel: {key: string; model: string} | null
  // Who may call the scheduler routes. null on the emulator, where the check is bypassed.
  scheduler: {audience: string; serviceAccount: string} | null
}

export function loadInviteUrlBase(env: NodeJS.ProcessEnv): string {
  const value = env.INVITE_URL_BASE
  if (!value || !/^https:\/\/[a-z0-9.-]+\/([\w-]+\/)*$/.test(value)) throw Error(`INVITE_URL_BASE must be an https address that ends with "/" (got "${value}"). See backend/.env.example.`)
  return value
}

export function loadConfig(env: NodeJS.ProcessEnv): Config {
  const need = (key: string): string => {
    const value = env[key]
    if (!value) throw Error(`${key} is not set. See backend/.env.example.`)
    return value
  }
  const forbid = (key: string, why: string) => {
    if (env[key]) throw Error(`${key} is set, but ${why}`)
  }
  const runtimeEnv = need('RUNTIME_ENV')
  const projectId = need('GCLOUD_PROJECT')
  const ingestSource = need('INGEST_SOURCE')
  if (ingestSource !== 'fixtures' && ingestSource !== 'live') throw Error(`INGEST_SOURCE must be fixtures or live, not "${ingestSource}"`)
  const inviteUrlBase = loadInviteUrlBase(env)
  const port = Number(need('PORT'))
  if (!Number.isInteger(port)) throw Error(`PORT must be a whole number, not "${env.PORT}"`)

  if (runtimeEnv === 'emulator') {
    if (projectId !== EMULATOR_PROJECT_ID) throw Error(`RUNTIME_ENV=emulator needs GCLOUD_PROJECT=${EMULATOR_PROJECT_ID}, not "${projectId}"`)
    need('FIRESTORE_EMULATOR_HOST')
    need('FIREBASE_AUTH_EMULATOR_HOST')
    forbid('MIXPANEL_TOKEN', 'the emulator must never send events to Mixpanel')
    forbid('WEATHER_MAPS_BUCKET', 'the emulator must never write to a cloud bucket')
    forbid('OPENROUTER_API_KEY', 'the emulator must never call a paid model')
    return {
      runtimeEnv, projectId, port, inviteUrlBase, punModel: null, passwordSignIn: 'open', maxLeaguesPerPerson: MAX_LEAGUES_PER_PERSON, ingestSource, eventSinkPath: need('EVENT_SINK_PATH'), mixpanelToken: null,
      weatherMaps: {dir: env.WEATHER_MAPS_DIR || '.local/weather-maps'}, scheduler: null,
    }
  }
  if (runtimeEnv === 'dev') {
    if (projectId.startsWith('demo-')) throw Error('RUNTIME_ENV=dev needs a real project id')
    forbid('FIRESTORE_EMULATOR_HOST', 'RUNTIME_ENV=dev talks to the cloud project')
    forbid('FIREBASE_AUTH_EMULATOR_HOST', 'RUNTIME_ENV=dev talks to the cloud project')
    return {
      runtimeEnv, projectId, port, inviteUrlBase,
      // Without a key the feature still works: the start line api.team_names.model_off says so.
      punModel: env.OPENROUTER_API_KEY ? {key: env.OPENROUTER_API_KEY, model: need('PUN_MODEL')} : null,
      passwordSignIn: passwordSignIn(env.PASSWORD_SIGN_IN), maxLeaguesPerPerson: MAX_LEAGUES_PER_PERSON, ingestSource,
      // No Mixpanel project exists yet (ruling of December 30). Without a token, events go
      // to Firestore and the log only, and the start line api.mixpanel.off says so.
      eventSinkPath: null, mixpanelToken: env.MIXPANEL_TOKEN || null, weatherMaps: {bucket: need('WEATHER_MAPS_BUCKET')},
      scheduler: {audience: need('SCHEDULER_AUDIENCE'), serviceAccount: need('SCHEDULER_SERVICE_ACCOUNT')},
    }
  }
  throw Error(`RUNTIME_ENV must be emulator or dev, not "${runtimeEnv}"`)
}
