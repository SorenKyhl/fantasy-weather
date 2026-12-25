// Points the league's current rules would give each city if the forecast came true.
// Scoring weeks run Monday to Sunday, so each total covers a whole week: official
// reports for days already played, then the forecast. Actual scores never use this.
import {createScorer,mondayOf} from './scoring/index.js'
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

// What a run of days adds up to, rounded like the weekly archive. `normal` stands in
// for the days still to come, so temperature builds up over the week as rain and snow do.
const sum=(days,pick)=>days.reduce((total,d)=>total+pick(d),0)
const round=(n,places)=>Math.round(n*10**places)/10**places
const TOTAL={
  rain:days=>round(sum(days,d=>d.precip),2),
  snow:days=>round(sum(days,d=>d.snow),1),
  temperature:(days,normal)=>round(normal+sum(days,d=>(d.high+d.low)/2-normal)/7,1),
}
// One day's own measurement. Temperature is its average compared with normal.
const DAILY={rain:d=>d.precip,snow:d=>d.snow,temperature:(d,normal)=>(d.high+d.low)/2-normal}
const LABEL={rain:'Rain',snow:'Snow',temperature:'Temp'}

// `history` is what loadHistory returns. The result is {levels, city(name)}. For each of
// this week and next, city gives {name,start,end,scores:[{label,key,points,value,signed,reason,days}]}.
// `days` maps each date to its own amount and the points it adds to the week, given the days before it, so
// they add up to the week. A day that brings temperature back toward normal takes points away.
export function forecastPoints(snapshot,history,config,now=Date.now()){
  const scorer=createScorer(history,config), reports=history.daily??{}
  function outlook(city){
    const saved=snapshot.cities[city]
    if(!saved) return null
    const {id}=scorer.station(city), today=localDate(saved.timezone,now)
    const forecast=new Map(saved.days.map(d=>[d.date,d]))
    const dayOn=date=>{
      const report=date<today?reports[id]?.[date]:null
      const day=Object.fromEntries(FIELDS.map(f=>[f,report?.[f]??forecast.get(date)?.[f]]))
      return FIELDS.every(f=>Number.isFinite(day[f]))?day:null
    }
    return ['This week','Next week'].map((name,n)=>{
      const start=addDays(mondayOf(today),7*n), dates=Array.from({length:7},(_,i)=>addDays(start,i)), week=dates.map(dayOn)
      const missing=week.indexOf(null), known=missing<0?week:week.slice(0,missing)
      const scores=Object.keys(LABEL).map(kind=>{
        const keys=kind==='snow'?snowKeys(scorer.config):[kind]
        const key=keys.find(k=>scorer.eligible(city,k).ok)??keys[0]
        const score=observed=>scorer.score(city,key,start,{observed})
        const {normal,points:quiet,reason}=score(0), label=LABEL[kind]
        if(quiet==null) return {label,key,points:null,reason,days:{}}
        const upTo=n=>score(TOTAL[kind](known.slice(0,n),normal)), days={}
        let before=upTo(0).points, last
        known.forEach((day,i)=>{
          last=upTo(i+1)
          days[dates[i]]={points:last.points-before,amount:DAILY[kind](day,normal)}
          before=last.points
        })
        // Part of a week would look like a low score, so only whole weeks get a total.
        return missing<0?{label,key,points:last.points,value:last.value,signed:last.signed,days}:
          {label,key,points:null,reason:'The forecast does not cover this whole week',days}
      })
      return {name,start,end:dates[6],scores}
    })
  }
  const monday=mondayOf(new Date(now).toISOString().slice(0,10))
  return {levels:pointLevels(scorer,[monday,addDays(monday,7)]),city:outlook}
}
