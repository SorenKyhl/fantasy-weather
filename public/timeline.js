// The Timeline view on Matchups: a cumulative score chart, a daily table and the
// reports behind the selected day. The scores come from scoring/timeline.js.
import {esc} from './identity.js'
import {formatShort} from './scoring/index.js'
import {dailyTimeline} from './scoring/timeline.js'

const views=['Lineups','Timeline']
const part=(date,options)=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{...options,timeZone:'UTC'})
const weekday=date=>part(date,{weekday:'short'})
const longDay=date=>part(date,{weekday:'long',month:'short',day:'numeric'})
const shape=side=>`<i class="tl-dot side-${side}"></i>`

// Round steps for the score axis, in cents. Always includes zero.
export function scale(values){
  const low=Math.min(0,...values), high=Math.max(0,...values), span=Math.max(100,high-low)
  const size=10**Math.floor(Math.log10(span/4))
  const step=[1,2,5,10].map(n=>n*size).find(n=>n>=span/4)
  const from=Math.floor(low/step), to=Math.max(from+1,Math.ceil(high/step))
  return Array.from({length:to-from+1},(_,i)=>(from+i)*step)
}

// Flat between reports, because the score only moves when a report arrives. A day
// without reports breaks the line.
export function stepPath(points){
  let path='', previous=null
  for(const point of points){
    if(point) path+=previous?`H${point.x}V${point.y}`:`M${point.x} ${point.y}`
    previous=point
  }
  return path
}

function reportText({key,winner,day,missing,counts}){
  if(!counts) return 'Not scored this week'
  const kind=winner??key
  if(!day) return 'No report'
  if(missing.includes(kind)) return 'Report incomplete'
  if(kind==='temperature') return `High ${day.high}°F · Low ${day.low}°F`
  if(kind==='rain') return formatShort('rain',day.precip)+' rain'
  if(kind==='flex') return 'Report incomplete'
  return formatShort('snow',day.snow)+' snow'
}
const kinds={rain:'rain',snow:'snow',snowBelt:'snow',sunBelt:'snow',temperature:'temperature'}

const empty={
  upcoming:['Not played yet','Daily scores appear here once this week’s reports come in. Projections aren’t shown as scores.'],
  weekly:['Weekly totals only','NOAA’s archive gives the app one total per city for this week, so there are no daily scores to show. The final score above is unchanged.'],
  unscored:['No daily scores','There are no usable daily reports for these starters.'],
}

export function matchupTimeline({teams,format,labels,history,config}){
  let view=views[0], chosen=null
  const signed=n=>n==null?'—':(n>0?'+':n<0?'−':'')+format(Math.abs(n))
  const lead=d=>d.totals.some(t=>t==null)?'—':d.leader==null?'Tied':`${esc(teams[d.pair[d.leader]])} by ${format(Math.abs(d.totals[0]-d.totals[1]))}`
  const statusText=d=>({upcoming:'Upcoming',none:'No reports',complete:`All ${d.expected} scoring starters`,partial:`Incomplete · ${d.reported} of ${d.expected} scoring starters`})[d.status]

  function chart(days,pair,selected){
    const ticks=scale(days.flatMap(d=>d.totals).filter(t=>t!=null))
    const low=ticks[0], high=ticks.at(-1)
    const y=value=>Math.round((high-value)/(high-low)*10000)/100
    const line=side=>stepPath(days.map((d,i)=>d.totals[side]==null?null:{x:i*100+50,y:y(d.totals[side])}))
    const column=(d,i)=>{
      const close=d.totals.every(Number.isFinite) && Math.abs(y(d.totals[0])-y(d.totals[1]))<8
      const name=`${longDay(d.date)}. ${d.totals.some(t=>t!=null)?pair.map((id,side)=>`${esc(teams[id])} ${format(d.totals[side])}`).join(', ')+'. ':''}${statusText(d)}${d.leadChange?'. Lead change':''}`
      return `<button data-day="${i}" class="${d.status}" aria-pressed="${i===selected}" aria-label="${name}" ${d.status==='upcoming'?'disabled':''}>
        <span class="tl-plot${close?' tl-close':''}">${[0,1].map(side=>d.totals[side]==null?'':`<i class="tl-dot side-${side}" style="top:${y(d.totals[side])}%"></i>`).join('')}</span>
        <span class="tl-day">${weekday(d.date)}<small>${Number(d.date.slice(8))}</small></span><span class="tl-swap">${d.leadChange?'⇄':''}</span>
        ${d.totals.some(t=>t!=null)?`<span class="tl-tip">${pair.map((id,side)=>`<span>${shape(side)}<b>${format(d.totals[side])}</b> ${esc(teams[id])}</span>`).join('')}</span>`:''}</button>`
    }
    return `<div class="tl-chart" role="group" aria-label="Cumulative score by day. Select a day for its reports.">
      <div class="tl-scale" aria-hidden="true">${ticks.map(t=>`<span style="top:${y(t)}%">${format(t).replace(/\.00$/,'')}</span>`).join('')}</div>
      <svg aria-hidden="true" viewBox="0 0 700 100" preserveAspectRatio="none">${ticks.map(t=>`<path class="tl-grid" d="M0 ${y(t)}H700"/>`).join('')}${[1,0].map(side=>`<path class="tl-line side-${side}" d="${line(side)}"/>`).join('')}</svg>
      <div class="tl-days">${days.map(column).join('')}</div>
    </div>`
  }

  function table(days,pair,settlement){
    const final=settlement && {pair,totals:settlement,leader:settlement[0]===settlement[1]?null:settlement[0]>settlement[1]?0:1}
    return `<div class="tl-scroll"><table><caption>Score after each day</caption>
      <thead><tr><th scope="col">Day</th>${pair.map((id,side)=>`<th scope="col">${shape(side)}${esc(teams[id])}</th>`).join('')}<th scope="col">Lead</th></tr></thead>
      <tbody>${days.map(d=>`<tr><th scope="row">${weekday(d.date)} ${Number(d.date.slice(8))}<small>${statusText(d)}</small></th>${d.totals.map(t=>`<td>${format(t)}</td>`).join('')}<td>${lead(d)}${d.leadChange?'<small class="tl-changed">Lead change</small>':''}</td></tr>`).join('')}</tbody>
      ${final?`<tfoot><tr><th scope="row">Scoreboard<small>Weekly settlement</small></th>${settlement.map(t=>`<td>${format(t)}</td>`).join('')}<td>${lead(final)}</td></tr></tfoot>`:''}</table></div>${final?'<p>Weekly scoring excludes readings that fall short of the minimum report count. The scoreboard includes this adjustment. Lead changes compare daily reports only.</p>':''}`
  }

  function detail(day,pair){
    const flexNote=p=>p.key==='flex'&&p.winner?` · scoring ${kinds[p.winner]}`:''
    return `<h3 class="tl-heading">${longDay(day.date)}<small>${statusText(day)}</small></h3>
      <div class="tl-detail">${pair.map((id,side)=>`<table><caption>${shape(side)}${esc(teams[id])}</caption>
        <thead><tr><th scope="col">City</th><th scope="col">Change</th><th scope="col">To date</th></tr></thead>
        <tbody>${day.teams[side].map((p,i)=>`<tr><th scope="row">${p.city}<small>${labels()[i]}${flexNote(p)}</small><small>${reportText(p)}</small></th><td>${signed(p.change)}</td><td>${format(p.points)}</td></tr>`).join('')}</tbody></table>`).join('')}</div>`
  }

  function html({week,weekStart,future,pair,lineups,scores}){
    const starters=lineups.map(lineup=>lineup.slice(0,-1).map(p=>({city:p.city.name,key:p.key})))
    const result=future?{state:'upcoming'}:dailyTimeline({history,config:config(),weekStart,lineups:starters,scores})
    if(result.state!=='daily'){
      const [title,text]=empty[result.state]
      return `<div class="timeline tl-empty"><h3>${title}</h3><p>${text}</p></div>`
    }
    const {changes}=result, days=result.days.map(d=>({...d,pair}))
    const latest=days.findLastIndex(d=>d.totals.some(t=>t!=null))
    const selected=chosen?.week===week&&days[chosen.day]&&days[chosen.day].status!=='upcoming'?chosen.day:latest
    const gaps=days.some(d=>d.status==='partial')
    const out=days[latest].teams.flat().filter(p=>!p.counts).length
    const active=days[selected]
    return `<div class="timeline" role="region" aria-label="Matchup timeline">
      <div class="tl-summary"><strong>Cumulative points</strong><b>${changes.length} lead ${changes.length===1?'change':'changes'}</b><span>${changes.length?changes.map(i=>`${weekday(days[i].date)}: ${esc(teams[pair[days[i].leader]])}`).join(' · '):'Compared after each day’s reports'}</span></div>
      <div class="tl-legend">${pair.map((id,side)=>`<span>${shape(side)}${esc(teams[id])}</span>`).join('')}${gaps?'<span><i class="tl-dot tl-open"></i>Incomplete day</span>':''}${changes.length?'<span><b>⇄</b> Lead change</span>':''}</div>
      ${chart(days,pair,selected)}
      <details class="tl-reports"${chosen?.week===week?' open':''}>
        <summary><span>${weekday(active.date)} ${Number(active.date.slice(8))} · ${active.totals.map(format).join(' – ')}</span> · Starter reports</summary>
        ${detail(active,pair)}
      </details>
      <p>Select a day for starter reports. Lines hold the last score between observations. Temperature averages and flex changes can lower scores.${out?` ${out} ineligible ${out===1?'starter':'starters'} excluded.`:''}</p>
      ${table(days,pair,result.settlement)}
    </div>`
  }

  return {
    open:()=>view==='Timeline',
    tabs:()=>`<div class="tl-tabs" role="group" aria-label="Matchup view">${views.map(v=>`<button data-view="${v}" aria-pressed="${v===view}">${v}</button>`).join('')}</div>`,
    html,
    view:()=>({view,chosen}),
    restore(saved){
      view=views.includes(saved?.view)?saved.view:views[0]
      chosen=saved?.chosen??null
    },
    // Returns the selector to focus after redrawing, or null when the click isn't ours.
    act(data,week){
      if(views.includes(data.view)){view=data.view;return `[data-view="${view}"]`}
      if(data.day!==undefined){chosen={week,day:Number(data.day)};return `[data-day="${chosen.day}"]`}
      return null
    },
  }
}
