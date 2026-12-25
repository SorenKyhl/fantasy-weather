// Replay observation dates, not publication times. Keep provisional readings even
// when a starter later misses the minimum report count for weekly settlement.
import {createScorer,POSITIONS} from './index.js'
import {aggregateField} from './live.js'

// Flex takes its best category. The first wins a tie, as in the weekly score.
const FLEX=['rain','snow','snowBelt','sunBelt','temperature']

export function dailyTimeline({history,config,weekStart,lineups,scores}){
  const empty=state=>({state,days:[],changes:[]})
  const archiveEnd=history.weekStarts[(history.archiveWeeks??history.weekStarts.length)-1]
  if(weekStart<=archiveEnd) return empty('weekly')
  if(!history.daily) return empty('unscored')
  const scorer=createScorer(history,config)
  const starters=lineups.map(team=>team.map(({city,key})=>{
    const id=scorer.station(city).id
    const needs=(key==='flex'?FLEX:[key]).filter(k=>scorer.eligible(id,k).ok)
    return {city,key,id,needs,reports:[],previous:null}
  }))
  const changes=[]
  let held=null
  const days=Array.from({length:7},(_,i)=>{
    const date=new Date(Date.parse(weekStart)+i*86400000).toISOString().slice(0,10)
    if(date>history.today) return {date,status:'upcoming',totals:[null,null]}
    let received=0,reported=0,expected=0
    const teams=starters.map(team=>team.map(slot=>{
      const {city,key,id,needs,reports}=slot
      const report=history.daily[id]?.[date]
      const missing=needs.filter(k=>!report || aggregateField(POSITIONS[k].field,[report])==null)
      const day=missing.length<needs.length?report:null
      if(needs.length) expected++
      if(day){
        received++
        if(!missing.length) reported++
        reports.push(day)
      }
      let points=null, winner
      for(const k of needs){
        const observed=aggregateField(POSITIONS[k].field,reports)
        const scored=observed==null?null:scorer.score(id,k,date,{observed}).points
        if(scored!=null && (points==null || scored>points)) [points,winner]=[scored,k]
      }
      if(points!=null) points=Math.round(points*100)
      const change=day && points!=null?points-(slot.previous??0):null
      slot.previous=points
      return {city,key,day,missing,points,change,counts:!!needs.length,winner}
    }))
    const status=!received?'none':reported===expected?'complete':'partial'
    const totals=teams.map(team=>{
      const values=team.map(p=>p.points).filter(Number.isFinite)
      return received && values.length?values.reduce((a,b)=>a+b,0):null
    })
    const [a,b]=totals
    const leader=a==null||b==null||a===b?null:a>b?0:1
    const leadChange=leader!=null && held!=null && held!==leader
    if(leadChange) changes.push(i)
    held=leader??held
    return {date,status,reported,expected,teams,totals,leader,leadChange}
  })
  const last=days.findLast(d=>d.totals.some(Number.isFinite))
  if(!last) return empty('unscored')
  const settlement=last.totals.some((n,i)=>n!==scores[i])?scores:null
  return {state:'daily',days,changes,settlement}
}
