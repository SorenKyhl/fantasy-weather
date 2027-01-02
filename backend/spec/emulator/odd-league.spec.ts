// A league of odd size, and a league whose size the owner changes. One team sits out each
// week: its lineup must still be scored, its bye must not count as a loss, and nothing in
// the weekly runs may take the missing opponent for an error.
import {test, before, after} from 'node:test'
import assert from 'node:assert/strict'
import {draftTurn, poolCityIds, schedule, teamId} from '../../src/game.ts'
import type {MatchupDoc, StandingsRow} from '../../src/model.ts'
import {clearEmulators, emailUser, startApi} from './support.ts'
import type {TestApi, TestUser} from './support.ts'

let api: TestApi
let people: TestUser[]
const doc = async (path: string) => (await api.deps.db.doc(path).get()).data()!
const ok = (res: {status: number; body: any}) => { assert.ok(res.status < 300, JSON.stringify(res.body)); return res.body } // eslint-disable-line @typescript-eslint/no-explicit-any
const refused = (res: {status: number; body: {code: string}}, status: number, code: string) => assert.deepEqual([res.status, res.body.code], [status, code])

before(async () => {
  await clearEmulators()
  api = await startApi('2026-12-01T15:00:00Z')
  people = await Promise.all(['a', 'b', 'c', 'd'].map(n => emailUser(`${n}@example.test`)))
})
after(() => api.close())

async function lobby(size: number, joiners: number) {
  api.setNow('2026-12-01T15:00:00Z')
  const created = ok(await api.call('POST', '/leagues', people[0]!.token, {name: `Odd ${size}`, team_name: 'Team 1', size}))
  for (let i = 1; i <= joiners; i++) ok(await api.call('POST', '/leagues/join', people[i]!.token, {invite_code: created.invite_code, team_name: `Team ${i + 1}`}))
  return created.league_id as string
}

test('three people play a season week: two meet, the third has a bye that is scored and is no loss', async () => {
  const id = await lobby(3, 2)
  ok(await api.call('POST', `/leagues/${id}/draft/start`, people[0]!.token))
  const pool: string[] = (await doc(`leagues/${id}`)).city_ids
  assert.equal(pool.length, 27)
  for (let n = 0; n < 24; n++) ok(await api.call('POST', `/leagues/${id}/draft/picks`, people[draftTurn(3, n)!]!.token, {city_id: pool[n]}))

  // The season is laid out at the end of the draft: each week one game and one bye.
  for (let week = 1; week <= 7; week++) {
    const {games, bye} = schedule(3, week)
    const docs = (await api.deps.db.collection(`leagues/${id}/weeks/${week}/matchups`).get()).docs
    assert.deepEqual(docs.map(d => d.id).sort(), ['bye', 'm1'])
    const game = docs.find(d => d.id === 'm1')!.data(), sitsOut = docs.find(d => d.id === 'bye')!.data()
    assert.deepEqual([game.home_team_id, game.away_team_id, game.bye], [teamId(games[0]![0]), teamId(games[0]![1]), undefined])
    assert.deepEqual([sitsOut.home_team_id, sitsOut.away_team_id, sitsOut.bye], [teamId(bye!), null, true])
  }
  // The end of the draft projects week 1 at once, for the team with the bye too.
  const planned = await doc(`leagues/${id}/weeks/1/matchups/bye`) as MatchupDoc
  assert.equal(planned.home_slots.length, 7)
  assert.ok(planned.home_projected_points! > 0)
  assert.deepEqual([planned.away_slots, planned.away_bench, planned.away_projected_points, planned.home_win_chance], [[], null, null, null])

  // The team with the bye still sets its lineup: the week's points are its own.
  const byeTeam = planned.home_team_id, byePerson = people[Number(byeTeam.slice(5)) - 1]!
  const slots = (await doc(`leagues/${id}/weeks/1/lineups/${byeTeam}`)).slots
  ok(await api.call('PUT', `/leagues/${id}/lineup`, byePerson.token, {slots: {...slots, flex: slots.bench, bench: slots.flex}}))

  // Week 1 is played and closed.
  api.setNow('2026-12-07T18:05:00Z')
  ok(await api.call('POST', '/internal/week-close'))
  api.setNow('2026-12-10T14:00:00Z')
  ok(await api.call('POST', '/internal/ingest'))
  ok(await api.call('POST', '/internal/score'))
  const live = await doc(`leagues/${id}/weeks/1/matchups/bye`) as MatchupDoc
  assert.equal(live.status, 'live')
  assert.ok(live.home_points! > 0)
  assert.equal(live.home_slots.find(s => s.slot === 'flex')!.city_id, slots.bench)
  api.setNow('2026-12-14T18:05:00Z')
  ok(await api.call('POST', '/internal/ingest'))
  ok(await api.call('POST', '/internal/score'))
  const closed = ok(await api.call('POST', '/internal/week-close'))
  assert.deepEqual([closed.weeks_closed, closed.weeks_opened, closed.leagues_failed], [1, 1, 0])
  assert.deepEqual(api.logs.filter(l => l.severity === 'ERROR'), [])

  const bye = await doc(`leagues/${id}/weeks/1/matchups/bye`) as MatchupDoc, game = await doc(`leagues/${id}/weeks/1/matchups/m1`) as MatchupDoc
  assert.deepEqual([bye.status, game.status], ['final', 'final'])
  assert.deepEqual([bye.away_points, bye.away_expected_points, bye.home_win_chance], [null, null, null])
  assert.equal(bye.home_expected_points, bye.home_points)

  // Standings: the winner first. The team with the bye has no game and no loss; its
  // week's points are its own.
  const {rows}: {rows: StandingsRow[]} = await doc(`leagues/${id}/standings/current`) as {rows: StandingsRow[]}
  const winner = game.home_points! > game.away_points! ? game.home_team_id : game.away_team_id!
  assert.equal(rows[0]!.team_id, winner)
  assert.deepEqual(rows.find(r => r.team_id === byeTeam), {team_id: byeTeam, wins: 0, losses: 0, ties: 0, points_for: bye.home_points, points_against: 0, byes: 1})
  assert.deepEqual(rows.map(r => r.wins + r.losses + r.byes), [1, 1, 1])
  // Next week's lineups exist for all three, and its bye is projected.
  assert.equal((await api.deps.db.collection(`leagues/${id}/weeks/3/lineups`).get()).size, 3)
  assert.ok((await doc(`leagues/${id}/weeks/3/matchups/bye`)).home_projected_points > 0)
  // The person can mark the bye week as seen, like any result.
  assert.equal((await api.call('PUT', `/leagues/${id}/seen`, byePerson.token, {week: 1})).status, 200)

  // A second run of everything changes nothing.
  const all = async () => JSON.stringify((await Promise.all([1, 2, 3].map(w => api.deps.db.collection(`leagues/${id}/weeks/${w}/matchups`).get()))).map(s => s.docs.map(d => d.data())).concat([await doc(`leagues/${id}/standings/current`)] as never))
  const state = await all()
  for (const run of ['ingest', 'score', 'week-close']) ok(await api.call('POST', `/internal/${run}`))
  assert.equal(await all(), state)
})

test('the owner changes the size before the draft, and nobody who is in loses a seat', async () => {
  const id = await lobby(4, 3)
  const [owner, second, third, fourth] = people as [TestUser, TestUser, TestUser, TestUser]
  const size = (who: TestUser, n: unknown) => api.call('PUT', `/leagues/${id}/size`, who.token, {size: n})
  refused(await size(second, 6), 403, 'league/owner_only')
  for (const bad of [1, 9, 0]) refused(await size(owner, bad), 400, 'league/invalid_size')
  refused(await size(owner, 2.5), 400, 'request/invalid')
  refused(await size(owner, 3), 409, 'league/size_below_joined')

  // Larger: more seats and a larger pool of cities to draft from. Odd sizes are fine.
  assert.deepEqual(ok(await size(owner, 7)), {league_id: id, size: 7, previous_size: 4, teams_joined: 4, teams_moved: 0})
  assert.deepEqual([(await doc(`leagues/${id}`)).size, (await doc(`leagues/${id}`)).city_ids], [7, poolCityIds(7)])
  refused(await api.call('POST', `/leagues/${id}/draft/start`, owner.token), 409, 'draft/league_not_full')

  // The second person leaves: seat 1 is free, seats 2 and 3 are taken. Smaller, to the
  // three who are in: the person in the seat past the end moves into the free one, and
  // every record of their team moves with them.
  ok(await api.call('DELETE', `/leagues/${id}/membership`, second.token))
  api.setNow('2026-12-01T15:01:00Z') // event ids of one millisecond have no order
  assert.deepEqual(ok(await size(owner, 3)), {league_id: id, size: 3, previous_size: 7, teams_joined: 3, teams_moved: 1})
  const teams = (await api.deps.db.collection(`leagues/${id}/teams`).get()).docs.map(d => [d.id, d.data().seat, d.data().name, d.data().owner_uid])
  assert.deepEqual(teams, [['team-1', 0, 'Team 1', owner.uid], ['team-2', 1, 'Team 4', fourth.uid], ['team-3', 2, 'Team 3', third.uid]])
  assert.equal((await doc(`leagues/${id}/members/${fourth.uid}`)).team_id, 'team-2')
  assert.equal((await doc(`users/${fourth.uid}`)).leagues[id].team_id, 'team-2')
  assert.equal((await doc(`leagues/${id}`)).city_ids.length, 27)
  const event = (await api.events()).findLast(e => e.event === 'server.league.resized')!
  assert.deepEqual([event.league_id, event.user_id, event.properties.size, event.properties.teams_moved], [id, owner.uid, 3, 1])

  // Full now: the draft starts, in seat order, and after that the size is fixed.
  ok(await api.call('POST', `/leagues/${id}/draft/start`, owner.token))
  refused(await size(owner, 4), 409, 'league/size_locked')
  const pool: string[] = (await doc(`leagues/${id}`)).city_ids
  refused(await api.call('POST', `/leagues/${id}/draft/picks`, third.token, {city_id: pool[0]}), 409, 'draft/not_your_turn')
  ok(await api.call('POST', `/leagues/${id}/draft/picks`, owner.token, {city_id: pool[0]}))
  ok(await api.call('POST', `/leagues/${id}/draft/picks`, fourth.token, {city_id: pool[1]}))
})
