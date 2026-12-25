// A city's daily forecast as a self-contained card. Returns HTML, so any page can use it:
//   const {snapshot}=await loadForecast()
//   forecastCard(catalog[index],snapshot)+forecastCredit(snapshot)
// Pass forecastPoints(snapshot,history,rules()) as `points` to add predicted points.
// Every page that shows a card must also show forecastCredit (the data is CC BY 4.0).
import {cityForecast,condition,freshness} from './forecast.js'
import {formatShort} from './scoring/index.js'

const CLOUD='M7 15a4 4 0 1 1 1-8 5 5 0 0 1 9.5 1.5A3.3 3.3 0 0 1 17 15z'
const ICONS={
  sun:'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M19 5l-1.5 1.5m-11 11L5 19',
  partly:'M4 11a4.5 4.5 0 0 1 8-4M7.5 1v1.5M1.5 8H3m.5-5 1 1m7 0 1-1M9 20a3.5 3.5 0 1 1 1-7 5 5 0 0 1 9.5 1.5A2.8 2.8 0 0 1 19 20z',
  cloud:'M7 18a4 4 0 1 1 1-8 5 5 0 0 1 9.5 1.5A3.3 3.3 0 0 1 17 18z',
  fog:CLOUD+'M5 18h14M7 21h10',
  rain:CLOUD+'M8 18l-1 3m5-3-1 3m5-3-1 3',
  ice:CLOUD+'M8 18l-1 3m9-3-1 3M12 19v.01M11 22v.01',
  snow:CLOUD+'M8 18v.01M12 18v.01M16 18v.01M10 21v.01M14 21v.01',
  storm:CLOUD+'M12 13l-2 4h4l-2 5',
}
const DASH='<span aria-label="Not available">—</span>'
const known=(value,show)=>Number.isFinite(value)?show(value):DASH
const degrees=n=>Math.round(n)+'°'
// Small amounts stay visible instead of rounding to a dry day.
const inches=places=>n=>n===0?'0':n<.5/10**places?'&lt;'+(1/10**places).toFixed(places).slice(1):n.toFixed(places)
const day=(date,options)=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{...options,timeZone:'UTC'})

function sky(code){
  const {label,icon}=condition(code)
  return icon?`<svg role="img" aria-label="${label}" viewBox="0 0 24 24"><title>${label}</title><path d="${ICONS[icon]}"/></svg>`:DASH
}

// 0 is uncolored; 1 to 3 pass each cutoff.
const level=(points,levels)=>points>0?levels.filter(cut=>points>=cut).length:0
const NAMES=['','good','big','huge']

function pointsTable(city,{levels,city:weeksFor}){
  const weeks=weeksFor(city.name)
  if(!weeks) return ''
  const date=d=>day(d,{month:'short',day:'numeric'})
  const cell=s=>{
    if(s.points==null) return `<td><span title="${s.reason}" aria-label="${s.reason}">—</span></td>`
    const n=level(s.points,levels)
    return `<td${n?` class="points-${n}"`:''}><b>${s.points.toFixed(1)}</b>${n?`<span class="sr-only"> ${NAMES[n]}</span>`:''}<small>${formatShort(s.key,s.value,{signed:s.signed})}</small></td>`
  }
  return `<table class="forecast-points" aria-label="${city.name} predicted points"><thead><tr><th scope="col">Points</th>${weeks[0].scores.map(s=>`<th scope="col">${s.label}</th>`).join('')}</tr></thead>
    <tbody>${weeks.map(w=>`<tr><th scope="row">${w.name}<small>${date(w.start)} – ${date(w.end)}</small></th>${w.scores.map(cell).join('')}</tr>`).join('')}</tbody></table>`
}

export function pointsKey({levels}){
  if(!levels.length) return ''
  return `<p class="points-key">Predicted points per week: ${levels.map((cut,i)=>`<span class="points-${i+1}">${cut}+ ${NAMES[i+1]}</span>`).join(' ')}</p>`
}

export function forecastCard(city,snapshot,now=Date.now(),points=null){
  const {status,days,today,timezone}=cityForecast(snapshot,city.name,now)
  const heading=note=>`<header><h3>${city.name} <small>${city.state}</small></h3>${note?`<small>${note}</small>`:''}</header>`
  if(status!=='ready') return `<section class="forecast-card">${heading('')}
    <p>${status==='expired'?'The saved forecast has ended. New days appear after the next update.':'No forecast is available for this city.'}</p></section>`
  const zone=new Intl.DateTimeFormat('en-US',{timeZone:timezone,timeZoneName:'short'}).formatToParts(now).find(p=>p.type==='timeZoneName').value
  const row=(label,unit,cell,kind='')=>`<tr${kind?` class="${kind}"`:''}><th scope="row">${label}${unit?` <small>${unit}</small>`:''}</th>${days.map(d=>`<td>${cell(d)}</td>`).join('')}</tr>`
  return `<section class="forecast-card">${heading('Local days, '+zone)}
    ${points?pointsTable(city,points):''}
    <table aria-label="${city.name} daily forecast"><thead><tr><td></td>${days.map(d=>`<th scope="col">${d.date===today?'Today':day(d.date,{weekday:'short'})}<small>${day(d.date,{month:'numeric',day:'numeric'})}</small></th>`).join('')}</tr></thead>
    <tbody>${row('Sky','',d=>sky(d.code),'sky')}
    ${row('High','°F',d=>known(d.high,degrees),'high')}
    ${row('Low','°F',d=>known(d.low,degrees))}
    ${row('Chance','',d=>known(d.chance,n=>Math.round(n)+'%'))}
    ${row('Precip','in',d=>known(d.precip,inches(2)))}
    ${row('Snow','in',d=>known(d.snow,inches(1)))}</tbody></table></section>`
}

export function forecastCredit(snapshot,now=Date.now()){
  const {label}=freshness(snapshot,now)
  return `<p class="forecast-credit"><a href="https://open-meteo.com/">Weather data by Open-Meteo.com</a> (<a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>), rounded for display. Fetched <time datetime="${new Date(snapshot.fetchedAt).toISOString()}">${label}</time>.</p>`
}
