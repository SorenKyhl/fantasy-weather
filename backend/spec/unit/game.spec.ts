import {test} from 'node:test'
import assert from 'node:assert/strict'
import {CITIES} from '../../src/cities.ts'
import {draftTurn, pairings, poolCityIds} from '../../src/game.ts'
import {EVENT_NAME} from '../../src/track.ts'
import {isoWeek, nextSeasonStart, noonCentral, seasonEnd, weeksStarted} from '../../src/time.ts'
import {newErrorRef, uuidv7, CLIENT_REF_PATTERN} from '../../src/ids.ts'

test('the draft snakes: the last seat of a round picks first in the next', () => {
  // Without the reversal, seat 0 would get the best city of every round.
  assert.deepEqual(Array.from({length: 8}, (_, n) => draftTurn(4, n)), [0, 1, 2, 3, 3, 2, 1, 0])
  assert.equal(draftTurn(4, 32), null)
})

test('each week every team plays once, and eight teams meet everyone in seven weeks', () => {
  for (const size of [2, 4, 6, 8]) {
    for (let week = 1; week <= 7; week++) {
      assert.deepEqual(pairings(size, week).flat().sort(), Array.from({length: size}, (_, i) => i), `size ${size} week ${week}`)
    }
  }
  const met = new Set<string>()
  for (let week = 1; week <= 7; week++) for (const [a, b] of pairings(8, week)) met.add([a, b].sort().join('-'))
  assert.equal(met.size, 28)
})

test('pairings match the prototype: in week 4 seat 0 plays seat 4', () => {
  // games(4) in public/demo.js. The seeded Fisher Hall puts Dew Point Dynasty at seat 4
  // so that the app's week 4 matchup is the one the backend makes.
  assert.deepEqual(pairings(8, 4), [[0, 4], [5, 3], [6, 2], [7, 1]])
})

test('a league leaves cities undrafted for swaps, and offers none that cannot score', () => {
  // A city with no climate report station would score nothing all season. Jackson was
  // one; Cheyenne took its place and has a station, so all 72 cities can be drafted.
  assert.equal(poolCityIds(8).length, 72)
  assert.ok(poolCityIds(8).includes('cheyenne') && !poolCityIds(8).includes('jackson'))
  assert.deepEqual(CITIES.filter(c => !c.nws_cli_id).map(c => c.city_id), [])
  assert.equal(poolCityIds(2).length, 18)
})

test('the week turns at Monday 12:00 in Chicago, in winter and in summer time', () => {
  // The lineup lock uses this instant. One hour off would lock an hour early or late.
  assert.equal(noonCentral('2026-12-07').toISOString(), '2026-12-07T18:00:00.000Z')
  assert.equal(noonCentral('2026-07-06').toISOString(), '2026-07-06T17:00:00.000Z')
})

test('the season calendar counts started weeks and ends a week after the last start', () => {
  const start = '2026-11-30'
  assert.equal(weeksStarted(start, 7, new Date('2026-11-30T17:59:59Z')), 0)
  assert.equal(weeksStarted(start, 7, new Date('2026-11-30T18:00:00Z')), 1)
  assert.equal(weeksStarted(start, 7, new Date('2027-06-01T00:00:00Z')), 7)
  assert.equal(seasonEnd(start, 7).toISOString(), '2027-01-18T18:00:00.000Z')
})

test('a new league starts on the next Monday whose lock is still ahead', () => {
  assert.equal(nextSeasonStart(new Date('2026-12-01T15:00:00Z')), '2026-12-07')
  assert.equal(nextSeasonStart(new Date('2026-12-07T17:00:00Z')), '2026-12-07') // Monday 11:00 Central
  assert.equal(nextSeasonStart(new Date('2026-12-07T18:00:00Z')), '2026-12-14') // Monday noon: locked
})

test('ISO weeks match the prototype across a year end', () => {
  // Normals are stored per ISO week; a wrong week number reads the wrong normal.
  assert.deepEqual(['2026-12-21', '2026-12-28', '2027-01-04'].map(isoWeek), [52, 53, 1])
})

test('a server event is named server.<feature>.<action>', () => {
  assert.ok(EVENT_NAME.test('server.ingest.completed'))
  // client.* names belong to the app, which writes them under the Firestore rules.
  for (const bad of ['client.swap.made', 'ingest.completed', 'server.ingest', 'Server.Ingest.Completed']) assert.ok(!EVENT_NAME.test(bad), bad)
})

test('ids: event ids sort by time and error refs can be read aloud', () => {
  const a = uuidv7(new Date('2026-12-01T00:00:00Z')), b = uuidv7(new Date('2026-12-01T00:00:01Z'))
  assert.ok(a < b)
  assert.match(a, /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/)
  assert.match(newErrorRef(), /^R-[2-9A-HJ-NP-Z]{8}$/)
  assert.ok(new RegExp(CLIENT_REF_PATTERN).test('C-ABCD2345'))
})

test('a log field cannot replace the line\'s name, severity or time', async () => {
  // A client problem once carried a field called "message" and the line lost its name.
  const {createLogger} = await import('../../src/log.ts')
  const lines: string[] = []
  createLogger(l => lines.push(l)).warn('client.problem.reported', {message: 'oops', severity: 'DEBUG', timestamp: 'never', user_id: 'u1', week: 3, empty: null})
  const line = JSON.parse(lines[0]!)
  assert.deepEqual([line.message, line.severity], ['client.problem.reported', 'WARNING'])
  assert.notEqual(line.timestamp, 'never')
  assert.deepEqual(line['logging.googleapis.com/labels'], {service_name: 'fs-api', source: 'server', user_id: 'u1', week: '3'})
  assert.ok(!('empty' in line))
})
