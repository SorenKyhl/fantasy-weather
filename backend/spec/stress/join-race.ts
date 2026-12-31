// A stress run, not part of `make test`: `make stress-join`.
//
// The question: when more people join a league at the same instant than it has seats,
// can a league end with too many teams or with one seat taken twice? Each round makes
// LEAGUES four-team leagues and sends RACERS people at the three open seats of each, all
// at once, so the emulator is under far more load than in the test suite. It prints every
// kind of answer it saw, and fails on a wrong end state or on any answer that is not
// "joined", "league/full" or "request/busy".
import assert from 'node:assert/strict'
import {clearEmulators, emailUser, startApi} from '../emulator/support.ts'

const ROUNDS = Number(process.env.ROUNDS ?? 50), LEAGUES = 4, RACERS = 6
await clearEmulators()
const api = await startApi('2026-12-01T15:00:00Z', c => ({...c, maxLeaguesPerPerson: 100_000}))
const owner = await emailUser('stress-owner@example.test')
const racers = await Promise.all(Array.from({length: LEAGUES * RACERS}, (_, i) => emailUser(`stress-${i}@example.test`)))
const seen: Record<string, number> = {}
const started = Date.now()
let busyRounds = 0

for (let round = 1; round <= ROUNDS; round++) {
  const leagues = await Promise.all(Array.from({length: LEAGUES}, async (_, l) =>
    (await api.call('POST', '/leagues', owner.token, {name: `Stress ${round}-${l}`, team_name: 'Owner', size: 4})).body))
  const answers = await Promise.all(racers.map((racer, i) =>
    api.call('POST', '/leagues/join', racer.token, {invite_code: leagues[i % LEAGUES].invite_code, team_name: `Racer ${i}`})))
  let busy = 0
  for (const a of answers) {
    const kind = a.status === 200 ? '200 joined' : `${a.status} ${a.body.code}`
    seen[kind] = (seen[kind] ?? 0) + 1
    if (a.body.code === 'request/busy') busy++
    if (['200 joined', '409 league/full', '409 request/busy'].includes(kind)) continue
    // The log line with the same ref says why: the runbook's way to find a cause.
    const line = api.logs.find(l => l.severity === "ERROR" && JSON.stringify(l).includes(a.body.ref))
    assert.fail(`round ${round}: unexpected answer ${kind} (ref ${a.body.ref}): ${JSON.stringify(line).slice(0, 1500)}`)
  }
  if (busy) busyRounds++
  for (const league of leagues) {
    const teams = (await api.deps.db.collection(`leagues/${league.league_id}/teams`).get()).docs.map(d => d.data())
    const members = await api.deps.db.collection(`leagues/${league.league_id}/members`).count().get()
    const joined = answers.filter((a, i) => leagues[i % LEAGUES] === league && a.status === 200).length
    // Never more teams than seats, never a seat twice, and exactly the people who were told "joined".
    assert.ok(teams.length <= 4, `round ${round}: ${teams.length} teams in a four-team league`)
    assert.deepEqual(teams.map(t => t.seat).sort(), Array.from({length: teams.length}, (_, s) => s), `round ${round}: seats`)
    assert.equal(teams.length, 1 + joined, `round ${round}: teams against "joined" answers`)
    assert.equal(members.data().count, teams.length, `round ${round}: members against teams`)
    // Without a busy answer every seat is filled; a busy racer left a seat open and may retry.
    if (!busy) assert.equal(teams.length, 4, `round ${round}: a seat stayed open with no busy answer`)
  }
}
await api.close()
process.stdout.write(JSON.stringify({rounds: ROUNDS, leagues: ROUNDS * LEAGUES, join_requests: ROUNDS * LEAGUES * RACERS, answers: seen, rounds_with_busy: busyRounds, seconds: Math.round((Date.now() - started) / 1000)}, null, 1) + "\n")
