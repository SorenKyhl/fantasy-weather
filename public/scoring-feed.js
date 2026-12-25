import {createScorer,formatAmount,formatObservation,mondayOf,POSITIONS} from './scoring/index.js'
import {aggregateReports} from './scoring/live.js'
import {esc} from './identity.js'

export const dayName=(date,weekday='long')=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{weekday,month:'short',day:'numeric',timeZone:'UTC'})
// Report times are stored as yyyymmddhhmm in UTC.
function issuedTime(stamp){
  const [,y,m,d,h,min]=/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)$/.exec(stamp??'')??[]
  if(!y) return ''
  const at=new Date(Date.UTC(y,m-1,d,h,min))
  return `<time datetime="${at.toISOString()}">${at.toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'})}</time>`
}

// Rebuild week-to-date inputs without changing the archive or the league scorer.
// The weekly result is authoritative when a closed week lacks enough reports.
export function scoringFeed(history,config,start,starters){
  const weekly=createScorer(history,config)
  const index=history.weekStarts.indexOf(start)
  const daily=index >= history.archiveWeeks
  const ids=new Set(starters.map(p=>weekly.station(p.city).id))
  const reports=id=>history.daily?.[id]??{}
  const dates=daily?[...new Set([...ids].flatMap(id=>Object.keys(reports(id))))]
    .filter(date=>mondayOf(date)===start && date<=history.today).sort():[]
  const groups=[],previous=new Map()
  // Flex can score from any eligible category, so one usable reading is enough.
  function hasReading({city,key},report){
    return (key==='flex'?weekly.flexKeys():[key]).some(k=>weekly.eligible(city,k).ok &&
      report && aggregateReports(POSITIONS[k].field,[report],true)!=null)
  }
  function append(date,scorer,kind){
    const events=[],missing=[]
    for(const p of starters){
      const result=scorer.score(p.city,p.key,start)
      const score=result.points==null?null:Math.round(result.points*100)
      const before=previous.get(p)
      const report=reports(result.stationId)[date]
      if(kind==='daily' && weekly.eligible(p.city,p.key).ok && !hasReading(p,report)) missing.push(p.city)
      if(kind==='weekly' && score==null) missing.push(p.city)
      if(score==null && before==null) continue
      if(before?.score===score && before.winner===result.winner) continue
      const key=result.winner??p.key
      const reading=kind==='daily' && report && score!=null?aggregateReports(POSITIONS[key].field,[report],true):null
      const issued=kind==='daily'?issuedTime(history.issued?.[result.stationId]?.[date]):''
      const amount=reading==null?'':key==='temperature'?reading.toFixed(1)+'°F mean':formatAmount(key,reading)
      const event={...p,date:kind==='daily'?date:null,score,
        switched:before?.winner && result.winner && before.winner!==result.winner?before.winner:null,
        context:amount?'Daily report · '+amount+'<br>':'',
        source:issued?'<small>NWS report issued '+issued+'</small>':'',
        delta:(score??0)-(before?.score??0),winner:result.winner,
        observation:formatObservation(result),how:scorer.explain(p.city,result.winner??p.key,start)}
      events.push(event)
      if(score==null) previous.delete(p)
      else previous.set(p,event)
    }
    if(events.length || kind==='daily' || missing.length){
      const totals=new Map()
      for(const {id,score} of previous.values()) totals.set(id,(totals.get(id)??0)+score)
      groups.push({date,kind,events,totals,missing})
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
  if(!dates.length) append(start,weekly,'weekly')
  else if(mondayOf(history.today)>start) append(null,weekly,'settlement')
  return groups
}

// Score math for one change: that day's report, the running total and its source.
export function eventMath({key,winner,context,how,source}){
  const best=key==='flex'&&winner?`Best was ${{rain:'rain',temperature:'temperature'}[winner]??'snow'}: `:''
  return context+best+how+source
}

export function feedView(groups,{future,pair,teams,badge,labels,format}){
  if(future) return '<div class="score-feed"><p>Upcoming matchup · Scoring begins when reports arrive.</p></div>'
  if(!groups.length) return '<div class="score-feed"><p>No starter scores reported for this week.</p></div>'
  const weekly=groups[0].kind==='weekly'
  const note=weekly?'Weekly totals only · Daily scoring history unavailable.':'Daily changes from NWS reports · Select a starter for score math.'
  function row(event,i,j){
    const {city,id,slot,score,delta,winner,switched,observation}=event
    if(!weekly && !delta && !switched && score!=null) return ''
    const flex=winner?' · '+(switched?POSITIONS[switched].label+' → ':'')+POSITIONS[winner].label:''
    const tone=delta<0?'loss':delta>0?'gain':''
    return `<li><button data-change="${i}:${j}">${badge(id)}
      <span class="feed-what"><b>${esc(city)}</b><small>${esc(teams[id])} · ${labels[slot]}${flex}</small>
        <small>${score==null?'Incomplete reports · Points removed':esc(observation)}</small></span>
      <span class="feed-points ${tone}"><b>${!weekly&&delta>0?'+':''}${format(delta)}</b>
        <small>${score==null?'Excluded':weekly?'points':format(score)+' total'}</small></span></button></li>`
  }
  return `<div class="score-feed"><p>${note}</p>${groups.map(({date,kind,events,totals,missing},i)=>{
    const heading=kind==='daily'?`<time datetime="${date}">${dayName(date)}</time>`:weekly?'Week of '+dayName(date,'short'):'Week closed · Incomplete reports excluded'
    const rows=events.map((event,j)=>row(event,i,j)).join('')
    return `<h3>${heading}</h3>
      <div class="feed-score">${pair.map(id=>`<span>${esc(teams[id])} <b>${format(totals.get(id))}</b></span>`).join('')}</div>
      ${rows?`<ol>${rows}</ol>`:'<p>No starter points changed.</p>'}
      ${missing.length?`<p class="feed-missing">${weekly?'Unscored':'Missing reports'} · ${missing.map(esc).join(', ')}</p>`:''}`
  }).join('')}</div>`
}
