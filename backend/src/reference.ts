// Reference data the app reads from Firestore: the 72 cities and app_config/mobile.
// The emulator seed writes it; `make seed-reference-dev` writes it to the cloud project
// once that exists (docs/deploy.md). Safe to repeat.

import {fileURLToPath} from 'node:url'
import {initializeApp} from 'firebase-admin/app'
import {getFirestore} from 'firebase-admin/firestore'
import type {Firestore} from 'firebase-admin/firestore'
import {CITIES} from './cities.ts'

export async function writeReference(db: Firestore, now: Date): Promise<void> {
  const batch = db.batch()
  for (const {city_id, ...city} of CITIES) batch.set(db.collection('cities').doc(city_id), city)
  // The kill switch is set by hand later. A repeat run must not reset it.
  const config = db.doc('app_config/mobile')
  if (!(await config.get()).exists) batch.set(config, {minimum_build: 1, kill_switch: false, updated_at: now})
  await batch.commit()
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const projectId = process.env.GCLOUD_PROJECT
  if (!projectId) throw Error('GCLOUD_PROJECT is not set.')
  await writeReference(getFirestore(initializeApp({projectId})), new Date())
  process.stdout.write(`Wrote ${CITIES.length} cities and app_config/mobile to ${projectId}.\n`)
}
