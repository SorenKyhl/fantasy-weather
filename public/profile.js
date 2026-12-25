import {catalog,badgeFor} from './cities.js'
import {current,dates,inProgress,note,categories,explain,formatShort} from './scoring/replay.js'

export const categoryName={rain:'rain',snow:'snow',snowBelt:'snow',sunBelt:'snow',temperature:'temp'}
const PROJECTION='Projection averages this week’s points in the three prior years. It is not a weather forecast.'

// How one week's points came about. Weeks not played yet describe the projection.
export function scoreMath(p,week){
  if(week>current) return p.reason && p.projected==null?p.reason:'Not played yet. '+PROJECTION
  const key=p.winner??p.key
  const best=p.key==='flex'&&p.winner?`Best was ${{rain:'rain',temperature:'temperature'}[key]??'snow'}: `:''
  return best+explain(p.city.name,key,week)
}

export function weekState(p,week){
  if(week>current) return 'Upcoming'
  return {live:'Live',preliminary:'Preliminary',pending:'Awaiting reports'}[p.status]??(week===current&&inProgress?'Live':'Final')
}

// The contents of a city profile. Pure rendering: demo.js owns state and actions.
//
//   stats(index,pos)   season and weekly results at one position
//   spot(index,week)   {owner,slot,key} in that week's lineups, or null
//   status(index)      ownership for the next editable lineup
//   offer(index)       Add / Claim / Pending button, empty when a team owns the city
//   slots.watch(index) HTML for the watchlist control beside the city actions
//   slots.forecast(index,week) HTML for a forecast card above the position details
export function cityProfile({art,badge,teams,format,colors,options,lineupKeys,stats,spot,status,offer,slots={}}){
  const label=key=>categories().find(c=>c.key===key)?.label??key
  const button=(action,text,attrs='')=>`<button data-action="${action}" ${attrs}>${text}</button>`

  const bar=(action,text)=>`<div class="profile-bar">${button(action,'‹ '+text,`class="back" aria-label="Back to ${text}"`)}</div>`

  function ownership(index){
    const now=spot(index,current), next=spot(index,current+1)
    const change=now?.owner===next?.owner?'':
      next?`Joins from Week ${current+1}`:`${teams[now.owner]} through Week ${current}`
    return `<div class="profile-owner">${next?badge(next.owner):''}<div><small>${next?'Rostered by':'Availability'}</small><b>${status(index)}</b>${change?`<small>${change}</small>`:''}</div></div>`
  }
  function actions(index,shown){
    const next=spot(index,current+1)
    if(!next) return offer(index)
    if(next.owner===0) return button('manage','Manage lineup')
    // Skip the link when that team's matchup is already the page underneath.
    return shown?.includes(next.owner)?'':`<button class="secondary" data-focus="${next.owner}">View ${teams[next.owner]}’s matchup</button>`
  }

  function weekCard(index,week,p,projAmount){
    const held=spot(index,week), future=week>current
    const [short,color]=held?badgeFor(held.slot):[]
    const viewed=held && held.key!==p.key?` · viewed as ${label(p.key)}`:''
    return `<section class="profile-week" aria-label="Week ${week}">
      <header><b>Week ${week} <small>${dates[week-1].slice(5)} · ${weekState(p,week)}</small></b>
        <span>${held?`<em style="--c:${colors[color]}">${short}</em>${teams[held.owner]} · ${held.slot}${viewed}`:'Not in a lineup'}</span></header>
      <div class="profile-points">
        ${future?'':`<div><small>${label(p.key)} points</small><b>${format(p.score)}</b><small>${p.reading}</small></div>`}
        <div class="projected"><small>Historical projection</small><b>${format(p.projected)}</b><small>${projAmount}</small></div>
      </div></section>`
  }

  // Each lineup position side by side, so a different fit is one tap away.
  function positions(index,week,pos){
    const keys=[...new Set(lineupKeys())]
    return `<div class="profile-positions" role="group" aria-label="Lineup positions">${keys.map(key=>{
      const at=options().indexOf(key), p=stats(index,at).weeks[week-1]
      return `<button data-position="${key}" aria-pressed="${at===pos}"><small>${label(key)}</small><b>${format(p.projected)}</b></button>`
    }).join('')}</div>
    <div class="pills"><select aria-label="Position" name="position">${options().map((key,i)=>`<option value="${key}" ${i===pos?'selected':''}>${label(key)}</option>`).join('')}</select><small>${categories().find(c=>c.key===options()[pos]).describe}</small></div>`
  }

  function season(index,pos,s){
    const rank=s.points==null?'—':'#'+(catalog.filter((_,k)=>stats(k,pos).points>s.points).length+1)
    return `<div class="metrics">${[['Rank',rank],['Season',format(s.points)+'<small>'+s.amount+'</small>'],['Avg',format(s.avg)]].map(([name,n])=>`<div><small>${name}</small><b>${n}</b></div>`).join('')}</div>`
  }

  function chart(weeks,week){
    const peak=Math.max(1,...weeks.flatMap((w,j)=>[j<current?Math.abs(w.score):0,Math.abs(w.projected)]))
    // Quantity printed under each bar pair: observed first, then projected.
    const observed=(w,j)=>j>=current||w.value==null?'—':formatShort(w.winner??w.key,w.value,{signed:w.signed})+(w.key==='flex'?`<em>${categoryName[w.winner]}</em>`:'')
    const expected=w=>w.key==='flex'?'':w.projectedValue==null?'—':formatShort(w.key,w.projectedValue)
    return `<h3>Weekly points <small>Actual · Red = loss · <span>Projected</span></small></h3>
    <div class="bars">${weeks.map((w,j)=>`<div ${j+1===week?'class="on"':''}><div><i style="background:${w.score<0?'#ff8292':'var(--mint)'};height:${j>=current?0:85*Math.abs(w.score)/peak}px"></i><i style="height:${85*Math.abs(w.projected)/peak}px"></i></div>W${j+1}<b>${observed(w,j)}</b><span>${expected(w)}</span></div>`).join('')}</div>`
  }

  function log(weeks,week){
    return `<h3>Game log <small>${inProgress?'Week '+current+' live':'Week '+current+' complete'}</small></h3>
    <div class="log"><small>Start</small><small>Observation</small><small>Pts</small><small>Proj</small></div>
    ${weeks.map((w,j)=>`<details class="log-week${j+1===week?' on':''}"><summary class="log"><b>${dates[j].slice(5)}</b><div>${j<current||w.reason?w.reading:w.projReading}</div><b>${j<current?format(w.score):'—'}</b><span>${format(w.projected)}</span></summary><p>${scoreMath(w,j+1)}</p></details>`).join('')}`
  }

  return {
    html({index,pos,week,back,shown,message}){
      const city=catalog[index], s=stats(index,pos)
      return `${bar('leave-profile',back)}<div class="pool profile">
        <div class="bio">${art(city.art)}<div><h2 id="profile-name" tabindex="-1">${city.name}, ${city.state}</h2><small>${city.region}</small></div></div>
        ${message?`<p role="status">${message}</p>`:''}
        <div class="profile-roster">${ownership(index)}<div class="profile-actions">${actions(index,shown)}<div class="profile-slot" data-slot="watch">${slots.watch?.(index)??''}</div></div></div>
        ${weekCard(index,week,s.weeks[week-1],s.weeks[week-1].projectedObservation??'')}
        <div class="profile-slot" data-slot="forecast">${slots.forecast?.(index,week)??''}</div>
        <h3>Position <small>Week ${week} historical projections</small></h3>
        ${positions(index,week,pos)}
        ${season(index,pos,s)}
        ${chart(s.weeks,week)}
        ${log(s.weeks,week)}
        <p class="profile-note">${note} Projections are not weather forecasts. Moves last until reload.</p></div>`
    },
    // The same drawer while choosing who to drop.
    transaction:(index,picker)=>`${bar('close',catalog[index].name)}<div class="pool profile">${picker}</div>`
  }
}
