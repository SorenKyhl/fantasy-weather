#!/usr/bin/env node
// Save a daily forecast for every league city, for the Forecast page.
//
// One Open-Meteo request covers all cities, so browsers only ever load the saved
// file and never call the forecast service. Forecasts are for each city's official
// station, with days split at local midnight. They never change league scores.
//
//   node scripts/update-forecast.mjs
//
// Writes public/data/weather-forecast.json. A failed or incomplete response leaves
// the previous file, and its fetchedAt time, unchanged.
// The free API is for non-commercial use and its data is CC BY 4.0: https://open-meteo.com/en/licence

import {readFileSync, writeFileSync} from 'node:fs'

const ROOT = new URL('..', import.meta.url)
const FIELDS = {
  code: ['weather_code', 'wmo code'],
  high: ['temperature_2m_max', '°F'],
  low: ['temperature_2m_min', '°F'],
  chance: ['precipitation_probability_max', '%'],
  precip: ['precipitation_sum', 'inch'],
  snow: ['snowfall_sum', 'inch'],
}

export function requestUrl(stations) {
  return 'https://api.open-meteo.com/v1/forecast?' + new URLSearchParams({
    latitude: stations.map(s => s.lat).join(),
    longitude: stations.map(s => s.lon).join(),
    elevation: stations.map(s => s.elevationM).join(),
    daily: Object.values(FIELDS).map(([name]) => name).join(),
    temperature_unit: 'fahrenheit', precipitation_unit: 'inch', timezone: 'auto', // Enough to score this week and next, even if the file is a day old. Past days
    // stand in for official reports that are late or leave out snow.
    past_days: '7', forecast_days: '15',
  })
}

// Results come back in request order. Check that, and the units, before trusting them.
export function normalize(results, stations, fetchedAt) {
  if (!Array.isArray(results) || results.length !== stations.length) throw Error(`expected ${stations.length} cities`)
  const cities = {}
  stations.forEach((s, i) => {
    const {latitude, longitude, timezone, daily, daily_units: units} = results[i]
    if (!(Math.abs(latitude - s.lat) < 0.5 && Math.abs(longitude - s.lon) < 0.5)) throw Error(`${s.city}: wrong location`)
    if (!timezone || !daily?.time?.length) throw Error(`${s.city}: no daily forecast`)
    for (const [name, unit] of Object.values(FIELDS)) {
      if (units?.[name] !== unit) throw Error(`${s.city}: ${name} is in ${units?.[name]}, not ${unit}`)
      if (daily[name]?.length !== daily.time.length) throw Error(`${s.city}: ${name} is incomplete`)
    }
    cities[s.city] = {timezone, days: daily.time.map((date, d) => ({
      date, ...Object.fromEntries(Object.entries(FIELDS).map(([key, [name]]) => [key, daily[name][d]])),
    }))}
  })
  return {source: 'Open-Meteo.com', license: 'CC BY 4.0', fetchedAt, units: {temperature: '°F', precip: 'in', snow: 'in', chance: '%'}, cities}
}

async function getJson(url) {
  for (let attempt = 0; ; attempt++) {
    try {
      const res = await fetch(url, {headers: {'User-Agent': 'fantasy-weather forecast'}, signal: AbortSignal.timeout(30000)})
      if (!res.ok) throw Error(`HTTP ${res.status}`)
      return await res.json()
    } catch (e) {
      if (attempt >= 3) throw e
      await new Promise(r => setTimeout(r, 5000 * 2 ** attempt))
    }
  }
}

if (import.meta.main) {
  try {
    const {stations} = JSON.parse(readFileSync(new URL('public/data/weather-weekly.json', ROOT), 'utf8'))
    const out = normalize(await getJson(requestUrl(stations)), stations, new Date().toISOString())
    writeFileSync(new URL('public/data/weather-forecast.json', ROOT), JSON.stringify(out))
    console.error(`wrote public/data/weather-forecast.json (${stations.length} cities)`)
  } catch (e) {
    console.error(`${e.cause?.code ?? e.message}; leaving weather-forecast.json unchanged`)
    process.exitCode = 1
  }
}
