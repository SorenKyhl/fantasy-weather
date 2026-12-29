// The seeded sample league. The app's screens were built on a bundled sample of week 4
// (Lake Effect Mob 106.9, Dew Point Dynasty 104.6). When the app switches to Firestore it
// must find the same league there, produced by ingest and the score run, not typed in.
import {test, before} from 'node:test'
import assert from 'node:assert/strict'
import {loadConfig} from '../../src/config.ts'
import {createDeps} from '../../src/runtime.ts'
import {SAMPLE_LEAGUE_ID, seed} from '../../src/seed.ts'
import type {Deps} from '../../src/deps.ts'
import {clearEmulators} from './support.ts'

let deps: Deps
let now = new Date()
const setNow = (at: Date) => { now = at }
const logs: {severity: string; message: string}[] = []

before(async () => {
  await clearEmulators()
  const config = loadConfig({...process.env, PORT: '8090', INGEST_SOURCE: 'fixtures', EVENT_SINK_PATH: '.local/test-seed-events.jsonl'})
  deps = createDeps({config, now: () => now, write: line => logs.push(JSON.parse(line))})
})

const doc = async (path: string) => (await deps.db.doc(path).get()).data()!

test('the seed plays Fisher Hall to day 6 of week 4, with the numbers the app shows', async () => {
  assert.equal(await seed(deps, setNow), 'seeded')
  const league = await doc(`leagues/${SAMPLE_LEAGUE_ID}`)
  assert.deepEqual([league.name, league.is_sample, league.status, league.current_week, league.size], ['Fisher Hall', true, 'active', 4, 8])

  const game = await doc(`leagues/${SAMPLE_LEAGUE_ID}/weeks/4/matchups/m1`)
  const [home, away] = await Promise.all([doc(`leagues/${SAMPLE_LEAGUE_ID}/teams/${game.home_team_id}`), doc(`leagues/${SAMPLE_LEAGUE_ID}/teams/${game.away_team_id}`)])
  assert.deepEqual([home.name, away.name], ['Lake Effect Mob', 'Dew Point Dynasty'])
  assert.deepEqual([game.status, game.home_points, game.away_points], ['live', 106.9, 104.6])

  // Three closed weeks: 12 games, so 12 wins and 12 losses among eight teams.
  const standings = await doc(`leagues/${SAMPLE_LEAGUE_ID}/standings/current`)
  assert.equal(standings.through_week, 3)
  assert.equal(standings.rows.length, 8)
  const sum = (key: string) => standings.rows.reduce((total: number, row: Record<string, number>) => total + row[key]!, 0)
  assert.equal(sum('wins') + sum('ties') / 2, 12)
  assert.equal(sum('wins'), sum('losses'))

  // The table, against the one in the app's sample. The top four match. Below them one
  // game differs: the app's sample has Heat Dome 1-2 and Jet Streamers 0-3. Heat Dome
  // starts Juneau, which has no daily climate report, so it never scores here; the
  // prototype reads weeks 1 and 2 from NOAA's archive, which has Juneau. This is the
  // open question on the weather source (done report), stated here so that a change of
  // source shows up as a failing test and not as a surprise.
  const names = new Map((await deps.db.collection(`leagues/${SAMPLE_LEAGUE_ID}/teams`).get()).docs.map(t => [t.id, t.data().name]))
  assert.deepEqual(standings.rows.map((row: {team_id: string; wins: number; losses: number}) => `${names.get(row.team_id)} ${row.wins}-${row.losses}`),
    ['Cold Front Crew 3-0', 'Squall Line 3-0', 'Lake Effect Mob 2-1', 'Dew Point Dynasty 1-2', 'Fog Machine 1-2', 'Polar Vortex 1-2', 'Jet Streamers 1-2', 'Heat Dome 0-3'])

  // No city is on two teams, and the app's reference data is there.
  const lineups = await deps.db.collection(`leagues/${SAMPLE_LEAGUE_ID}/weeks/5/lineups`).get()
  assert.equal(new Set(lineups.docs.flatMap(l => Object.values(l.data().slots))).size, 64)
  assert.equal((await deps.db.collection('cities').count().get()).data().count, 72)
  assert.equal((await doc('app_config/mobile')).kill_switch, false)
  assert.deepEqual(logs.filter(l => l.severity === 'ERROR'), [])
})

test('a second seed changes nothing', async () => {
  const before = (await deps.db.collection('events').count().get()).data().count
  assert.equal(await seed(deps, setNow), 'already_seeded')
  assert.equal((await deps.db.collection('events').count().get()).data().count, before)
})
