// Reference data the app reads from Firestore: the 72 cities and app_config/mobile.
// The emulator seed writes it; `make setup-dev` writes it to the cloud project
// (docs/deploy.md). Safe to repeat.

import {fileURLToPath} from 'node:url'
import {OAuth2Client} from 'google-auth-library'
import {initializeApp} from 'firebase-admin/app'
import {Firestore, getFirestore} from 'firebase-admin/firestore'
import {CITIES} from './cities.ts'
import {refs} from './model.ts'

export async function writeReference(db: Firestore, now: Date): Promise<void> {
  const r = refs(db), batch = db.batch()
  for (const {city_id, ...city} of CITIES) batch.set(r.city(city_id), city)
  // The kill switch is set by hand later. A repeat run must not reset it.
  if (!(await r.appConfig.get()).exists) batch.set(r.appConfig, {minimum_build: 1, kill_switch: false, updated_at: now})
  await batch.commit()
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const projectId = process.env.GCLOUD_PROJECT
  if (!projectId) throw Error('GCLOUD_PROJECT is not set.')
  // scripts/cloud-dev.sh hands over the access token of the account it was told to use, so
  // this never reads the credentials this Mac keeps for other work.
  const token = process.env.GOOGLE_OAUTH_ACCESS_TOKEN
  const db = token ? new Firestore({projectId, authClient: new OAuth2Client({credentials: {access_token: token}})}) : getFirestore(initializeApp({projectId}))
  await writeReference(db, new Date())
  process.stdout.write(`Wrote ${CITIES.length} cities and app_config/mobile to ${projectId}.\n`)
}
