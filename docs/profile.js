import {catalog} from './cities.js'
import {esc} from './identity.js'
import {formatAmount} from './scoring/index.js'
import {current,dates,inProgress,categories,explain} from './scoring/replay.js'

export const categoryName={rain:'rain',snow:'snow',snowBelt:'snow',sunBelt:'snow',temperature:'temp'}
const PROJECTION='Projections average this week’s points in every earlier year on record. They are not weather forecasts.'

const shortDay=date=>new Date(date).toLocaleDateString('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})

// The years behind one projection: a short summary, with every year behind a tap.
export function pastYears(p){
  const prior=p.prior??[]
  if(!prior.length) return ''
  const points=prior.map(r=>r.points), count=`${prior.length} past year${prior.length===1?'':'s'}`
  const range=prior.length>1?`, which ranged from ${Math.min(...points).toFixed(2)} to ${Math.max(...points).toFixed(2)}`:''
  return `<div class="past"><p>Projected ${(p.projected/100).toFixed(2)}: the average of ${count}${range}.</p>
    <details class="past-years"><summary>Show ${prior.length===1?'that year':`all ${prior.length} years`}</summary>
    <ul>${prior.map(r=>`<li><span>Week of ${shortDay(r.weekStart)}<small>${formatAmount(r.winner??p.key,r.value,{signed:r.signed})}</small></span><b>${r.points.toFixed(2)}</b></li>`).join('')}</ul></details></div>`
}

// How one week's points came about. Weeks not played yet describe the projection.
export function scoreMath(p,week){
  if(week>current) return p.reason && p.projected==null?p.reason:'Not played yet. '+PROJECTION
  const key=p.winner??p.key
  const best=p.key==='flex'&&p.winner?`Best was ${{rain:'rain',temperature:'temperature'}[key]??'snow'}: `:''
  return best+explain(p.city.name,key,week)
}

// How finished weeks compare with their projections, in one sentence.
export function versusProjection({weeks,wins,margin},format){
  if(!weeks) return ''
  const gap=margin?`, averaging ${format(Math.abs(margin))} points ${margin>0?'above':'below'} it`:''
  return `Beat its projection in ${wins} of ${weeks} ${weeks===1?'week':'weeks'}${gap}.`
}

// Season points include the live week, so say why the average differs.
export const averageNote=inProgress?`Avg leaves out live Week ${current}.`:''

// The contents of a city profile, laid out like a player card: who has the city,
// how it rates at each position, then every week at the chosen position. Each
// number appears once. Pure rendering: demo.js owns state and actions.
//
//   stats(index,pos)   season and weekly results at one position
//   spot(index,week)   {owner,slot} in that week's lineups, or null
//   status(index)      ownership for the next editable lineup
//   offer(index)       Add / Claim / Pending button, empty when a team owns the city
//   nextWeek           the week whose projection matters now
//   slots.now(index)   HTML for what is falling at the station right now
//   slots.watch(index) HTML for the watchlist control beside the city actions
//   slots.forecast(index,week) HTML for a forecast card above the position table
export function cityProfile({art,badge,teams,format,options,lineupKeys,stats,spot,status,offer,nextWeek,slots={}}){
  const category=key=>categories().find(c=>c.key===key)
  const button=(action,text,attrs='')=>`<button data-action="${action}" ${attrs}>${text}</button>`
  const bar=(action,text)=>`<div class="profile-bar">${button(action,'‹ '+text,`class="back" aria-label="Back to ${text}"`)}</div>`

  function ownership(index){
    const now=spot(index,current), next=spot(index,current+1)
    const change=now?.owner===next?.owner?'':
      next?`Joins from Week ${current+1}`:`${esc(teams[now.owner])} through Week ${current}`
    const detail=[next?.slot,change].filter(Boolean).join(' · ')
    return `<div class="profile-owner">${next?badge(next.owner):''}<div><b>${status(index)}</b>${detail?`<small>${detail}</small>`:''}</div></div>`
  }
  function actions(index,shown){
    const next=spot(index,current+1)
    if(!next) return offer(index)
    if(next.owner===0) return button('manage','Manage lineup')
    // Skip the link when that team's matchup is already the page underneath.
    return shown?.includes(next.owner)?'':`<button class="secondary" data-focus="${next.owner}">View ${esc(teams[next.owner])}’s matchup</button>`
  }

  // Performance and projection at every lineup position. Choosing a row sets the
  // weeks below. `from`, the category the city was opened with, stays listed even
  // when no lineup uses it.
  function positions(index,pos,from){
    const keys=[...new Set([...lineupKeys(),from,options()[pos]])].filter(key=>options().includes(key))
    return `<div class="profile-table" role="group" aria-label="Position">
      <div class="fit headings"><small>Position</small><small>Rank</small><small>Season</small><small>Avg</small><small>W${nextWeek} proj</small></div>
      ${keys.map(key=>{
        const at=options().indexOf(key), s=stats(index,at), name=category(key).label
        const rank=s.points==null?'—':'#'+(catalog.filter((_,k)=>stats(k,at).points>s.points).length+1)
        const proj=format(s.weeks[nextWeek-1].projected)
        return `<button class="fit" data-position="${key}" aria-pressed="${at===pos}" aria-label="${name}: rank ${rank}, ${format(s.points)} season points, ${format(s.avg)} average, ${proj} projected for Week ${nextWeek}"><b>${name}</b><span>${rank}</span><span>${format(s.points)}</span><span>${format(s.avg)}</span><span class="proj">${proj}</span></button>`
      }).join('')}</div>`
  }

  function weekly(s,pos,week){
    const {label,describe}=category(options()[pos])
    const heading=`<h3>${label} by week</h3>`
    const scored=s.weeks.some(w=>w.score!=null||w.projected!=null)
    if(!scored) return `${heading}<p>${s.weeks[0].reason??'No reports at this position.'}</p>`
    const peak=Math.max(1,...s.weeks.flatMap((w,j)=>[j<current?Math.abs(w.score??0):0,Math.abs(w.projected??0)]))
    const width=n=>(100*Math.abs(n)/peak).toFixed(1)+'%'
    function row(w,j){
      const played=j<current, on=j+1===week?' on':''
      const track=`<div class="track" aria-hidden="true">${played&&w.score?`<i class="${w.score<0?'loss':''}" style="width:${width(w.score)}"></i>`:''}${w.projected==null?'':`<em style="left:${width(w.projected)}"></em>`}</div>`
      const cells=`<b>W${j+1}<small>${dates[j].slice(5).replace('-','/')}</small></b><div>${played||w.reason?w.reading:w.projReading}${track}</div><b>${played?format(w.score):'—'}</b><span class="proj">${format(w.projected)}</span>`
      return `<details class="log-week${played?'':' upcoming'}${on}" ${on?'open':''}><summary class="log">${cells}</summary><p>${scoreMath(w,j+1)}</p>${pastYears(w)}</details>`
    }
    const total=s.points==null?'':`${s.amount} this season. `
    return `${heading}<p class="profile-summary">${total}${versusProjection(s.versus,format)}<small>${describe.replace(/\.$/,'')}. ${averageNote}</small></p>
      <div class="log headings"><small>Week</small><small class="key"><i></i>Points<em></em>Projection</small><small>Pts</small><small>Proj</small></div>
      ${s.weeks.map(row).join('')}`
  }

  return {
    html({index,pos,from,week,back,shown,message}){
      const city=catalog[index]
      return `${bar('leave-profile',back)}<div class="pool profile">
        <div class="bio">${art(city.art)}<div><h2 id="profile-name" tabindex="-1">${city.name}, ${city.state}</h2><small>${city.region}</small></div></div>
        ${message?`<p role="status">${message}</p>`:''}
        <div class="profile-roster">${ownership(index)}<div class="profile-actions">${actions(index,shown)}<div class="profile-slot" data-slot="watch">${slots.watch?.(index)??''}</div></div></div>
        ${slots.now?.(index)??''}
        <div class="profile-slot" data-slot="forecast">${slots.forecast?.(index,week)??''}</div>
        ${positions(index,pos,from)}
        ${weekly(stats(index,pos),pos,week)}
        <p class="profile-note">Moves last until reload.</p></div>`
    },
    // The same drawer while choosing who to drop.
    transaction:(index,picker)=>`${bar('close',catalog[index].name)}<div class="pool profile">${picker}</div>`
  }
}
