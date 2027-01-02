// The seeded sample league. The app's screens were built on a bundled sample of week 4
// (Lake Effect Mob 106.9, Dew Point Dynasty 104.6). When the app switches to Firestore it
// must find the same league there, produced by ingest and the score run, not typed in.
import {test, before} from 'node:test'
import assert from 'node:assert/strict'
import {loadConfig} from '../../src/config.ts'
import {createDeps} from '../../src/runtime.ts'
import {exportSample, importSample} from '../../src/sample.ts'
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

  // Both people of a game read one projection, one expected finish and one win chance
  // from this document. The app's sample (app/assets/ui/sample-league.json, "sunday")
  // has the same numbers: New Orleans at rain is projected 10.33 and expected 28.33.
  const neworleans = game.home_slots[0]
  assert.deepEqual([neworleans.city_id, neworleans.points, neworleans.projected_points, neworleans.expected_points], ['new-orleans', 27, 10.33, 28.33])
  const sumOf = (slots: Record<string, number>[], key: string) => Math.round(slots.reduce((total, slot) => total + slot[key]!, 0) * 100) / 100
  assert.equal(game.home_projected_points, sumOf(game.home_slots, 'projected_points'))
  assert.equal(game.home_expected_points, sumOf(game.home_slots, 'expected_points'))
  assert.ok(game.home_win_chance >= 1 && game.home_win_chance <= 99, `win chance ${game.home_win_chance}`)
  assert.equal(game.home_win_chance > 50, game.home_expected_points > game.away_expected_points)
  // A final game is settled, and next week's game is projected from its lineups.
  const [last, next] = await Promise.all([doc(`leagues/${SAMPLE_LEAGUE_ID}/weeks/3/matchups/m1`), doc(`leagues/${SAMPLE_LEAGUE_ID}/weeks/5/matchups/m1`)])
  assert.deepEqual([last.status, last.home_win_chance, last.home_expected_points], ['final', last.home_points > last.away_points ? 100 : 0, last.home_points])
  assert.deepEqual([next.status, next.home_points, next.home_expected_points], ['upcoming', null, next.home_projected_points])
  assert.equal(next.home_slots.length, 7)
  assert.ok(next.home_projected_points > 0 && next.home_win_chance >= 1 && next.home_win_chance <= 99)

  // Three closed weeks: 12 games, so 12 wins and 12 losses among eight teams.
  const standings = await doc(`leagues/${SAMPLE_LEAGUE_ID}/standings/current`)
  assert.equal(standings.through_week, 3)
  // The league's own projection error, from its 12 final games. (The sample says 27.89:
  // the prototype takes weeks 1 and 2 from NOAA's archive, so its final scores differ.)
  const finals = (await Promise.all([1, 2, 3].map(w => deps.db.collection(`leagues/${SAMPLE_LEAGUE_ID}/weeks/${w}/matchups`).get()))).flatMap(q => q.docs.map(d => d.data()))
  const squares = finals.map(g => (g.home_points - g.away_points - g.home_projected_points + g.away_projected_points) ** 2)
  assert.equal(finals.length, 12)
  assert.equal(standings.margin_error, Math.round(Math.sqrt(squares.reduce((a, b) => a + b, 0) / 12) * 100) / 100)
  assert.equal(standings.rows.length, 8)
  const sum = (key: string) => standings.rows.reduce((total: number, row: Record<string, number>) => total + row[key]!, 0)
  assert.equal(sum('wins') + sum('ties') / 2, 12)
  assert.equal(sum('wins'), sum('losses'))

  // The table is the one in the app's sample: the same order and the same records.
  const names = new Map((await deps.db.collection(`leagues/${SAMPLE_LEAGUE_ID}/teams`).get()).docs.map(t => [t.id, t.data().name]))
  assert.deepEqual(standings.rows.map((row: {team_id: string; wins: number; losses: number}) => `${names.get(row.team_id)} ${row.wins}-${row.losses}`),
    ['Cold Front Crew 3-0', 'Squall Line 3-0', 'Lake Effect Mob 2-1', 'Dew Point Dynasty 1-2', 'Polar Vortex 1-2', 'Fog Machine 1-2', 'Heat Dome 1-2', 'Jet Streamers 0-3'])

  // No city is on two teams, and the app's reference data is there.
  const lineups = await deps.db.collection(`leagues/${SAMPLE_LEAGUE_ID}/weeks/5/lineups`).get()
  assert.equal(new Set(lineups.docs.flatMap(l => Object.values(l.data().slots))).size, 64)
  assert.equal((await deps.db.collection('cities').count().get()).data().count, 72)
  const config = await doc('app_config/mobile')
  assert.equal(config.kill_switch, false)
  // The app builds "1 point for each 0.1 in" from these, not from its own copy.
  assert.deepEqual(config.scoring_rates.rain, {points: 1, per: 0.1})
  // A member's app builds the invite link of its league from this and the invite code.
  assert.equal(config.invite_url_base, deps.config.inviteUrlBase)
  assert.deepEqual(logs.filter(l => l.severity === 'ERROR'), [])
})

test('a second seed changes nothing', async () => {
  const before = (await deps.db.collection('events').count().get()).data().count
  assert.equal(await seed(deps, setNow), 'already_seeded')
  assert.equal((await deps.db.collection('events').count().get()).data().count, before)
})

test('the copy for the cloud holds the league and its reports, and none of its managers', async () => {
  // In the cloud nobody may sign in as a Fisher Hall manager, so the league cannot be
  // changed by a person: no member, no user and no account goes over.
  const docs = await exportSample(deps.db)
  const paths = docs.map(d => d.path)
  assert.ok(paths.includes(`leagues/${SAMPLE_LEAGUE_ID}`) && paths.includes(`leagues/${SAMPLE_LEAGUE_ID}/weeks/4/matchups/m1`))
  assert.equal(paths.filter(p => p.includes('/teams/')).length, 8)
  assert.deepEqual(paths.filter(p => p.includes('/members/') || p.startsWith('users/') || p.startsWith('events/')), [])
  assert.ok(paths.filter(p => p.startsWith('cities/')).length > 1900)
  // The file is JSON: a timestamp must come back as a timestamp, or the app cannot read it.
  const league = JSON.parse(JSON.stringify(docs)).find((d: {path: string}) => d.path === `leagues/${SAMPLE_LEAGUE_ID}`).data
  assert.deepEqual(Object.keys(league.created_at), ['$timestamp'])
  // A second copy must not overwrite a league that the hourly runs have moved on.
  await assert.rejects(importSample(deps.db, docs), /already has the league/)
})
