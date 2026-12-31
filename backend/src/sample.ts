// Copies the sample league Fisher Hall from the emulator to the cloud project, so that a
// person who has not signed in with Google has a real league to look at.
//
//   node src/sample.ts export <file>   on the emulator, after the seed: league → file
//   node src/sample.ts import <file>   to the cloud project (scripts/cloud-dev.sh sample)
//
// What is copied: the league with its teams, weeks, lineups, matchups and standings, and
// the daily reports of its weeks. What is not: its eight managers. They get no account,
// no member document and no user document in the cloud, so nobody can sign in as one and
// the league cannot be changed by a person. It is otherwise a normal league: the hourly
// runs score it and move it through its season.

import {readFileSync, writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {initializeApp} from 'firebase-admin/app'
import {Timestamp, getFirestore} from 'firebase-admin/firestore'
import type {DocumentReference, Firestore} from 'firebase-admin/firestore'
import {refs} from './model.ts'
import type {LeagueDoc} from './model.ts'
import {cloudFirestore} from './reference.ts'
import {SAMPLE_LEAGUE_ID} from './seed.ts'
import {weekEndDate} from './time.ts'

type Stored = {path: string; data: unknown}
const NOT_COPIED = ['members']

// JSON has no timestamp: {"$timestamp": milliseconds} stands for one.
const toJson = (value: unknown): unknown =>
  value instanceof Timestamp ? {$timestamp: value.toMillis()}
  : Array.isArray(value) ? value.map(toJson)
  : value && typeof value === 'object' ? Object.fromEntries(Object.entries(value).map(([k, v]) => [k, toJson(v)]))
  : value
const fromJson = (value: unknown): unknown =>
  Array.isArray(value) ? value.map(fromJson)
  : value && typeof value === 'object'
    ? '$timestamp' in value ? Timestamp.fromMillis(value.$timestamp as number) : Object.fromEntries(Object.entries(value).map(([k, v]) => [k, fromJson(v)]))
  : value

async function tree(doc: DocumentReference, out: Stored[]): Promise<Stored[]> {
  const snap = await doc.get()
  if (snap.exists) out.push({path: doc.path, data: toJson(snap.data())})
  for (const collection of await doc.listCollections()) {
    if (NOT_COPIED.includes(collection.id)) continue
    for (const child of await collection.listDocuments()) await tree(child, out)
  }
  return out
}

export async function exportSample(db: Firestore): Promise<Stored[]> {
  const league = refs(db).league(SAMPLE_LEAGUE_ID).league
  const data = (await league.get()).data() as LeagueDoc | undefined
  if (!data) throw Error(`The emulator has no league "${SAMPLE_LEAGUE_ID}". Run the seed first.`)
  const docs = await tree(league, [])
  const readings = await refs(db).readings.where('date', '>=', data.season_start_date).where('date', '<=', weekEndDate(data.season_start_date, data.current_week)).get()
  return [...docs, ...readings.docs.map(d => ({path: d.ref.path, data: toJson(d.data())}))]
}

// Writes the league as it was exported. A daily report the cloud already has is left
// alone: the cloud's own ingest is newer than the recorded one.
export async function importSample(db: Firestore, docs: Stored[]): Promise<{written: number; kept: number}> {
  if ((await refs(db).league(SAMPLE_LEAGUE_ID).league.get()).exists) throw Error(`The project already has the league "${SAMPLE_LEAGUE_ID}". Nothing was written.`)
  const isReading = (d: Stored) => d.path.startsWith('cities/')
  const readingRefs = docs.filter(isReading).map(d => db.doc(d.path))
  const have = new Set<string>()
  for (let i = 0; i < readingRefs.length; i += 300) for (const snap of await db.getAll(...readingRefs.slice(i, i + 300))) if (snap.exists) have.add(snap.ref.path)
  const writes = docs.filter(d => !have.has(d.path))
  // The league document goes last: the hourly runs find the league only when it is complete.
  writes.sort((a, b) => Number(a.path === `leagues/${SAMPLE_LEAGUE_ID}`) - Number(b.path === `leagues/${SAMPLE_LEAGUE_ID}`))
  for (let i = 0; i < writes.length; i += 400) {
    const batch = db.batch()
    for (const d of writes.slice(i, i + 400)) batch.set(db.doc(d.path), fromJson(d.data) as FirebaseFirestore.DocumentData)
    await batch.commit()
  }
  return {written: writes.length, kept: have.size}
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [command, file] = process.argv.slice(2)
  const projectId = process.env.GCLOUD_PROJECT
  if (!projectId || !file || (command !== 'export' && command !== 'import')) throw Error('Usage: GCLOUD_PROJECT=… node src/sample.ts <export|import> <file>')
  if (command === 'export') {
    if (!process.env.FIRESTORE_EMULATOR_HOST) throw Error('export reads the emulator: FIRESTORE_EMULATOR_HOST is not set.')
    const docs = await exportSample(getFirestore(initializeApp({projectId})))
    writeFileSync(file, JSON.stringify(docs))
    process.stdout.write(`Exported ${docs.length} documents of ${SAMPLE_LEAGUE_ID} to ${file}.\n`)
  } else {
    if (process.env.FIRESTORE_EMULATOR_HOST) throw Error('import writes to the cloud project: unset FIRESTORE_EMULATOR_HOST.')
    const result = await importSample(cloudFirestore(projectId), JSON.parse(readFileSync(file, 'utf8')))
    process.stdout.write(`Imported ${SAMPLE_LEAGUE_ID} into ${projectId}: ${result.written} documents written, ${result.kept} daily reports already there.\n`)
  }
}
