// Reference data the app reads from Firestore: the 72 cities and app_config/mobile.
// The emulator seed writes it; `make setup-dev` writes it to the cloud project
// (docs/deploy.md). Safe to repeat.

import {fileURLToPath} from 'node:url'
import {OAuth2Client} from 'google-auth-library'
import {initializeApp} from 'firebase-admin/app'
import {Firestore, getFirestore} from 'firebase-admin/firestore'
import {CITIES} from './cities.ts'
import {refs} from './model.ts'
import {RATES} from './scoring.ts'

export async function writeReference(db: Firestore, now: Date): Promise<void> {
  const r = refs(db), batch = db.batch()
  for (const {city_id, ...city} of CITIES) batch.set(r.city(city_id), city)
  // The kill switch is set by hand later. A repeat run must not reset it. The rates are
  // written every time, so the app's "1 point for each 0.1 in" cannot go stale.
  const first = (await r.appConfig.get()).exists ? {} : {minimum_build: 1, kill_switch: false}
  batch.set(r.appConfig, {...first, scoring_rates: RATES, updated_at: now}, {merge: true})
  await batch.commit()
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const projectId = process.env.GCLOUD_PROJECT
  if (!projectId) throw Error('GCLOUD_PROJECT is not set.')
  // scripts/cloud-dev.sh hands over the access token of the account it was told to use, so
  // this never reads the credentials this Mac keeps for other work.
  const token = process.env.GOOGLE_OAUTH_ACCESS_TOKEN
  // Without a token the Admin SDK would use this machine's default credentials, which
  // belong to other work. Only the emulator needs none.
  if (!token && !process.env.FIRESTORE_EMULATOR_HOST) throw Error('GOOGLE_OAUTH_ACCESS_TOKEN is not set. Run this through scripts/cloud-dev.sh.')
  const db = token ? new Firestore({projectId, authClient: new OAuth2Client({credentials: {access_token: token}})}) : getFirestore(initializeApp({projectId}))
  await writeReference(db, new Date())
  process.stdout.write(`Wrote ${CITIES.length} cities and app_config/mobile to ${projectId}.\n`)
}
