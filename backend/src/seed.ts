// Seeds the emulator with the reference data (cities, app_config/mobile) and the sample
// league "Fisher Hall". The league is played through the same services the API uses,
// with the clock moved along the season, so its documents are what real play produces.
//
// It stops on Sunday 27 December 2026, day 6 of week 4, the moment the app's bundled
// sample shows: Lake Effect Mob 106.9, Dew Point Dynasty 104.6, week still live.
// Emulator only. Safe to repeat: a second run finds the league and changes nothing.

import {fileURLToPath} from 'node:url'
import {CITIES} from './cities.ts'
import type {Actor, Deps} from './deps.ts'
import {SLOT_KEYS, draftTurn} from './game.ts'
import {fixtureSource, runIngest} from './ingest.ts'
import {createLeague, draftPick, joinLeague, startDraft} from './leagues.ts'
import {refs} from './model.ts'
import {writeReference} from './reference.ts'
import {FIXTURES_DIR, createDeps} from './runtime.ts'
import {runScore} from './score.ts'
import {runWeekClose} from './week_close.ts'

export const SAMPLE_LEAGUE_ID = 'fisher-hall'
const SAMPLE_DAY_DIR = new URL('../fixtures/cli-sample/', import.meta.url)
const SEASON_START = '2026-11-30'
// Debug accounts for the emulator. Not a secret: the Auth emulator accepts any password.
export const SEED_PASSWORD = 'fisher-hall'

// The league of app/assets/ui/sample-league.json (app/test/game/tool/build-sample-league.mjs):
// the same team names, rosters and seat order, so Firestore holds the league the app's
// screens were built on. Seat order decides the schedule: seat 0 plays seat 4 in week 4.
// Rosters are in slot order: rain, rain, snow, snow, temperature, temperature, flex, bench.
// Lake Effect Mob is the globe's bundled draft; the others are the prototype's prefilled
// rosters (public/demo.js), two of them changed so that no city is on two teams.
const TEAMS: {manager: string; team: string; cities: string[]}[] = [
  {manager: 'Soren', team: 'Lake Effect Mob', cities: ['New Orleans', 'Seattle', 'Buffalo', 'Denver', 'Chicago', 'Phoenix', 'San Antonio', 'Miami']},
  {manager: 'Michael', team: 'Squall Line', cities: ['Boston', 'Mobile', 'Minneapolis', 'Charlotte', 'Fargo', 'Anchorage', 'Rochester', 'Las Vegas']},
  {manager: 'Nick', team: 'Heat Dome', cities: ['San Francisco', 'Honolulu', 'Detroit', 'Austin', 'Nashville', 'Juneau', 'Duluth', 'Boise']},
  {manager: 'Brent', team: 'Cold Front Crew', cities: ['Houston', 'Charleston', 'Billings', 'Atlanta', 'Spokane', 'Indianapolis', 'Madison', 'Omaha']},
  {manager: 'Jack', team: 'Dew Point Dynasty', cities: ['Portland', 'Orlando', 'Cleveland', 'Reno', 'Kansas City', 'Sioux Falls', 'Bangor', 'Los Angeles']},
  {manager: 'Rohit', team: 'Jet Streamers', cities: ['Raleigh', 'Burlington', 'Milwaukee', 'Dallas', 'El Paso', 'Columbus', 'Des Moines', 'Tampa']},
  {manager: 'Jordan', team: 'Polar Vortex', cities: ['Jacksonville', 'Sacramento', 'Salt Lake City', 'Memphis', 'Tucson', 'Fairbanks', 'Erie', 'Pittsburgh']},
  {manager: 'Patrick', team: 'Fog Machine', cities: ['Washington', 'Savannah', 'Syracuse', 'Oklahoma City', 'Albuquerque', 'Caribou', 'Richmond', 'New York']},
]

const cityId = (name: string) => {
  const city = CITIES.find(c => c.name === name)
  if (!city) throw Error(`Seed names an unknown city "${name}"`)
  return city.city_id
}

export async function seed(deps: Deps, setNow: (at: Date) => void): Promise<'seeded' | 'already_seeded'> {
  if (deps.config.runtimeEnv !== 'emulator') throw Error('The seed runs on the emulator only.')
  const sample = refs(deps.db).league(SAMPLE_LEAGUE_ID).league
  if ((await sample.get()).exists) {
    deps.log.info('seed.skipped', {league_id: SAMPLE_LEAGUE_ID, reason: 'already seeded'})
    return 'already_seeded'
  }
  const started = Date.now()

  // Reference data the app reads.
  setNow(new Date('2026-11-23T15:00:00Z'))
  await writeReference(deps.db, deps.now(), deps.config.inviteUrlBase)

  // Eight debug accounts, then the league through the same services as the API.
  const actors: Actor[] = []
  for (const {manager} of TEAMS) {
    const uid = `seed-${manager.toLowerCase()}`
    await deps.auth.createUser({uid, email: `${manager.toLowerCase()}@fisher-hall.test`, password: SEED_PASSWORD, displayName: manager})
    actors.push({uid, name: manager, request_id: 'seed'})
  }
  const {invite_code} = await createLeague(deps, actors[0]!, {name: 'Fisher Hall', team_name: TEAMS[0]!.team, size: 8, season_start_date: SEASON_START, league_id: SAMPLE_LEAGUE_ID})
  for (let seat = 1; seat < 8; seat++) await joinLeague(deps, actors[seat]!, {invite_code, team_name: TEAMS[seat]!.team})
  await sample.update({is_sample: true})
  await startDraft(deps, actors[0]!, SAMPLE_LEAGUE_ID)
  for (let pick = 0; pick < 8 * SLOT_KEYS.length; pick++) {
    const seat = draftTurn(8, pick)!
    await draftPick(deps, actors[seat]!, SAMPLE_LEAGUE_ID, cityId(TEAMS[seat]!.cities[Math.floor(pick / 8)]!))
  }

  // The recorded reports through Saturday, then Sunday as the prototype saw it that
  // afternoon: a few morning reports, later replaced at the source (fixtures/cli-sample).
  await runIngest({...deps, climateSource: fixtureSource(FIXTURES_DIR)}, 'seed', {from_date: SEASON_START, to_date: '2026-12-26'})
  await runIngest({...deps, climateSource: fixtureSource(SAMPLE_DAY_DIR)}, 'seed', {from_date: '2026-12-27', to_date: '2026-12-27'})
  // Four Mondays at 12:05 Central, then Sunday afternoon of week 4.
  for (const monday of ['2026-11-30', '2026-12-07', '2026-12-14', '2026-12-21']) {
    setNow(new Date(`${monday}T18:05:00Z`))
    await runWeekClose(deps, 'seed')
  }
  setNow(new Date('2026-12-27T18:00:00Z'))
  await runScore(deps, 'seed')
  deps.log.info('seed.completed', {league_id: SAMPLE_LEAGUE_ID, week: 4, duration_ms: Date.now() - started})
  return 'seeded'
}

// True when this file is the script that was started, not when a test imports it.
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  let now = new Date()
  const deps = createDeps({now: () => now})
  const result = await seed(deps, at => { now = at })
  process.stdout.write(`Fisher Hall: ${result}. Sign in on the Auth emulator as soren@fisher-hall.test (or michael@, nick@, brent@, jack@, rohit@, jordan@, patrick@), password "${SEED_PASSWORD}".\n`)
}
