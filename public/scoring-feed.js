import {createScorer,formatObservation,mondayOf,POSITIONS} from './scoring/index.js'
import {aggregateReports} from './scoring/live.js'
import {esc} from './identity.js'

// Rebuild week-to-date inputs without changing the archive or the league scorer.
// The weekly result is authoritative when a closed week lacks enough reports.
export function scoringFeed(history,config,start,starters){
  const weekly=createScorer(history,config)
  const index=history.weekStarts.indexOf(start)
  const daily=index >= history.archiveWeeks
  const ids=new Set(starters.map(p=>weekly.station(p.city).id))
  const reports=id=>history.dailyReports?.[id]??{}
  const dates=daily?[...new Set([...ids].flatMap(id=>Object.keys(reports(id))))]
    .filter(date=>mondayOf(date)===start && date<=history.today).sort():[]
  const groups=[],previous=new Map()
  function append(date,scorer,kind){
    const events=[]
    for(const p of starters){
      const result=scorer.score(p.city,p.key,start)
      const score=result.points==null?null:Math.round(result.points*100)
      const before=previous.get(p)
      if(score==null && before==null) continue
      if(before?.score===score && before.winner===result.winner) continue
      const event={...p,date:kind==='weekly'?null:date,score,delta:(score??0)-(before?.score??0),winner:result.winner,
        observation:formatObservation(result),how:scorer.explain(p.city,result.winner??p.key,start)}
      events.push(event)
      if(score==null) previous.delete(p)
      else previous.set(p,event)
    }
    if(events.length){
      const totals=new Map()
      for(const {id,score} of previous.values()) totals.set(id,(totals.get(id)??0)+score)
      groups.push({date,kind,events,totals})
    }
  }
  for(const date of dates){
    const series={...history.series}
    for(const id of ids){
      const entries=Object.entries(reports(id)).filter(([d])=>d>=start && d<=date).map(([,obs])=>obs)
      const station=series[id]={...series[id]}
      for(const field of ['precip','snow','tavg']){
        station[field]=station[field].with(index,aggregateReports(field,entries,true))
      }
    }
    append(date,createScorer({...history,series},config),'daily')
  }
  const end=new Date(Date.parse(start)+6*86400000).toISOString().slice(0,10)
  append(dates.length?end:start,weekly,dates.length?'settlement':'weekly')
  return groups
}

export function feedView(groups,{future,pair,teams,labels,format}){
  if(future) return '<p class="feed-note">Upcoming matchup · Scoring begins when reports arrive.</p>'
  if(!groups.length) return '<p class="feed-note">No starter scores reported for this week.</p>'
  const weekly=groups[0].kind==='weekly'
  const note=weekly?'Weekly totals only · Daily scoring history unavailable.':'Week-to-date changes · Select a starter for score math.'
  return `<div class="score-feed"><p class="feed-note">${note}</p>${groups.map(({date,kind,events,totals},i)=>{
    const heading=kind==='daily'?date:kind==='weekly'?'Week of '+date:date+' · Week close · Incomplete reports excluded'
    return `<h3>${heading}</h3>
      <div class="feed-totals">${pair.map(id=>`<span>${esc(teams[id])} <b>${format(totals.get(id))}</b></span>`).join('')}</div>
      ${events.map(({city,id,slot,score,delta,winner,observation},j)=>`
        <button data-change="${i}:${j}">
          <span><small>${esc(teams[id])} · ${labels[slot]}${winner?' · '+POSITIONS[winner].label:''}</small>
          ${esc(city)}<small>${esc(observation)}</small></span>
          <span class="${delta<0?'loss':''}">${!weekly&&delta>0?'+':''}${format(delta)}
          <small>${score==null?'Excluded':weekly?'points':format(score)+' total'}</small></span>
        </button>`).join('')}`
  }).join('')}</div>`
}
