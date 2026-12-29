import test from 'node:test'
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {catalog} from '../../public/cities.js'
import {createScorer} from '../../public/scoring/index.js'
import {dates, history} from '../../public/scoring/replay.js'
import {compare, metrics, rosters, sample} from './build-city-bars.mjs'

const bundled = JSON.parse(await readFile(new URL('../assets/draft/city-bars.json', import.meta.url)))
const source = await readFile(new URL('../lib/globe/city.dart', import.meta.url), 'utf8')
const draft = [...source.matchAll(/City(?:\.opponent)?\('([^']+)', '([A-Z]+)', ([\d.-]+), ([\d.-]+)\)/g)]
const scorer = createScorer(history)

test('bundled observations match the draft, stations, week and scoring normals', () => {
  assert.deepEqual(bundled, sample())
  assert.equal(draft.length, 16)
  assert.deepEqual(draft.slice(0,8).map(row => row[1]), rosters.mine)
  assert.deepEqual(draft.slice(8).map(row => row[1]), rosters.opponent)
  assert.ok(draft.slice(8).every(row => row[0].startsWith('City.opponent(')))
  assert.equal(new Set(draft.map(row => row[1])).size,16)
  assert.deepEqual(rosters.opponent, ['Portland','Orlando','Cleveland','Reno',
    'Kansas City','Sioux Falls','Bangor','Los Angeles'])
  assert.deepEqual(Object.keys(bundled.cities), draft.map(row => row[1]))
  assert.equal(bundled.weekStart, dates.filter(d => d <= scorer.currentWeek).at(-1))
  for (const [, name, state, lat, lon] of draft) {
    const station = scorer.station(name)
    assert.deepEqual([station.state, station.lat, station.lon], [state, +lat, +lon])
    for (const metric of metrics) {
      const {week, season} = bundled.cities[name][metric]
      const r = scorer.score(name, metric, bundled.weekStart)
      if (r.points == null) {
        assert.equal(week, null)
        assert.equal(season, null)
      } else {
        assert.deepEqual(week, {actual: r.observed, normal: r.normal, days: r.daysReported ?? 7})
      }
    }
  }
})


test('city ids and map coordinates cover the complete scoring pool', async () => {
  const extra = [...source.matchAll(/City\.neutral\('([^']+)', '([A-Z]+)', ([\d.-]+), ([\d.-]+)\)/g)]
  const all = [...draft, ...extra]
  const names = all.map(row => row[1])
  assert.equal(all.length, 72)
  assert.deepEqual(new Set(names), new Set(catalog.map(c => c.name)))
  const cities = JSON.parse(await readFile(new URL('../../backend/data/cities.json', import.meta.url)))
  for (const [, name, state, lat, lon] of all) {
    const station = scorer.station(name)
    assert.deepEqual([state,+lat,+lon], [station.state,station.lat,station.lon])
    const id = name.toLowerCase().replace(/[^a-z0-9]+/g, '-')
    const reference = cities.find(c => c.city_id === id)
    assert.deepEqual([reference.name,reference.latitude_deg,reference.longitude_deg], [name,+lat,+lon])
  }
})

test('only real reports count, preserving zero precipitation and excluding incomplete seasons', () => {
  const dry = scorer.score('Denver', 'rain', '2026-12-07')
  assert.equal(dry.observed, 0)
  assert.equal(compare([dry], 'rain').actual, 0)
  assert.equal(compare([dry, {observed: null, normal: dry.normal}], 'rain'), null)
  assert.equal(compare([{...dry, normal: null}], 'rain'), null)
  assert.equal(compare([], 'snow'), null)
  assert.equal(compare([scorer.score('Phoenix', 'snow', '2026-12-07')], 'snow'), null)
})

test('precipitation adds and temperature averages over reported days', () => {
  const weeks = ['2026-11-30', '2026-12-07', '2026-12-14', '2026-12-21']
  for (const metric of metrics) {
    const rows = weeks.map(d => scorer.score('Buffalo', metric, d))
    const result = compare(rows, metric)
    const days = rows.flatMap(r => Array(r.daysReported ?? 7).fill(r))
    assert.equal(result.days, days.length)
    for (const [source, target] of [['observed','actual'], ['normal','normal']]) {
      const expected = metric === 'temperature'
        ? days.reduce((n, r) => n + r[source], 0) / days.length
        : rows.reduce((n, r) => n + r[source], 0)
      assert.ok(Math.abs(result[target] - expected) < .000051)
    }
  }
})
