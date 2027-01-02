import {createScorer,loadHistory,mondayOf,formatAmount,formatShort,formatObservation,usualFlex,rateLabel,DEFAULT_CONFIG,POSITIONS,METHODS} from './index.js'
import {expectedFinal} from './expected.js'
export {formatAmount,formatShort,formatObservation}

export const history=await loadHistory()
// The season is seven fixed weeks, so a week keeps its number, pairings and result.
const SEASON_START='2026-11-30', SEASON_WEEKS=7, DAY=86400000
const plusDays=(date,n)=>new Date(Date.parse(date)+n*DAY).toISOString().slice(0,10)
// Override with ?week=YYYY-MM-DD in the browser or REPLAY_WEEK in Node to replay any week.
function replayWeek(){
  if(typeof location!=="undefined"){
    const q=new URLSearchParams(location.search).get('week')
    if(q && /^\d{4}-\d{2}-\d{2}$/.test(q)) return mondayOf(q)
  }
  if(typeof process!=="undefined" && process.env?.REPLAY_WEEK) return mondayOf(process.env.REPLAY_WEEK)
  return null
}
// The league's week turns over Monday at noon Central, once Sunday's reports are in.
const realWeek=mondayOf(new Intl.DateTimeFormat('en-CA',{timeZone:'America/Chicago'}).format(Date.now()-DAY/2))
const liveWeek=createScorer(history).currentWeek
const override=replayWeek()
const anchor=override??realWeek
const sinceStart=(Date.parse(anchor)-Date.parse(SEASON_START))/(7*DAY)
// A replay from outside the season is shown as week 4 of its own seven weeks.
const outside=override!=null && (sinceStart<0 || sinceStart>=SEASON_WEEKS)
const start=outside?plusDays(override,-21):SEASON_START
export const dates=Array.from({length:SEASON_WEEKS},(_,i)=>plusDays(start,7*i))
// The latest week that has begun: 0 before the season, and the last week after it.
export const current=outside?4:Math.max(0,Math.min(SEASON_WEEKS,Math.floor(sinceStart)+1))
// True while the current week is still being played, so it isn't final yet.
export const inProgress=dates[current-1]===(override?liveWeek:realWeek) && !!history.today && history.today<plusDays(dates[current-1],6)
// True when a past week was chosen for replay, not the newest one with reports.
export const replaying=override!=null && override<liveWeek
export const asOf=history.today??null
const storageKey='fantasy-weather:summit:rules:v1'
function savedRules(){
  if(typeof window==="undefined") return {}
  try{return JSON.parse(localStorage.getItem(storageKey))||{}}catch{return {}}
}
let scorer=createScorer(history,savedRules())
const cache=new Map()
export const rules=()=>scorer.config
export const rate=key=>key==='flex'?'Each category\'s own rate':rateLabel(scorer.config,key)
export const categories=()=>[...scorer.positions.map(p=>({...p,describe:p.describe+' · '+rateLabel(scorer.config,p.key)})),{key:'flex',label:'Flex',describe:'Best weekly score from rain, snow or temperature. Only one category counts.'}]
export const stations=scorer.stations
export function configure(field,value){
  const config=field==='reset'?{}:structuredClone(rules())
  if(field in POSITIONS) config.methods[field]=value
  else if(field!=='reset') config[field]=value
  scorer=createScorer(history,config)
  cache.clear()
  if(typeof window!=="undefined") try{localStorage.setItem(storageKey,JSON.stringify(config))}catch{}
}

export const eligible=(city,key)=>scorer.eligible(city,key)
export const explain=(city,key,week)=>scorer.explain(city,key,dates[week-1])

const priorDates=date=>[1,2,3].map(y=>new Date(Date.parse(date)-y*364*86400000).toISOString().slice(0,10))
// Estimated points use the same scoring rules on three prior 52-week offsets.
export function replay(city,key,week){
  const id=[city,key,week].join('/')
  if(cache.has(id)) return cache.get(id)
  const date=dates[week-1]
  const result=scorer.score(city,key,date)
  const prior=priorDates(date)
    .map(d=>scorer.score(city,key,d)).filter(r=>Number.isFinite(r.points))
  const avg=a=>a.length?a.reduce((x,y)=>x+y,0)/a.length:null
  const projected=prior.length?Math.round(avg(prior.map(r=>r.points))*100)/100:null
  // Projection in weather units too, e.g. "0.62 in rain" (flex has none, see usualFlex)
  const projectedValue=key==='flex'?null:avg(prior.map(r=>r.value))
  const row={...result,projected,projectedValue,prior,observation:formatObservation(result),
    projectedObservation:projectedValue==null?null:formatAmount(key,projectedValue),
    usual:key==='flex'?usualFlex(prior):null}
  cache.set(id,row)
  return row
}

// Expected final points for a week in progress. See expected.js.
export const outlook=(city,key,week)=>expectedFinal(scorer,city,key,dates[week-1],priorDates(dates[week-1]))
// Days of the current week that at least one city has reported.
export const elapsed=asOf&&current?Math.max(0,Math.min(7,(Date.parse(asOf)-Date.parse(dates[current-1]))/DAY+1)):0

const FIELDS={rain:'precip',snow:'snow',temp:'tavg'}
// A city's plain weather for a week, whether or not it can score. The projection
// averages the same three prior weeks that replay() uses.
export function weather(city,kind,week){
  const raw=history.series[scorer.station(city).id][FIELDS[kind]]
  const at=years=>raw[history.weekStarts.indexOf(new Date(Date.parse(dates[week-1])-years*364*86400000).toISOString().slice(0,10))]??null
  const prior=[1,2,3].map(at).filter(v=>v!=null)
  return {actual:week>current?null:at(0),projected:prior.length?prior.reduce((a,b)=>a+b,0)/prior.length:null}
}

export function settingsPanel(){
  const initial=field=>field in POSITIONS?DEFAULT_CONFIG.methods[field]:DEFAULT_CONFIG[field]
  const tag=(field,value)=>value===initial(field)?'<span class="tag">Default</span>':'<span class="tag changed">Changed</span>'
  function select(label,field,options,value=rules()[field]){
    return `<label><span>${label} ${value===initial(field)?'':tag(field,value)}</span><select name="${field}">${Object.entries(options).map(([key,title])=>`<option value="${key}" ${key===value?'selected':''}>${title}${key===initial(field)?' (default)':''}</option>`).join('')}</select></label>`
  }
  const methods=p=>Object.fromEntries(p.methods.map(m=>[m,METHODS[m].label]))
  const core=['rain',...(rules().snowSlots==='split'?['snowBelt','sunBelt']:['snow']),'temperature'].map(key=>scorer.positions.find(p=>p.key===key))
  const extra=scorer.positions.filter(p=>!core.includes(p))
  return `<section class="pool settings"><h3>Used by the app</h3>
    <p>These three metrics fill every lineup: two cities each, plus one flex that scores the best of the three.</p>
    <div class="core-metrics">${core.map(p=>`<div><h4>${p.label} ${tag(p.key,p.method)}</h4><b>${rateLabel(rules(),p.key)}</b><p>${p.describe}. ${p.method==='fixed'?'Same rate for every city.':METHODS[p.method].describe}</p>
      <select name="${p.key}" aria-label="${p.label} scoring method">${Object.entries(methods(p)).map(([m,title])=>`<option value="${m}" ${m===p.method?'selected':''}>${title}${m===initial(p.key)&&m!==p.method?' (default)':''}</option>`).join('')}</select></div>`).join('')}</div>
    <h3>Optional rules</h3>
    <p>Alternatives for the metrics above. Changes recalculate this replay immediately and stay in this browser.</p>
    ${select('Dry weeks','dryWeeks',{zero:'Zero points',penalty:'Penalty'})}
    ${select('Snow slots','snowSlots',{single:'Single',split:'Snow belt + Sun belt'})}
    ${select('Snow eligibility','snowEligibility',{calibrated:'Calibrated',all:'All reporting cities'})}
    <h3>Other metrics</h3>
    <p>Not used in lineups or matchup scores. You can view them in Cities and Data. These methods set their points in Cities.</p>
    ${extra.map(p=>select(p.label,p.key,methods(p),p.method)+'<p>'+p.describe.replace(/\.$/,'')+'. '+METHODS[p.method].describe+'</p>').join('')}
    <button data-reset="true">Restore defaults</button></section>`
}
