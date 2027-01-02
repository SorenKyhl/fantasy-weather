import type {Auth} from 'firebase-admin/auth'
import type {Firestore} from 'firebase-admin/firestore'
import type {Config} from './config.ts'
import type {ClimateSource} from './ingest.ts'
import type {Logger} from './log.ts'
import type {RecordClientEvents, SendProfile, Track} from './track.ts'
import type {PunModel} from './team_names.ts'
import type {MapSource, MapStore} from './weather_maps.ts'

// What the routes and services work with. Tests pass their own clock and log writer.
export interface Deps {
  config: Config
  db: Firestore
  auth: Auth
  log: Logger
  track: Track
  recordClientEvents: RecordClientEvents
  sendProfile: SendProfile
  // Server time decides every lock. Nothing reads the clock any other way.
  now: () => Date
  climateSource: ClimateSource
  mapSource: MapSource
  mapStore: MapStore
  // null when there is no key for the model.
  punModel: PunModel | null
  // Resolves when the Authorization header carries a Cloud Scheduler OIDC token for this service.
  verifySchedulerToken: (authorization: string | undefined, request_id: string) => Promise<void>
}

// Who is acting and for which request: goes on every log line and event.
export interface Actor {
  uid: string
  name: string | null
  request_id: string
}
