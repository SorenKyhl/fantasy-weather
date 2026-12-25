// A city's daily forecast as a self-contained card. Returns HTML, so any page can use it:
//   const {snapshot}=await loadForecast()
//   forecastCard(catalog[index],snapshot)+forecastCredit(snapshot)
// Pass forecastPoints(snapshot,history,rules()) as `points` to add predicted points.
// Every page that shows a card must also show forecastCredit (the data is CC BY 4.0).
import {cityForecast,condition,freshness} from './forecast.js'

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
const degrees=n=>Number.isFinite(n)?Math.round(n)+'°':DASH
const day=(date,options)=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{...options,timeZone:'UTC'})

function sky(code){
  const {label,icon}=condition(code)
  return icon?`<svg role="img" aria-label="${label}" viewBox="0 0 24 24"><title>${label}</title><path d="${ICONS[icon]}"/></svg>`:DASH
}

const NAMES=['','good','big','huge']
const said=text=>`<span class="sr-only">${text} </span>`

// One score as a table cell, colored by what is shown so a rounded 38 matches the key's 38+.
function scoreCell(points,levels,amount){
  const digits=levels[0]<10?1:0 // methods that score low need the decimal
  const shown=(+points.toFixed(digits)||0).toFixed(digits), n=levels.filter(cut=>+shown>=cut).length
  const style=n?`points-${n}`:+shown===0?'zero':''
  return `<td${style?` class="${style}"`:''}>${n?said(NAMES[n]):''}${shown.replace('-','−')}${amount?`<small>${amount}</small>`:''}</td>`
}

// The weather behind a score: "0.44″", "3.1″" or "+9°" from normal. A trace shows only if
// it earned points, and none at all is left out.
function measured(key,amount,points){
  if(key==='temperature'){
    const n=Math.round(amount)
    return `${n>0?'+':n<0?'−':''}${Math.abs(n)}°`
  }
  const places=key==='rain'?2:1, text=amount.toFixed(places)
  return +text?text+'″':amount>0&&Math.round(points)?`&lt;${(.1**places).toFixed(places).slice(1)}″`:''
}

function pointsTable(city,weeks,levels){
  const cell=s=>s.points==null?`<td><span title="${s.reason}" aria-label="${s.reason}">—</span></td>`:
    scoreCell(s.points,levels,measured(s.key,s.signed??s.value,s.points))
  return `<table class="forecast-points" aria-label="${city.name} predicted points"><thead><tr><td></td>${weeks[0].scores.map(s=>`<th scope="col">${s.label}</th>`).join('')}</tr></thead>
    <tbody>${weeks.map(w=>`<tr><th scope="row">${w.name}</th>${w.scores.map(cell).join('')}</tr>`).join('')}</tbody></table>`
}

// The points each day adds, one row per category the city can score in.
function dailyPoints(days,weeks,levels){
  return weeks[0].scores.map(({label,key},i)=>{
    const added=Object.assign({},...weeks.map(w=>w.scores[i].days))
    if(!Object.keys(added).length) return ''
    return `<tr class="day-points"><th scope="row">${label}</th>${days.map(d=>added[d.date]==null?`<td>${DASH}</td>`:scoreCell(added[d.date].points,levels,measured(key,added[d.date].amount,added[d.date].points))).join('')}</tr>`
  }).join('')
}

export function pointsKey({levels}){
  if(!levels.length) return ''
  return `<p class="points-key">Points ${levels.map((cut,i)=>`<span class="points-${i+1}">${cut}+ ${NAMES[i+1]}</span>`).join(' ')}</p>`
}

// The day's snow or rain, whichever is more inches. Under 0.05 in stays blank.
function amount({snow,precip}){
  if(snow>=.05&&snow>=(precip??0)) return `${snow.toFixed(1)}″<small>snow</small>`
  if(precip>=.05) return `${precip.toFixed(1)}″<small>rain</small>`
  return Number.isFinite(snow)&&Number.isFinite(precip)?said('Little or none'):DASH
}

export function forecastCard(city,snapshot,now=Date.now(),points=null){
  const {status,days,today}=cityForecast(snapshot,city.name,now)
  const heading=`<h3>${city.name} <small>${city.state}</small></h3>`
  if(status!=='ready') return `<section class="forecast-card">${heading}
    <p>${status==='expired'?'The saved forecast has ended. New days appear after the next update.':'No forecast is available for this city.'}</p></section>`
  const weeks=points?.city(city.name)
  // With points, a first column names the score rows.
  const row=(cell,kind)=>`<tr class="${kind}">${weeks?'<td></td>':''}${days.map(d=>`<td>${cell(d)}</td>`).join('')}</tr>`
  return `<section class="forecast-card">${heading}
    ${weeks?pointsTable(city,weeks,points.levels):''}
    <table${weeks?' class="daily-points"':''} aria-label="${city.name} daily forecast"><thead><tr>${weeks?'<td></td>':''}${days.map(d=>`<th scope="col">${d.date===today?'Today':day(d.date,{weekday:'short'})}</th>`).join('')}</tr></thead>
    <tbody>${row(d=>sky(d.code),'sky')}
    ${row(d=>said('High')+degrees(d.high),'high')}
    ${row(d=>said('Low')+degrees(d.low),'low')}
    ${weeks?dailyPoints(days,weeks,points.levels):row(amount,'amount')}</tbody></table></section>`
}

export function forecastCredit(snapshot,now=Date.now()){
  const {label}=freshness(snapshot,now)
  return `<p class="forecast-credit"><a href="https://open-meteo.com/">Weather data by Open-Meteo.com</a> (<a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>), rounded for display. Fetched <time datetime="${new Date(snapshot.fetchedAt).toISOString()}">${label}</time>.</p>`
}
