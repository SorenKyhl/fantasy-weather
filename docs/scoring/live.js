// Merge same-day NWS climate reports (public/data/weather-live.json, built by
// scripts/update-live.mjs) into the weekly archive so recent weeks can be scored.
//
// - A week the archive already has stays final; live data only fills gaps.
// - The current week is scored week-to-date ("live"), from whatever days are in.
// - A past week needs a complete set of days ("preliminary") or it stays unscored:
//   a missing report is never treated as a dry day.
// Aggregation matches scripts/build_dataset.py so weeks compare with the baselines.

const DAY = 86400000
const iso = t => new Date(t).toISOString().slice(0, 10)
const monday = d => { const t = Date.parse(d + 'T00:00:00Z'); return iso(t - ((new Date(t).getUTCDay() + 6) % 7) * DAY) }

// field -> [daily inputs, combine, days needed for a completed week]
const FIELDS = {
  snow: [d => d.snow, 'sum', 7],
  snowDepth: [d => d.snowDepth, 'max', 6],
  precip: [d => d.precip, 'sum', 7],
  wetDays: [d => d.precip == null ? null : d.precip >= 0.01 ? 1 : 0, 'sum', 7],
  precipMaxDay: [d => d.precip, 'max', 7],
  tavg: [d => d.high == null || d.low == null ? null : (d.high + d.low) / 2, 'mean', 6],
  tmaxMax: [d => d.high, 'max', 6],
  tminMin: [d => d.low, 'min', 6],
  tempRange: [d => d.high == null || d.low == null ? null : d.high - d.low, 'mean', 6],
  gust: [d => d.gust, 'max', 6],
  // thunderDays: not in the CLI report; settles from the archive
}
const COMBINE = {
  sum: a => a.reduce((s, v) => s + v, 0),
  max: a => Math.max(...a),
  min: a => Math.min(...a),
  mean: a => a.reduce((s, v) => s + v, 0) / a.length,
}
const round = (v, k) => v == null ? null : Math.round(v * 10 ** k) / 10 ** k
const DECIMALS = {snow: 1, precip: 2, precipMaxDay: 2, tavg: 1, tempRange: 1}

// Use identical rounding and completeness rules for feed snapshots and weekly scores.
export function aggregateReports(field, reports, current) {
  const [pick, how, need] = FIELDS[field]
  const vals = reports.map(pick).filter(v => v != null)
  if (!vals.length || (!current && vals.length < need)) return null
  return round(COMBINE[how](vals), DECIMALS[field] ?? 0)
}

export function mergeLive(history, live) {
  if (!live?.dates?.length) return history
  // Newest date any station has reported (UTC 'today' can run ahead of US evenings).
  const reported = Object.values(live.stations ?? {}).flatMap(d => Object.keys(d))
  if (!reported.length) return history
  const today = reported.sort().at(-1)
  const thisWeek = monday(today)
  const weekStarts = [...history.weekStarts]
  const known = new Set(weekStarts)
  for (const d of live.dates.filter(d => d <= today)) {
    const w = monday(d)
    if (!known.has(w) && w > weekStarts.at(-1)) { weekStarts.push(w); known.add(w) }
  }
  const index = new Map(weekStarts.map((w, i) => [w, i]))
  const pad = weekStarts.length - history.weekStarts.length
  const series = {}
  const status = {}
  for (const s of history.stations) {
    const src = history.series[s.id]
    series[s.id] = Object.fromEntries(Object.entries(src).map(([k, v]) => [k, pad ? [...v, ...Array(pad).fill(null)] : [...v]]))
    status[s.id] = {}
    const days = live.stations?.[s.id]
    if (!days) continue
    const byWeek = new Map()
    for (const [d, obs] of Object.entries(days)) {
      if (d > today) continue
      const w = monday(d)
      if (!byWeek.has(w)) byWeek.set(w, [])
      byWeek.get(w).push([d, obs])
    }
    for (const [w, list] of byWeek) {
      const i = index.get(w)
      if (i == null) continue
      const current = w === thisWeek
      const fields = {}
      const reports = list.map(([, obs]) => obs)
      for (const [field, [pick]] of Object.entries(FIELDS)) {
        if (series[s.id][field]?.[i] != null) continue // archive is final
        const value = aggregateReports(field, reports, current)
        if (value == null) continue
        series[s.id][field][i] = value
        const days = list.filter(([, obs]) => pick(obs) != null).map(([date]) => date)
        fields[field] = {daysReported: days.length, through: days.sort().at(-1)}
      }
      if (Object.keys(fields).length) {
        status[s.id][i] = {status: current ? 'live' : 'preliminary', fields}
      }
    }
  }
  return {...history, archiveWeeks: history.weekStarts.length, weekStarts, series, status, today, daily: live.stations, issued: live.issued, liveUpdatedAt: live.updatedAt, liveSource: live.source}
}
