// Fantasy Weather scoring. Works in the browser and in Node; no dependencies.
//
//   import {createScorer, loadHistory} from './scoring/index.js'
//   const scorer = createScorer(await loadHistory(), {methods: {snow: 'percentile'}})
//   scorer.score('San Antonio', 'snow', '2021-02-15')
//
// History is public/data/weather-weekly.json (built by scripts/export_app_data.py).
// Change rules in config.js, positions in positions.js, formulas in methods.js.

import {DEFAULT_CONFIG, mergeConfig} from './config.js'
import {METHODS, dryWeekPoints, oneIn} from './methods.js'
import {POSITIONS, activePositions} from './positions.js'

export {DEFAULT_CONFIG, METHODS, POSITIONS, activePositions, mergeConfig}

const DAY = 86400000
const SNOWY_WEEK_IN = 0.1

// ISO week number and winter season (July-June, labeled by the ending year) for a Monday.
export function weekInfo(weekStart) {
  const thu = new Date(Date.parse(weekStart + 'T00:00:00Z') + 3 * DAY)
  const year = thu.getUTCFullYear()
  const jan4 = Date.UTC(year, 0, 4)
  const week1Mon = jan4 - ((new Date(jan4).getUTCDay() + 6) % 7) * DAY
  const isoWeek = 1 + Math.floor((thu - 3 * DAY - week1Mon) / (7 * DAY))
  const month = thu.getUTCMonth() + 1
  return {isoWeek, month, year, season: month >= 7 ? year + 1 : year}
}

// Snap any date (YYYY-MM-DD) to the Monday that starts its scoring week.
export function mondayOf(date) {
  const t = Date.parse(date + 'T00:00:00Z')
  const back = (new Date(t).getUTCDay() + 6) % 7
  return new Date(t - back * DAY).toISOString().slice(0, 10)
}

export async function loadHistory(source) {
  if (typeof window === 'undefined' && !String(source ?? '').startsWith('http')) {
    const {readFile} = await import('node:fs/promises')
    const path = source ?? new URL('../data/weather-weekly.json', import.meta.url)
    return JSON.parse(await readFile(path, 'utf8'))
  }
  const res = await fetch(source ?? new URL('../data/weather-weekly.json', import.meta.url))
  if (!res.ok) throw Error(`Weather history failed to load (${res.status})`)
  return res.json()
}

const mean = a => a.reduce((s, v) => s + v, 0) / a.length
const sd = (a, m = mean(a)) => a.length > 1 ? Math.sqrt(a.reduce((s, v) => s + (v - m) ** 2, 0) / (a.length - 1)) : 0

export function createScorer(history, overrides = {}) {
  const config = mergeConfig(DEFAULT_CONFIG, overrides)
  const weeks = history.weekStarts
  const weekIndex = new Map(weeks.map((w, i) => [w, i]))
  const info = weeks.map(weekInfo)
  const stations = history.stations
  const byId = new Map(stations.map(s => [s.id, s]))
  const byCity = new Map(stations.map(s => [s.city.toLowerCase(), s]))
  const {fromSeason, toSeason, windowWeeks, minWeeks} = config.baseline
  const inBaseline = info.map(i => i.season >= fromSeason && i.season <= toSeason)
  const cache = new Map()

  for (const [key, m] of Object.entries(config.methods)) {
    if (POSITIONS[key] && !POSITIONS[key].methods.includes(m))
      throw Error(`Method "${m}" isn't available for ${POSITIONS[key].label}. Choose: ${POSITIONS[key].methods.join(', ')}`)
    if (!METHODS[m]) throw Error(`Unknown scoring method "${m}"`)
  }

  function station(idOrCity) {
    const s = byId.get(idOrCity) ?? byCity.get(String(idOrCity).toLowerCase())
    if (!s) throw Error(`No weather station for "${idOrCity}"`)
    return s
  }
  function position(key) {
    const p = POSITIONS[key]
    if (!p) throw Error(`Unknown position "${key}"`)
    return p
  }
  const near = (a, b) => { const d = Math.abs(a - b); return Math.min(d, 52 - d) <= windowWeeks }
  const transform = (p, v) => v == null ? null : p.value ? p.value(v) : v

  // Per-station, per-position season summary used by rate methods, tiers and eligibility.
  function seasonStats(sid, key) {
    const ck = `season|${sid}|${key}`
    if (cache.has(ck)) return cache.get(ck)
    const p = position(key)
    const raw = history.series[sid][p.field]
    const vals = []
    raw.forEach((v, i) => {
      if (v != null && inBaseline[i] && p.months.includes(info[i].month)) vals.push(transform(p, v))
    })
    const out = {
      weeks: vals.length,
      seasonMean: vals.length ? mean(vals) : 0,
      seasonTotal: vals.length ? mean(vals) * p.months.length * 4.345 : 0,
      activeWeeks: vals.filter(v => v >= SNOWY_WEEK_IN).length,
    }
    cache.set(ck, out)
    return out
  }

  function tierOf(sid, key) {
    const p = position(key)
    if (!p.tiers) return null
    const total = seasonStats(sid, key).seasonTotal
    return p.tiers.filter(t => total >= t).length
  }

  function tierRate(sid, key) {
    const ck = `tierRate|${key}|${tierOf(sid, key)}`
    if (cache.has(ck)) return cache.get(ck)
    const t = tierOf(sid, key)
    const peers = stations.map(s => s.id).filter(id => tierOf(id, key) === t && seasonStats(id, key).weeks >= minWeeks)
    const m = peers.length ? mean(peers.map(id => seasonStats(id, key).seasonMean)) : 0
    const rate = m > 0 ? Math.min(config.target / m, config.caps.pointsPerUnit) : config.caps.pointsPerUnit
    cache.set(ck, rate)
    return rate
  }

  function baseline(sid, key, isoWeek) {
    const ck = `${sid}|${key}|${isoWeek}`
    if (cache.has(ck)) return cache.get(ck)
    const p = position(key)
    const raw = history.series[sid][p.field]
    let vals = []
    raw.forEach((v, i) => { if (v != null && inBaseline[i] && near(info[i].isoWeek, isoWeek)) vals.push(v) })
    let clim = null, signedSd = 0
    if (p.anomaly && vals.length) {
      clim = mean(vals)
      signedSd = sd(vals, clim)
      vals = vals.map(v => Math.abs(v - clim))
    } else {
      vals = vals.map(v => transform(p, v))
    }
    vals.sort((a, b) => a - b)
    const logs = vals.map(Math.log1p)
    const s = seasonStats(sid, key)
    const b = vals.length < minWeeks ? null : {
      pool: vals, n: vals.length, mean: mean(vals), sd: sd(vals), logMean: mean(logs), logSd: sd(logs),
      pZero: vals.filter(v => v === 0).length / vals.length, clim, signedSd,
      seasonMean: s.seasonMean, tierRate: p.tiers ? tierRate(sid, key) : null,
    }
    cache.set(ck, b)
    return b
  }

  function flexKeys(){
    return ['rain',...(config.snowSlots==='split'?['snowBelt','sunBelt']:['snow']),'temperature']
  }

  function eligible(idOrCity, key) {
    if(key==='flex') return flexKeys().some(k=>eligible(idOrCity,k).ok)
      ? {ok:true} : {ok:false,reason:'No eligible flex category'}
    const s = station(idOrCity), p = position(key)
    const stats = seasonStats(s.id, key)
    if (stats.weeks < minWeeks) return {ok: false, reason: `${s.city} has too little ${p.label.toLowerCase()} history to set a normal`}
    if (p.field === 'snow') {
      if (key === 'snow' && config.snowSlots === 'split') return {ok: false, reason: 'Snowfall is split into Snow-belt and Sun-belt slots'}
      if (key !== 'snow' && config.snowSlots !== 'split') return {ok: false, reason: 'Snowfall uses a single slot in this league'}
      if (config.snowEligibility === 'calibrated' && stats.activeWeeks < config.minSnowyWeeks)
        return {ok: false, reason: `${s.city} had fewer than ${config.minSnowyWeeks} snowy weeks in the baseline seasons`}
      const belt = stats.seasonTotal >= config.snowBeltInches
      if (key === 'snowBelt' && !belt) return {ok: false, reason: `${s.city} averages under ${config.snowBeltInches} in of snow`}
      if (key === 'sunBelt' && belt) return {ok: false, reason: `${s.city} averages ${config.snowBeltInches} in of snow or more`}
    }
    return {ok: true}
  }

  function score(idOrCity, key, date, {method} = {}) {
    if(key==='flex'){
      // A tie counts once. Keep the first category in rain, snow, temperature order.
      const results=flexKeys().map(k=>score(idOrCity,k,date))
      const best=results.filter(r=>Number.isFinite(r.points)).sort((a,b)=>b.points-a.points)[0]
      if(best) return {...best,position:'flex',winner:best.position}
      const {city,stationId,weekStart}=results[0]
      return {city,stationId,weekStart,position:'flex',points:null,reason:'No eligible category with a complete report'}
    }
    const s = station(idOrCity), p = position(key)
    const weekStart = mondayOf(date)
    const m = method ?? config.methods[key]
    const base = {city: s.city, stationId: s.id, position: key, weekStart, method: m, unit: p.unit}
    const el = eligible(s.id, key)
    if (!el.ok) return {...base, points: null, reason: el.reason}
    const i = weekIndex.get(weekStart)
    const raw = i == null ? null : history.series[s.id][p.field][i]
    if (raw == null) return {...base, points: null, reason: 'No complete report this week'}
    const b = baseline(s.id, key, weekInfo(weekStart).isoWeek)
    if (!b) return {...base, points: null, reason: 'Not enough history for this time of year'}
    const value = p.anomaly ? Math.abs(raw - b.clim) : transform(p, raw)
    const ctx = {config, position: p}
    const points = p.zeroInflated && METHODS[m].hurdle && value === 0 ? dryWeekPoints(b, config) : METHODS[m].score(value, b, ctx)
    const normal = p.anomaly ? b.clim : b.pool[Math.floor(b.n / 2)]
    return {
      ...base, observed: raw, value, points: Math.round(points * 100) / 100,
      oneIn: value > 0 ? Math.round(oneIn(b, value) * 10) / 10 : null,
      normal: Math.round(normal * 100) / 100, signed: p.anomaly ? Math.round((raw - b.clim) * 10) / 10 : undefined,
      baselineWeeks: b.n,
    }
  }

  // lineup: [{city|stationId, position}] -> total and per-slot results
  function scoreLineup(lineup, date) {
    const items = lineup.map(({city, stationId, position: key}) => score(stationId ?? city, key, date))
    return {weekStart: mondayOf(date), total: Math.round(items.reduce((t, r) => t + (r.points ?? 0), 0) * 100) / 100, items}
  }

  return {
    config, weeks, stations,
    positions: activePositions(config).map(key => ({key, ...POSITIONS[key], method: config.methods[key]})),
    station, eligible, score, scoreLineup,
    tier: (idOrCity, key) => {
      const p = position(key), t = tierOf(station(idOrCity).id, key)
      return t == null ? null : p.tierNames[t]
    },
    observed: (idOrCity, key, date) => {
      const i = weekIndex.get(mondayOf(date))
      return i == null ? null : history.series[station(idOrCity).id][position(key).field][i]
    },
  }
}
