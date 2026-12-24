import {createScorer,loadHistory,POSITIONS,METHODS} from './index.js'

const history=await loadHistory()
export const dates=Array.from({length:7},(_,i)=>new Date(Date.UTC(2022,0,3+7*i)).toISOString().slice(0,10))
const storageKey='fantasy-weather:summit:rules:v1'
function savedRules(){
  if(typeof window==="undefined") return {}
  try{return JSON.parse(localStorage.getItem(storageKey))||{}}catch{return {}}
}
let scorer=createScorer(history,savedRules())
const cache=new Map()
export const rules=()=>scorer.config
export const categories=()=>[...scorer.positions,{key:'flex',label:'Flex',describe:'Best weekly score from rain, snow or temperature. Only one category counts.'}]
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
    .map(d=>scorer.score(city,key,d).points).filter(Number.isFinite)
  const projected=prior.length?Math.round(prior.reduce((a,b)=>a+b,0)*100/prior.length)/100:null
  const row={...result,projected}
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
    ${scorer.positions.map(p=>select(p.label,p.key,Object.fromEntries(p.methods.map(m=>[m,METHODS[m].label])),p.method)+'<p>'+METHODS[p.method].describe+'</p>').join('')}
    <button data-reset="true">Restore defaults</button></section>`
}
