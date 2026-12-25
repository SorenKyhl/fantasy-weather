// Points the league's current rules would give each city if the forecast came true.
// Scoring weeks run Monday to Sunday, so each total covers a whole week: official
// reports for days already played, then the forecast. Actual scores never use this.
import {createScorer,mergeLive,mondayOf} from './scoring/index.js'
import {localDate} from './forecast.js'

const DAY=86400000
const FIELDS=['high','low','precip','snow']
const addDays=(date,n)=>new Date(Date.parse(date)+n*DAY).toISOString().slice(0,10)
const snowKeys=config=>config.snowSlots==='split'?['snowBelt','sunBelt']:['snow']

// Color cutoffs: how the top quarter, tenth and 3% of real city-weeks scored at this
// time of year. They follow the rules in use, and a quiet week stays uncolored.
export function pointLevels(scorer,weeks){
  const scores=[]
  for(const {city} of scorer.stations) for(const key of ['rain',...snowKeys(scorer.config),'temperature'])
    if(scorer.eligible(city,key).ok) for(const week of weeks) for(let year=1;year<=10;year++){
      const {points}=scorer.score(city,key,addDays(week,-364*year))
      if(points!=null) scores.push(points)
    }
  scores.sort((a,b)=>a-b)
  return [.75,.9,.97].map(q=>{
    const cut=scores[Math.floor(q*scores.length)]
    return cut>=10?Math.round(cut):Math.round(cut*10)/10
  })
}

// `history` is what loadHistory returns. The result is {levels, city(name)}, where city
// gives this week and next week as {name,start,end,scores:[{label,key,points,value,signed,reason}]}.
export function forecastPoints(snapshot,history,config,now=Date.now()){
  const reports=history.reports?.stations??{}, stations={}, starts={}
  for(const {id,city} of history.stations){
    const saved=snapshot.cities[city]
    if(!saved) continue
    const today=localDate(saved.timezone,now), start=starts[city]=mondayOf(today)
    const forecast=new Map(saved.days.map(d=>[d.date,d]))
    stations[id]={}
    for(let i=0;i<14;i++){
      const date=addDays(start,i), report=date<today?reports[id]?.[date]:null
      const day=Object.fromEntries(FIELDS.map(f=>[f,report?.[f]??forecast.get(date)?.[f]]))
      if(FIELDS.every(f=>Number.isFinite(day[f]))) stations[id][date]=day
    }
  }
  const dates=[...new Set(Object.values(stations).flatMap(Object.keys))].sort()
  const scorer=createScorer(mergeLive(history.archive??history,{dates,stations}),config)
  const week=(city,start,name)=>({name,start,end:addDays(start,6),scores:['rain','snow','temperature'].map(kind=>{
    const keys=kind==='snow'?snowKeys(scorer.config):[kind]
    const key=keys.find(k=>scorer.eligible(city,k).ok)??keys[0]
    const r=scorer.score(city,key,start), label={rain:'Rain',snow:'Snow',temperature:'Temp'}[kind]
    // Part of a week would look like a low score, so only whole weeks count.
    if(r.points!=null&&r.daysReported!==7) return {label,key,points:null,reason:'The forecast does not cover this whole week'}
    return {label,key,points:r.points,value:r.value,signed:r.signed,reason:r.reason}
  })})
  const monday=Object.values(starts).sort()[0]
  return {
    levels:monday?pointLevels(scorer,[monday,addDays(monday,7)]):[],
    city:name=>starts[name]?[week(name,starts[name],'This week'),week(name,addDays(starts[name],7),'Next week')]:null,
  }
}
