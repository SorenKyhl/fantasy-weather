import {esc} from './identity.js'
import {formatAmount} from './scoring/index.js'

// Projection changes: how a matchup's expected or final points moved from the original
// weekly projection. The original is a fixed average of prior years, so reported
// weather is the only thing that moves it. Nothing here is a forecast revision.
// All points are in cents, like the rest of the league.

export const MEANINGFUL=100

// phase: 'upcoming', 'live' or 'final'. expected: {points,value,days}, live weeks only.
// elapsed: days of the week that at least one city has reported.
export function starterChange(p,{phase,expected,elapsed=0}){
  const original=p.projected
  const row=(kind,now,reason)=>({city:p.city.name,original,now,kind,reason,
    delta:kind!=='upcoming' && original!=null && now!=null?now-original:null})
  if(phase==='upcoming') return row('upcoming',null,'Not played yet')
  const flex=p.key==='flex'
  if(phase==='final'){
    if(p.score==null) return row('unscored',null,p.reason||'No final score')
    if(original==null) return row('no-original',p.score,'No original projection')
    const partial=p.status==='live' && p.days<7?` Only ${p.days} of 7 days reported.`:''
    return row('final',p.score,(flex?`Best category: ${p.observation}. The original averaged each past year’s best.`:
      `${p.observation}. Originally ${formatAmount(p.key,p.projectedValue)}.`)+partial)
  }
  if(original==null) return row(p.score==null?'unscored':'no-original',p.score,p.score==null&&p.reason||'No original projection')
  const now=expected.points==null?null:Math.round(expected.points*100)
  if(!expected.days) return row('waiting',now,'No reports yet')
  const late=elapsed-expected.days
  return row('live',now,`${flex?'Best so far: ':''}${p.observation} in ${expected.days} of 7 days. `+
    (flex?'Expected and original both average the best category.':
      `Expected final ${formatAmount(p.key,expected.value)}, originally ${formatAmount(p.key,p.projectedValue)}.`+
      // A weekly mean can land nearer normal than either the days so far or the original.
      (p.key==='temperature' && expected.value<Math.min(p.value,p.projectedValue)?' Warm and cold days offset in the weekly average.':''))+
    (late>0?` ${late} daily report${late===1?'':'s'} not in yet, so ${late===1?'that day keeps':'those days keep'} the original pace.`:''))
}

// Totals cover only starters with both numbers, so a missing report never looks like bad weather.
export function teamChange(rows){
  const compared=rows.filter(r=>r.delta!=null)
  const sum=field=>compared.length?compared.reduce((n,r)=>n+r[field],0):null
  return {original:sum('original'),now:sum('now'),delta:sum('delta'),compared,left:rows.filter(r=>r.delta==null)}
}

const direction=delta=>Math.abs(delta)<MEANINGFUL?'flat':delta>0?'up':'down'

// Only for weeks that have started: phase is 'live' or 'final'.
export function projectionPanel({names,sides,phase,format,open=false}){
  const signed=n=>(n>0?'+':n<0?'−':'')+format(Math.abs(n))
  function change(delta){
    const way=direction(delta)
    const words=delta===0?'No change':`${way==='flat'?'Little change, ':''}${delta>0?'up':'down'} ${format(Math.abs(delta))} points`
    return `<b class="delta ${way}"><span aria-hidden="true">${{up:'▲ ',down:'▼ ',flat:''}[way]}${signed(delta)}</span><span class="sr">${words}</span></b>`
  }
  const label=phase==='final'?'Final':'Expected'
  const path=(original,now)=>`<small>Original ${format(original)} → <span class="nowrap">${label} ${format(now)}</span></small>`
  const teams=sides.map(teamChange)
  const heading=team=>team.delta==null?'<span>Nothing to compare</span>':change(team.delta)+path(team.original,team.now)
    +(team.left.length?`<small>${team.compared.length} of ${team.compared.length+team.left.length} starters compared</small>`:'')
  // Who leads and by how much. Any starter left out would skew it, so it needs all of them.
  function lead(field){
    const [a,b]=sides.map(rows=>rows.reduce((n,r)=>n+r[field],0))
    return a===b?'Tied':`${esc(names[a>b?0:1])} by ${format(Math.abs(a-b))}`
  }
  const left=sides.flat().filter(r=>r.delta==null).length
  const edge=!sides.every(rows=>rows.length)?'':left?`Matchup lead not compared: ${left} starter${left===1?' is':'s are'} missing a score or projection`:
    `<span>Original lead: <b>${lead('original')}</b> →</span> <span>${label}: <b>${lead('now')}</b></span>`
  const cities=rows=>rows.map(r=>r.city).join(', ')
  function column(team,i){
    const moved=team.compared.filter(r=>direction(r.delta)!=='flat').sort((a,b)=>Math.abs(b.delta)-Math.abs(a.delta))
    const steady=team.compared.filter(r=>direction(r.delta)==='flat'&&r.kind!=='waiting')
    const waiting=team.compared.filter(r=>r.kind==='waiting')
    return `<div><h4>${esc(names[i])}</h4>
      ${moved.length?`<ul role="list">${moved.map(r=>`<li><div><b>${r.city}</b> <small>${r.slot}</small></div>${change(r.delta)}
        ${path(r.original,r.now)}<p>${r.reason}</p></li>`).join('')}</ul>`:'<p>No starter has moved by 1 point or more.</p>'}
      ${steady.length?`<p>Within 1 point of original: ${cities(steady)}.</p>`:''}
      ${waiting.length?`<p>No reports yet, original kept: ${cities(waiting)}.</p>`:''}
      ${team.left.map(r=>`<p>Left out of the comparison: ${r.city}${r.original==null?'':`, originally ${format(r.original)}`}${r.now==null?'':`, ${phase==='final'?'scored':'now at'} ${format(r.now)}`}. ${r.reason}.</p>`).join('')}</div>`
  }
  const basis='Original projections average each city’s score for the same week in the three prior years. '
  // The collapsed row: each team's change in scoreboard order, or that there is none.
  const compared=teams.flatMap(team=>team.compared)
  const moved=compared.some(r=>direction(r.delta)!=='flat')
  const status=!compared.length?'Nothing to compare':
    teams.some(team=>team.delta!=null && direction(team.delta)!=='flat')?teams.map((team,i)=>
      `<span><span class="sr">${esc(names[i])}: </span>${team.delta==null?'<span aria-hidden="true">—</span><span class="sr">nothing to compare</span>':change(team.delta)}</span>`).join(''):
    moved?'Starters moved':'No change'
  const intro={
    live:basis+'Expected points combine weather reported so far with those years’ weather for the days left, at an even daily pace. This is not a weather forecast. Only new reports move it. Temperature scores the weekly average, so expected points can end below points so far.',
    final:basis+'Final points come from reported weather.'
  }[phase]
  return `<details class="changes" ${open?'open':''}><summary><strong>Projection changes</strong>
      <span class="change-sum">${status}</span></summary>
    <div class="change-teams">${teams.map((team,i)=>`<span><span class="sr">${esc(names[i])}: </span>${heading(team)}</span>`).join('')}</div>
    ${edge?`<p class="change-edge">${edge}</p>`:''}
    <p>${intro}</p><div class="change-columns">${teams.map(column).join('')}</div></details>`
}
