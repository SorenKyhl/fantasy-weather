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
import {mergeLive} from './live.js'

export {DEFAULT_CONFIG, METHODS, POSITIONS, activePositions, mergeConfig, mergeLive}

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

// Loads the weekly archive and, unless {live: false}, merges the same-day NWS
// reports from weather-live.json (see live.js) so the current week scores too.
export async function loadHistory(source, {live = true, liveSource} = {}) {
  const read = async (src, fallback, optional) => {
    if (typeof window === 'undefined' && !String(src ?? '').startsWith('http')) {
      const {readFile} = await import('node:fs/promises')
      try { return JSON.parse(await readFile(src ?? new URL(fallback, import.meta.url), 'utf8')) }
      catch (e) { if (optional && e.code === 'ENOENT') return null; throw e }
    }
    const res = await fetch(src ?? new URL(fallback, import.meta.url), {cache: 'no-cache'})
    if (res.ok) return res.json()
    if (optional) return null
    throw Error(`Weather history failed to load (${res.status})`)
  }
  const history = await read(source, '../data/weather-weekly.json', false)
  if (!live) return history
  const recent = await read(liveSource, '../data/weather-live.json', true).catch(() => null)
  return mergeLive(history, recent)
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
    if (m === 'fixed' && POSITIONS[key] && !config.fixed?.[key])
      throw Error(`Set config.fixed.${key} = {points, per} to use fixed scoring for ${POSITIONS[key].label}`)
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

  // Pass `observed` to score a hypothetical week with that value.
  function score(idOrCity, key, date, {method, observed} = {}) {
    if(key==='flex'){
      // A tie counts once. Keep the first category in rain, snow, temperature order.
      const results=flexKeys().map(k=>score(idOrCity,k,date))
      const best=results.filter(r=>Number.isFinite(r.points)).sort((a,b)=>b.points-a.points)[0]
      if(best) return {...best,position:'flex',winner:best.position}
      const {city,stationId,weekStart,status}=results[0]
      return {city,stationId,weekStart,status,position:'flex',points:null,
        reason:status==='upcoming'?'Not played yet':'No eligible category with a complete report'}
    }
    const s = station(idOrCity), p = position(key)
    const weekStart = mondayOf(date)
    const m = method ?? config.methods[key]
    const i = weekIndex.get(weekStart)
    const reports = i == null ? null : history.status?.[s.id]?.[i]
    // A station may report snow on a day when precipitation is unavailable.
    const coverage = reports?.fields?.[p.field]
    const raw = observed ?? (i == null ? null : history.series[s.id][p.field][i])
    const latest = history.today ?? weeks.at(-1)
    // final: NOAA archive. preliminary: a complete week of NWS daily reports.
    // live: this week so far. pending: waiting on reports. upcoming: not played yet.
    const status = weekStart > latest ? 'upcoming' : raw == null ? 'pending' : coverage ? reports.status : 'final'
    const base = {city: s.city, stationId: s.id, position: key, weekStart, method: m, unit: p.unit, status,
      ...coverage}
    const el = eligible(s.id, key)
    if (!el.ok) return {...base, points: null, reason: el.reason}
    if (raw == null) {
      const recent = i == null || i >= (history.archiveWeeks ?? weeks.length)
      const reason = status === 'upcoming' ? 'Not played yet'
        : p.field === 'thunderDays' && reports ? 'Thunder settles when NOAA publishes the week (about 8 days later)'
        : reports || recent ? 'Waiting for reports' : 'No complete report this week'
      return {...base, points: null, reason}
    }
    const b = baseline(s.id, key, weekInfo(weekStart).isoWeek)
    if (!b) return {...base, points: null, reason: 'Not enough history for this time of year'}
    const value = p.anomaly ? Math.abs(raw - b.clim) : transform(p, raw)
    const ctx = {config, position: p, key}
    const points = p.zeroInflated && METHODS[m].hurdle && value === 0 ? dryWeekPoints(b, config) : METHODS[m].score(value, b, ctx)
    const normal = p.anomaly ? b.clim : b.pool[Math.floor(b.n / 2)]
    return {
      ...base, observed: raw, value, points: Math.round(points * 100) / 100,
      oneIn: value > 0 ? Math.round(oneIn(b, value) * 10) / 10 : null,
      normal: Math.round(normal * 100) / 100, signed: p.anomaly ? Math.round((raw - b.clim) * 10) / 10 : undefined,
      baselineWeeks: b.n, atLeast: b.pool.filter(v => v >= value).length,
    }
  }

  // One line of plain-text math behind score(), without the resulting points.
  function explain(idOrCity, key, date) {
    const r = score(idOrCity, key, date)
    if (r.points == null) return r.reason
    const s = station(idOrCity), p = position(key)
    const b = baseline(s.id, key, weekInfo(r.weekStart).isoWeek)
    if (p.zeroInflated && METHODS[r.method].hurdle && r.value === 0)
      return config.dryWeeks === 'penalty' ? `Dry week: −${config.dryPenalty} × ${(1 - b.pZero).toFixed(2)} share of active weeks` : 'Dry week scores zero'
    const math = METHODS[r.method].math(r.value, b, {config, position: p, key})
    if (p.anomaly) return `${r.observed.toFixed(1)}° vs ${b.clim.toFixed(1)}° normal → ${math}`
    return p.value ? `Coldest low ${r.observed}°F → ${math}` : math
  }

  // lineup: [{city|stationId, position}] -> total and per-slot results
  function scoreLineup(lineup, date) {
    const items = lineup.map(({city, stationId, position: key}) => score(stationId ?? city, key, date))
    return {weekStart: mondayOf(date), total: Math.round(items.reduce((t, r) => t + (r.points ?? 0), 0) * 100) / 100, items}
  }

  return {
    config, weeks, stations, flexKeys,
    // Date of the newest report (or archive week) and the Monday of the week it falls in
    today: history.today ?? weeks.at(-1),
    currentWeek: mondayOf(history.today ?? weeks.at(-1)),
    liveUpdatedAt: history.liveUpdatedAt ?? null,
    positions: activePositions(config).map(key => ({key, ...POSITIONS[key], method: config.methods[key]})),
    station, eligible, flexKeys, score, explain, scoreLineup,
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

// ---- Display helpers: amounts with real units, and the rate behind the points ----

const NOUN = {snow: 'snow', snowBelt: 'snow', sunBelt: 'snow', rain: 'rain', snowpack: 'on ground', downpour: 'in a day'}
const DECIMALS = {in: 1, '°F': 1, mph: 0, days: 0, '°F below 32': 0}

// e.g. 5.7 -> "5.7 in snow", 0.41 -> "0.41 in rain", temperature -> "+16.1°F vs normal"
// temperature with the week's mean -> "45.6°F avg · +16.1° vs normal"
export function formatAmount(key, value, {signed, observed} = {}) {
  if (value == null || !Number.isFinite(value)) return '—'
  const p = POSITIONS[key]
  if (!p) return String(value)
  if (p.anomaly) {
    if (signed == null) return `${value.toFixed(1)}°F from normal`
    const dev = `${signed > 0 ? '+' : signed < 0 ? '−' : '±'}${Math.abs(signed).toFixed(1)}°F vs normal`
    return observed == null ? dev : `${observed.toFixed(1)}°F avg · ${dev}`
  }
  const digits = p.field === 'precip' || p.field === 'precipMaxDay' ? 2 : DECIMALS[p.unit] ?? 1
  return `${value.toFixed(digits)} ${p.unit}${NOUN[key] ? ' ' + NOUN[key] : ''}`
}

// Short form for narrow columns and bar labels: "0.41 in", "5.7 in", "+16.1°".
export function formatShort(key, value, {signed} = {}) {
  const p = POSITIONS[key]
  if (!p || value == null || !Number.isFinite(value)) return '—'
  if (signed != null) return `${signed > 0 ? '+' : signed < 0 ? '−' : '±'}${Math.abs(signed).toFixed(1)}°`
  if (p.unit.startsWith('°F')) return `${value.toFixed(1)}°`
  const digits = p.field === 'precip' || p.field === 'precipMaxDay' ? 2 : DECIMALS[p.unit] ?? 1
  return `${value.toFixed(digits)} ${p.unit}`
}

// Which category has most often been a city's best flex score, from past flex results.
// Flex has no single weather amount to project, so upcoming weeks say this instead.
export function usualFlex(results) {
  const counts = {rain: 0, snow: 0, temp: 0}
  for (const {winner} of results) {
    if (winner) counts[winner === 'temperature' ? 'temp' : winner === 'rain' ? 'rain' : 'snow']++
  }
  const total = counts.rain + counts.snow + counts.temp, most = Math.max(...Object.values(counts))
  if (!total) return null
  const top = Object.keys(counts).filter(k => counts[k] === most)
  if (top.length === 3) return 'Mixed history'
  // Two tied leaders always cover most years, so "usually" holds for the pair.
  if (top.length === 2) return 'Usually ' + top.join(' or ')
  return (most * 2 > total ? 'Usually ' : 'Most often ') + top[0]
}

// A score result's observation in units (uses the flex winner's position when present).
export function formatObservation(r) {
  const key = r.winner ?? r.position
  if (r.points == null && r.value == null) return r.reason ?? '—'
  return formatAmount(key, r.value, {signed: r.signed, observed: r.observed})
}

// e.g. "1 pt per 0.1 in" for fixed rates, otherwise the method's label.
export function rateLabel(config, key) {
  const m = config.methods[key], p = POSITIONS[key]
  if (m === 'fixed' && config.fixed?.[key]) {
    const {points, per} = config.fixed[key]
    const unit = p.anomaly ? '°F from normal' : p.unit
    return `${points} pt${points === 1 ? '' : 's'} per ${per} ${unit}`
  }
  return METHODS[m]?.label ?? m
}
