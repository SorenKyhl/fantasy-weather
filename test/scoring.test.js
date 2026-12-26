import test from 'node:test'
import assert from 'node:assert/strict'
import {createScorer, loadHistory, mondayOf, priorWeeks, weekInfo, METHODS, POSITIONS} from '../public/scoring/index.js'

const history = await loadHistory()

test('weeks snap to Monday and carry ISO week and winter season', () => {
  assert.equal(mondayOf('2021-02-18'), '2021-02-15')
  assert.deepEqual(weekInfo('2021-01-04'), {isoWeek: 1, month: 1, year: 2021, season: 2021})
  assert.equal(weekInfo('2020-12-28').isoWeek, 53)
  assert.equal(weekInfo('2020-11-02').season, 2021)
})

test('prior weeks are the Monday nearest the same date, one per year, newest first', () => {
  const since = '2006-07-03'
  assert.deepEqual(priorWeeks('2026-12-28', since).slice(0, 3), ['2025-12-29', '2024-12-30', '2023-12-25'])
  // Around New Year and Feb 29, and twenty years back without drifting.
  assert.deepEqual(priorWeeks('2027-01-04', since).slice(0, 3), ['2026-01-05', '2025-01-06', '2024-01-01'])
  assert.equal(priorWeeks('2029-01-01', since)[0], '2028-01-03')
  assert.equal(priorWeeks('2016-02-29', since)[0], '2015-03-02')
  assert.ok(priorWeeks('2027-03-01', since).includes('2016-02-29'))
  for (let date = '2026-06-29'; date <= '2028-07-03'; date = new Date(Date.parse(date) + 7 * 86400000).toISOString().slice(0, 10)) {
    const weeks = priorWeeks(date, since)
    assert.ok(weeks.length >= 19 && new Set(weeks).size === weeks.length)
    weeks.forEach((w, i) => {
      const year = Number(date.slice(0, 4)) - 1 - i
      const same = Date.UTC(year, Number(date.slice(5, 7)) - 1, Number(date.slice(8)))
      assert.equal(mondayOf(w), w)
      assert.ok(Math.abs(Date.parse(w) - same) <= 3 * 86400000, `${date} -> ${w}`)
      assert.ok(w >= since && w < date)
    })
  }
})

test('default scoring is a fixed rate per tenth for snow, rain and temperature', () => {
  const s = createScorer(history)
  assert.equal(s.score('Buffalo', 'snow', '2024-01-01').points, 23) // 4.6 in -> 46 tenths x 0.5
  const rain = s.score('Buffalo', 'rain', '2026-12-07')
  assert.equal(rain.points, Math.round(rain.observed * 10)) // 1 pt per 0.1 in
  const t = s.score('Chicago', 'temperature', '2019-01-28')
  assert.equal(t.points, Math.round(Math.round(t.value * 10) * 0.2 * 100) / 100) // 0.2 pts per 0.1 F from normal
  assert.throws(() => createScorer(history, {methods: {snow: 'fixed'}, fixed: {snow: null}}), /config.fixed.snow/)
})

test('rare snow outscores routine snow, and records hit the cap under the fitted tail', () => {
  const s = createScorer(history, {methods: {snow: 'rarity'}})
  const sa = s.score('San Antonio', 'snow', '2021-02-15')
  const buf = s.score('Buffalo', 'snow', '2024-01-01')
  assert.equal(sa.observed, 5)
  assert.ok(sa.points > 5 && buf.points < 2)
  const fit = createScorer(history, {methods: {snow: 'rarityFit'}})
  assert.equal(fit.score('Buffalo', 'snow', '2022-11-14').points, 8)
})

test('dry weeks score zero by default and a scaled penalty when toggled', () => {
  const week = '2023-02-06'
  const dry = createScorer(history).score('Denver', 'snow', week)
  assert.equal(dry.observed, 0)
  assert.equal(dry.points, 0)
  const pen = createScorer(history, {dryWeeks: 'penalty', dryPenalty: 2}).score('Denver', 'snow', week)
  assert.ok(pen.points < 0 && pen.points >= -2)
})

test('missing reports are never scored as zero', () => {
  const s = createScorer(history)
  const r = s.score('Miami', 'snow', '2021-01-04')
  assert.equal(r.points, null)
  assert.match(r.reason, /history/)
  assert.equal(s.score('Jackson', 'wind', '2021-01-04').points, null)
})

test('snow slots: single by default, split by belt when toggled', () => {
  const single = createScorer(history)
  assert.ok(single.positions.some(p => p.key === 'snow'))
  assert.ok(!single.eligible('Buffalo', 'snowBelt').ok)
  const split = createScorer(history, {snowSlots: 'split'})
  assert.ok(split.eligible('Buffalo', 'snowBelt').ok)
  assert.ok(!split.eligible('Buffalo', 'sunBelt').ok)
  assert.ok(split.eligible('Atlanta', 'sunBelt').ok)
  assert.ok(!split.eligible('Atlanta', 'snow').ok)
})

test('snow eligibility toggle', () => {
  assert.ok(!createScorer(history).eligible('Charleston', 'snow').ok)
  assert.ok(createScorer(history, {snowEligibility: 'all'}).eligible('Charleston', 'snow').ok)
})

test('every method listed on every position produces a finite score', () => {
  for (const [key, p] of Object.entries(POSITIONS)) {
    for (const m of p.methods) {
      assert.ok(METHODS[m], `${m} exists`)
      const s = createScorer(history, {snowSlots: key === 'snow' ? 'single' : 'split', methods: {[key]: m}})
      const city = key === 'sunBelt' ? 'Atlanta' : 'Chicago'
      const r = s.score(city, key, '2019-01-28')
      assert.ok(r.points === null || Number.isFinite(r.points), `${key}/${m}: ${JSON.stringify(r)}`)
    }
  }
})

test('unknown or mismatched methods are rejected', () => {
  assert.throws(() => createScorer(history, {methods: {heat: 'tierRate'}}), /isn't available/)
  assert.throws(() => createScorer(history, {methods: {snow: 'nope'}}))
})

test('temperature scores distance from normal in either direction', () => {
  const s = createScorer(history)
  const cold = s.score('Chicago', 'temperature', '2019-01-28')
  assert.ok(cold.signed < -10 && cold.points > 1)
})

test('lineup totals ignore unscored slots', () => {
  const s = createScorer(history)
  const r = s.scoreLineup([{city: 'Buffalo', position: 'snow'}, {city: 'Miami', position: 'snow'}, {city: 'Seattle', position: 'rain'}], '2024-01-01')
  assert.equal(r.total, Math.round((r.items[0].points + r.items[2].points) * 100) / 100)
})

test('live reports fill recent weeks: week to date now, complete weeks only before', async () => {
  const {mergeLive} = await import('../public/scoring/live.js')
  const last = history.weekStarts.at(-1)
  const day = n => new Date(Date.parse(last + 'T00:00:00Z') + n * 86400000).toISOString().slice(0, 10)
  const obs = {high: 40, low: 30, precip: 0.2, snow: 1, snowDepth: 2, gust: 30}
  const days = {}
  for (let d = 7; d < 14; d++) days[day(d)] = obs // full week after the archive
  days[day(14)] = obs; days[day(15)] = {...obs, precip: null} // current week, 2 days in
  const sid = history.stations.find(s => s.city === 'Buffalo').id
  const merged = mergeLive(history, {dates: Object.keys(days), stations: {[sid]: days}})
  const s = createScorer(merged)
  assert.equal(s.currentWeek, day(14))
  const full = s.score('Buffalo', 'snow', day(7))
  assert.equal(full.status, 'preliminary')
  assert.equal(full.observed, 7)
  const now = s.score('Buffalo', 'snow', day(14))
  assert.equal(now.status, 'live')
  assert.equal(now.observed, 2)
  assert.equal(now.daysReported, 2)
  assert.equal(now.through, day(15))
  const rain = s.score('Buffalo', 'rain', day(14))
  assert.equal(rain.observed, 0.2)
  assert.equal(rain.daysReported, 1)
  assert.equal(rain.through, day(14))
  assert.equal(s.score('Buffalo', 'snow', day(21)).status, 'upcoming')
  assert.equal(s.score('Denver', 'snow', day(14)).points, null) // no reports yet
  assert.equal(s.score('Buffalo', 'snow', last).status, 'final')
})
