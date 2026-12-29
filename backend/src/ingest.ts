// Ingest: reads the NWS Daily Climate Reports (CLI) for the last days and stores one raw
// reading per city and day. The source is the one the prototype's scripts/update-live.mjs
// uses: Iowa Environmental Mesonet parses every CLI into one nationwide JSON file per day.
// A run writes only readings that changed, so a second run with the same reports writes nothing.

import {readFile} from 'node:fs/promises'
import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {CITIES} from './cities.ts'
import {newErrorRef} from './ids.ts'
import {addDays, chicagoDate} from './time.ts'

// The properties of one station's report that ingest reads.
export interface CliReport {
  station: string
  valid: string
  product?: string
  high?: unknown
  low?: unknown
  precip?: unknown
  snow?: unknown
}

export interface ClimateSource {
  name: 'fixtures' | 'live'
  // Every station's report for one local date.
  fetchDay(date: string): Promise<CliReport[]>
}

const reportsOf = (body: {features?: {properties: CliReport}[]}) => (body.features ?? []).map(f => f.properties)

export const liveSource: ClimateSource = {
  name: 'live',
  async fetchDay(date) {
    const res = await fetch(`https://mesonet.agron.iastate.edu/geojson/cli.py?dt=${date}`, {
      headers: {'User-Agent': 'weather-game score ingest'}, signal: AbortSignal.timeout(30000),
    })
    if (!res.ok) throw Error(`Iowa Environmental Mesonet answered HTTP ${res.status} for ${date}`)
    return reportsOf(await res.json() as {features?: {properties: CliReport}[]})
  },
}

// Recorded responses (scripts/record-cli-fixtures.mjs). A date without a recording fails
// like a failed request, so a test cannot pass on data that is not there.
export function fixtureSource(dir: URL): ClimateSource {
  return {
    name: 'fixtures',
    async fetchDay(date) {
      return reportsOf(JSON.parse(await readFile(new URL(`${date}.json`, dir), 'utf8')))
    },
  }
}

// CLI writes "M" for missing and "T" for a trace, which scores as 0 like NOAA's archive.
function amount(value: unknown): number | null {
  if (value === 'T') return 0
  const n = typeof value === 'number' ? value : value == null || value === '' ? NaN : Number(value)
  return Number.isFinite(n) ? n : null
}

const INGEST_DAYS = 8 // this scoring week and the last day or two of the week before
const VALUE_KEYS = ['high_f', 'low_f', 'precip_in', 'snow_in', 'report_id'] as const

export interface IngestSummary {
  [key: string]: string | number | null
  source: string
  from_date: string
  to_date: string
  days_requested: number
  days_failed: number
  stations_expected: number
  stations_read: number
  stations_missing: number
  readings_written: number
  readings_unchanged: number
  duration_ms: number
}

export async function runIngest(deps: Deps, request_id: string, range?: {from_date: string; to_date: string}): Promise<IngestSummary> {
  const started = Date.now()
  const log = deps.log.child({request_id})
  const to_date = range?.to_date ?? chicagoDate(deps.now())
  const from_date = range?.from_date ?? addDays(to_date, 1 - INGEST_DAYS)
  const dates: string[] = []
  for (let d = from_date; d <= to_date; d = addDays(d, 1)) dates.push(d)
  const stations = CITIES.filter(c => c.nws_cli_id)
  const summary: IngestSummary = {
    source: deps.climateSource.name, from_date, to_date, days_requested: dates.length, days_failed: 0,
    stations_expected: stations.length, stations_read: 0, stations_missing: 0, readings_written: 0, readings_unchanged: 0, duration_ms: 0,
  }
  const readSomewhere = new Set<string>()

  for (const date of dates) {
    let reports: CliReport[]
    try {
      reports = await deps.climateSource.fetchDay(date)
    } catch (error) {
      summary.days_failed++
      log.error('ingest.day.failed', {error_ref: newErrorRef(), date, source: deps.climateSource.name, error})
      continue
    }
    const byStation = new Map(reports.filter(r => r.valid === date).map(r => [r.station, r]))
    const docRefs = stations.map(c => deps.db.collection('cities').doc(c.city_id).collection('readings').doc(date))
    const existing = await deps.db.getAll(...docRefs)
    const batch = deps.db.batch()
    const missing: string[] = []
    let written = 0, unchanged = 0
    stations.forEach((city, i) => {
      const report = byStation.get(city.nws_cli_id!)
      if (!report) return void missing.push(city.nws_cli_id!)
      readSomewhere.add(city.city_id)
      const reading = {
        city_id: city.city_id, date, high_f: amount(report.high), low_f: amount(report.low),
        precip_in: amount(report.precip), snow_in: amount(report.snow), source: 'nws_cli', report_id: report.product ?? null,
      }
      const before = existing[i]!.data()
      if (before && VALUE_KEYS.every(k => before[k] === reading[k])) return void unchanged++
      batch.set(docRefs[i]!, {...reading, ingested_at: deps.now()})
      written++
    })
    if (written) await batch.commit()
    summary.readings_written += written
    summary.readings_unchanged += unchanged
    // A station with no report for a day stays missing. Scoring never reads it as a dry day.
    log.info('ingest.day.read', {date, stations_read: stations.length - missing.length, stations_missing: missing.length, missing_station_ids: missing.join(','), readings_written: written, readings_unchanged: unchanged})
  }

  summary.stations_read = readSomewhere.size
  summary.stations_missing = stations.length - readSomewhere.size
  summary.duration_ms = Date.now() - started
  if (summary.days_failed === dates.length) {
    throw new AppError(502, 'ingest/source_unavailable', 'The weather source did not answer.', summary)
  }
  log.info('server.ingest.completed', summary)
  await deps.track('server.ingest.completed', {request_id}, summary)
  return summary
}
