import {readFileSync} from 'node:fs'
import type {CityScoringData} from './scoring.ts'

// data/cities.json is built by scripts/build-cities.mjs from the prototype's catalog and
// weather archive. The order is the draft pool order.
export interface City extends CityScoringData {
  name: string
  state: string
  region: string
  pool_index: number
  station_id: string
  // null for the three stations that issue no daily climate report in the prototype's list.
  nws_cli_id: string | null
  latitude_deg: number
  longitude_deg: number
}

export const CITIES: readonly City[] = JSON.parse(readFileSync(new URL('../data/cities.json', import.meta.url), 'utf8'))
export const CITY_BY_ID: ReadonlyMap<string, City> = new Map(CITIES.map(c => [c.city_id, c]))
