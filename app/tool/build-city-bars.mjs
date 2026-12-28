// Run before Flutter packages its assets. The server and the web UI are never
// started. Only station observations, local normals and coverage leave Node.
import {readFile, writeFile} from 'node:fs/promises'
import {fileURLToPath} from 'node:url'
import {resolve} from 'node:path'
import {createScorer} from '../../public/scoring/index.js'
import {dates, history} from '../../public/scoring/replay.js'

const output = new URL('../assets/draft/city-bars.json', import.meta.url)
export const rosters = {
  mine: ['Buffalo', 'Seattle', 'Phoenix', 'San Antonio',
    'Miami', 'Denver', 'Chicago', 'New Orleans'],
  opponent: ['Portland', 'Orlando', 'Cleveland', 'Reno',
    'Kansas City', 'Sioux Falls', 'Bangor', 'Los Angeles'],
}
const draft = [...rosters.mine, ...rosters.opponent]
export const metrics = ['rain', 'snow', 'temperature']

// Keep reported zeros. An unscored week, absent normal or incomplete past
// week must never depress a season total. Use the game's own eligibility.
export function compare(rows, metric) {
  if (!rows.length || rows.some(r => !Number.isFinite(r.observed)
    || !Number.isFinite(r.normal) || !Number.isFinite(r.points))) return null
  const days = rows.reduce((total, r) => total + (r.daysReported ?? 7), 0)
  if (!days) return null
  function amount(key) {
    const mean = metric === 'temperature'
    const value = rows.reduce((sum, r) =>
      sum + r[key] * (mean ? r.daysReported ?? 7 : 1), 0)
    return Number((mean ? value / days : value).toFixed(4))
  }
  return {actual: amount('observed'), normal: amount('normal'), days}
}

export function sample() {
  const scorer = createScorer(history)
  // Bind the sample to the newest scoring week with reports in the checkout.
  // A later build of the same checkout must show the same numbers.
  const weeks = dates.filter(d => d <= scorer.currentWeek)
  if (!weeks.length) throw new Error('The bundled season has not begun')
  const cities = {}
  for (const name of draft) {
    cities[name] = {}
    for (const metric of metrics) {
      const rows = weeks.map(date => scorer.score(name, metric, date))
      cities[name][metric] = {
        week: compare(rows.slice(-1), metric),
        season: compare(rows, metric),
      }
    }
  }
  return {
    seasonStart: weeks[0], weekStart: weeks.at(-1), week: weeks.length,
    asOf: scorer.today, baseline: scorer.config.baseline, rosters, cities,
  }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const body = JSON.stringify(sample(), null, 2) + '\n'
  const old = await readFile(output, 'utf8').catch(error => {
    if (error.code !== 'ENOENT') throw error
  })
  if (body !== old) {
    if (process.argv.includes('--check')) throw new Error('Rebuild the draft with npm run build:bars')
    await writeFile(output, body)
    console.log('Updated the bundled City bars sample')
  }
}
