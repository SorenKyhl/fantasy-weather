import {createScorer,loadHistory,mondayOf,formatAmount,formatShort,formatObservation,rateLabel,POSITIONS,METHODS} from './index.js'
export {formatAmount,formatShort,formatObservation}

const history=await loadHistory()
// The league's week 4 is the current real week, scored live from NWS daily reports.
// Override with ?week=YYYY-MM-DD in the browser or REPLAY_WEEK in Node to replay any week.
function anchorWeek(){
  if(typeof location!=="undefined"){
    const q=new URLSearchParams(location.search).get('week')
    if(q && /^\d{4}-\d{2}-\d{2}$/.test(q)) return mondayOf(q)
  }
  if(typeof process!=="undefined" && process.env?.REPLAY_WEEK) return mondayOf(process.env.REPLAY_WEEK)
  return null
}
const liveWeek=createScorer(history).currentWeek
const anchor=anchorWeek()??liveWeek
export const current=4
export const dates=Array.from({length:7},(_,i)=>new Date(Date.parse(anchor)+(i-current+1)*7*86400000).toISOString().slice(0,10))
// True when week 4 is still being played (the real current week), so it isn't final yet.
export const inProgress=anchor===liveWeek && !!history.today && history.today<new Date(Date.parse(anchor)+6*86400000).toISOString().slice(0,10)
export const asOf=history.today??null
const short=d=>new Date(d+'T00:00:00Z').toLocaleDateString('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})
export const note=(inProgress
  ? `Live · NWS daily climate reports through ${short(asOf)}, then NOAA GHCN-Daily once published · `
  : 'NOAA GHCN-Daily · ')+`${short(dates[0])} – ${short(dates[6])} · Projections average the same week in the three prior years. Unreported or ineligible slots are excluded.`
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

// Estimated points use the same scoring rules on three prior 52-week offsets.
export function replay(city,key,week){
  const id=[city,key,week].join('/')
  if(cache.has(id)) return cache.get(id)
  const date=dates[week-1]
  const result=scorer.score(city,key,date)
  const prior=[1,2,3].map(y=>new Date(Date.parse(date)-y*364*86400000).toISOString().slice(0,10))
    .map(d=>scorer.score(city,key,d)).filter(r=>Number.isFinite(r.points))
  const avg=a=>a.length?a.reduce((x,y)=>x+y,0)/a.length:null
  const projected=prior.length?Math.round(avg(prior.map(r=>r.points))*100)/100:null
  // Projection in weather units too, e.g. "0.62 in rain" (flex uses each year's winning category)
  const projectedValue=key==='flex'?null:avg(prior.map(r=>r.value))
  const row={...result,projected,projectedValue,observation:formatObservation(result),
    projectedObservation:projectedValue==null?null:formatAmount(key,projectedValue)}
  cache.set(id,row)
  return row
}

export function settingsPanel(){
  function select(label,field,options,value=rules()[field]){
    return `<label>${label}<select name="${field}">${Object.entries(options).map(([key,title])=>`<option value="${key}" ${key===value?'selected':''}>${title}</option>`).join('')}</select></label>`
  }
  return `<section class="pool settings"><h3>Summit League · Scoring</h3>
    <p>Changes recalculate this replay immediately and stay in this browser. Rain includes melted snow and ice. Each team starts two cities per category and one flex. Flex scores the best of the three each week. Split snow assigns one snow slot to each belt.</p>
    ${select('Dry weeks','dryWeeks',{zero:'Zero points',penalty:'Penalty'})}
    ${select('Snow slots','snowSlots',{single:'Single',split:'Snow belt + Sun belt'})}
    ${select('Snow eligibility','snowEligibility',{calibrated:'Calibrated',all:'All reporting cities'})}
    <h3>Position methods</h3>
    ${scorer.positions.map(p=>select(p.label,p.key,Object.fromEntries(p.methods.map(m=>[m,METHODS[m].label])),p.method)+'<p>'+(p.method==='fixed'?'<b>'+rateLabel(rules(),p.key)+'</b>, the same for every city. ':'')+METHODS[p.method].describe+'</p>').join('')}
    <button data-reset="true">Restore defaults</button></section>`
}
