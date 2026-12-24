#!/usr/bin/env node
// Compare scoring methods on held-out seasons. Run from the repo root:
//
//   node public/scoring/backtest.js                       # default config, every position
//   node public/scoring/backtest.js snow rain             # some positions
//   node public/scoring/backtest.js snow --all-methods    # every method for a position
//   node public/scoring/backtest.js snow --set dryWeeks=penalty --set snowSlots=split
//
// "Win rate" is the share of other eligible cities a city outscores in the same
// week (ties count half). 50% for every city would be perfectly balanced.

import {createScorer, loadHistory, POSITIONS, weekInfo} from './index.js'

const args = process.argv.slice(2)
const sets = {}
const keys = []
let allMethods = false, from = 2019, to = 2026
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--set') {
    const [k, v] = args[++i].split('=')
    const path = k.split('.')
    let o = sets
    path.slice(0, -1).forEach(p => (o = o[p] ??= {}))
    o[path.at(-1)] = isNaN(Number(v)) ? v : Number(v)
  } else if (args[i] === '--all-methods') allMethods = true
  else if (args[i] === '--seasons') [from, to] = args[++i].split('-').map(Number)
  else keys.push(args[i])
}

const history = await loadHistory()
const base = createScorer(history, sets)
const positions = keys.length ? keys : base.positions.map(p => p.key)
const pct = x => `${Math.round(x * 100)}%`

for (const key of positions) {
  const p = POSITIONS[key]
  const methods = allMethods ? p.methods : [base.config.methods[key]]
  console.log(`\n${p.label} (${key}), seasons ${from}-${to}`)
  console.log('method'.padEnd(12), 'cities', 'avg pts/wk min-med-max'.padEnd(24), 'win rate range', 'best / worst')
  for (const m of methods) {
    const scorer = createScorer(history, {...sets, methods: {...sets.methods, [key]: m}})
    const cities = scorer.stations.filter(s => scorer.eligible(s.id, key).ok)
    const weeks = scorer.weeks.filter(w => {
      const i = weekInfo(w)
      return i.season >= from && i.season <= to && p.months.includes(i.month)
    })
    const pts = new Map(cities.map(c => [c.city, []]))
    const wins = new Map(cities.map(c => [c.city, []]))
    for (const w of weeks) {
      const row = cities.map(c => [c.city, scorer.score(c.id, key, w).points]).filter(([, v]) => v != null)
      row.forEach(([c, v]) => pts.get(c).push(v))
      if (row.length < 2) continue
      for (const [c, v] of row) {
        const beat = row.reduce((s, [, o]) => s + (o < v ? 1 : o === v ? 0.5 : 0), -0.5)
        wins.get(c).push(beat / (row.length - 1))
      }
    }
    const avg = a => a.reduce((s, v) => s + v, 0) / a.length
    const rows = cities.filter(c => pts.get(c.city).length).map(c => ({city: c.city, avg: avg(pts.get(c.city)), win: avg(wins.get(c.city))}))
    if (!rows.length) { console.log(m.padEnd(12), 'no eligible cities'); continue }
    const byAvg = rows.map(r => r.avg).sort((a, b) => a - b)
    const byWin = [...rows].sort((a, b) => a.win - b.win)
    console.log(
      m.padEnd(12), String(rows.length).padEnd(6),
      `${byAvg[0].toFixed(1)} - ${byAvg[byAvg.length >> 1].toFixed(1)} - ${byAvg.at(-1).toFixed(1)}`.padEnd(24),
      `${pct(byWin[0].win)} - ${pct(byWin.at(-1).win)}`.padEnd(14),
      `${byWin.at(-1).city} / ${byWin[0].city}`,
    )
  }
}
