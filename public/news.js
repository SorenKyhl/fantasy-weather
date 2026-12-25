// Weather > News. Every story is computed from the weekly archive and NWS daily
// reports: what a city recorded, how that compares with its own past, and which
// cities the league's historical projections favor next. There are no forecasts here.
import {createScorer,formatAmount} from './scoring/index.js'
import {history,replay,eligible,rules,categories,dates,current,replaying} from './scoring/replay.js'

const DAY=86400000
// Weather facts ignore league settings, so changing the scoring never changes the news.
const facts=createScorer(history,{snowEligibility:'all'})
const {fromSeason,toSeason,windowWeeks}=facts.config.baseline
const season=y=>`${y-1}–${String(y).slice(2)}`

// least: smallest amount worth a story. field: matching value in a daily report.
const KINDS={
  rain:{least:.5,daily:d=>d.precip,noun:'precipitation'},
  snow:{least:.5,daily:d=>d.snow,noun:'snow'},
  temperature:{least:5,daily:d=>d.high==null||d.low==null?null:(d.high+d.low)/2}
}
const RARE=.1 // at most this share of baseline weeks were as big
const PER_WEEK=4, PER_POSITION=2

const addDays=(date,n)=>new Date(Date.parse(date)+n*DAY).toISOString().slice(0,10)
const day=(date,year=true)=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{month:'short',day:'numeric',...(year&&{year:'numeric'}),timeZone:'UTC'})
const span=(from,to)=>from===to?day(from):day(from,from.slice(0,4)!==to.slice(0,4))+' – '+day(to)
const inches=n=>n.toFixed(2)+' in'
const list=items=>items.length<2?items.join(''):items.slice(0,-1).join(', ')+' and '+items.at(-1)

// The league position that scores this kind of weather for a city.
export function positionFor(city,kind){
  if(kind!=='snow' || rules().snowSlots!=='split') return kind
  return ['snowBelt','sunBelt'].find(key=>eligible(city,key).ok)??'sunBelt'
}

// Days behind an NWS week, counted for this measurement only.
function reports(stationId,kind,week){
  const end=addDays(dates[week-1],6)
  return Object.entries(history.daily?.[stationId]??{})
    .filter(([date])=>date>=dates[week-1]&&date<=end)
    .map(([date,values])=>({date,value:KINDS[kind].daily(values)}))
    .filter(d=>d.value!=null).sort((a,b)=>a.date.localeCompare(b.date))
}

function observed(index,city,kind,week){
  const r=facts.score(city.name,kind,dates[week-1])
  if(r.points==null || r.value<KINDS[kind].least) return null
  const share=r.atLeast/r.baselineWeeks
  if(share>RARE) return null
  const days=r.status==='final'?[]:reports(r.stationId,kind,week)
  if(r.status!=='final' && !days.length) return null
  const last=days.at(-1)?.date
  // Every station is west of UTC, so a report issued on its own UTC date went out
  // before the local day was over.
  const early=days.filter(({date})=>history.issued?.[r.stationId]?.[date]?.slice(0,8)===date.replaceAll('-',''))
  const complete=r.status!=='live' || days.length===7&&!early.length
  const temperature=kind==='temperature'
  const direction=r.signed<0?'below':'above'
  const amount=temperature?`${Math.abs(r.signed).toFixed(1)}°F`:kind==='snow'?`${r.observed.toFixed(1)} in`:inches(r.observed)
  const verb=complete?'for the week':'so far'
  const headline=temperature
    ?`${city.name} averaged ${amount} ${direction} normal ${verb}`
    :`${city.name} recorded ${amount} of ${KINDS[kind].noun} ${verb}`
  const comparison=[]
  const count=r.atLeast?`Only ${r.atLeast} of ${r.baselineWeeks}`:`None of ${r.baselineWeeks}`
  if(temperature){
    comparison.push(`Mean ${r.observed.toFixed(1)}°F against a normal of ${r.normal.toFixed(1)}°F for this time of year.`)
    // A few days swing further than a whole week, so they aren't ranked against whole weeks.
    comparison.push(complete?`${count} baseline weeks ${r.atLeast===1?'was':'were'} at least this far from normal.`:'A partial week can still move back toward normal.')
  }else{
    comparison.push(`A typical full week has ${kind==='snow'?r.normal.toFixed(1)+' in':inches(r.normal)} (median).`)
    comparison.push(`${count} baseline weeks had this much or more.`)
    const peak=days.reduce((a,b)=>b.value>a.value?b:a,{value:0})
    if(peak.value) comparison.push(`Biggest day: ${kind==='snow'?peak.value.toFixed(1)+' in':inches(peak.value)} on ${day(peak.date,false)}.`)
  }
  const from=r.status==='final'?r.weekStart:days[0].date
  const to=r.status==='final'?addDays(r.weekStart,6):last
  const source=r.status==='final'?'NOAA GHCN-Daily':`NWS daily reports, preliminary · ${days.length} of 7 days`
    +(early.length?` · ${list(early.map(d=>day(d.date,false)))} report${early.length>1?'s':''} issued before the day ended`:'')
  const key=positionFor(city.name,kind)
  const league=replay(city.name,key,week)
  return {type:'observed',replay:replaying,index,city,kind,key,week,status:r.status,complete,share,
    value:r.value,signed:r.signed,atLeast:r.atLeast,baselineWeeks:r.baselineWeeks,
    from,to,source,headline,comparison,points:league.points,reason:league.reason}
}

// Precipitation includes melted snow, so unusual snow already covers the same storm.
const oneStorm=stories=>stories.some(s=>s.kind==='snow')?stories.filter(s=>s.kind!=='rain'):stories

// Unusual weeks already on record, one story per city per week, rarest first.
// Only the two latest league weeks count, and never one that hasn't been played.
export function cityStories(catalog){
  return [current,current-1].flatMap(week=>catalog
    .map((city,index)=>oneStorm(Object.keys(KINDS).map(kind=>observed(index,city,kind,week)).filter(Boolean))
      .sort((a,b)=>a.share-b.share||(b.points??0)-(a.points??0))[0])
    .filter(Boolean)
    .sort((a,b)=>a.share-b.share||(b.points??0)-(a.points??0)||a.index-b.index)
    .slice(0,PER_WEEK))
}

// Cities you could start next week that project above your weakest starter at a position.
// team: next week's lineup, bench last. status(index) -> {label,available}
export function opportunities(catalog,team,status){
  const week=current+1, bench=team.at(-1).index
  const candidates=catalog.map((city,index)=>({city,index,...status(index)}))
    .filter(c=>c.available||c.index===bench)
  const keys=[...new Set(team.slice(0,-1).map(p=>p.key))].filter(key=>key!=='flex')
  const found=keys.flatMap(key=>{
    const weakest=team.slice(0,-1).filter(p=>p.key===key&&p.projected!=null).sort((a,b)=>a.projected-b.projected)[0]
    if(!weakest) return []
    return candidates.flatMap(({city,index,label})=>{
      if(!eligible(city.name,key).ok) return []
      const {projected,prior}=replay(city.name,key,week)
      const gain=projected==null?0:Math.round(projected*100)-weakest.projected
      // One earlier year is an anecdote, not an average.
      if(gain<=0 || prior.length<2) return []
      return [{type:'projected',replay:replaying,index,city,key,week,label,bench:index===bench,
        projected,gain:gain/100,starter:weakest.city.name,starterProjected:weakest.projected/100,
        from:dates[week-1],to:addDays(dates[week-1],6),prior}]
    })
  }).sort((a,b)=>b.gain-a.gain||a.index-b.index)
  // One story per city, and no position crowds out the rest.
  const cities=found.filter((s,i)=>found.findIndex(o=>o.index===s.index)===i)
  return cities.filter((s,i)=>cities.slice(0,i).filter(o=>o.key===s.key).length<PER_POSITION)
}

export function newsPage({catalog,art,team,status,positionOf}){
  const label=key=>categories().find(c=>c.key===key).label
  const badge=s=>{
    const [kind,text]=s.type==='projected'?['projected','Projected']
      :['observed',s.status==='final'?'Observed':s.complete?'Observed · Preliminary':'Observed so far']
    return (s.replay?'<span class="news-badge replay">Replay</span>':'')+`<span class="news-badge ${kind}">${text}</span>`
  }
  const card=(s,headline,body,extra='')=>`<article class="news-story">
    <div class="news-meta">${badge(s)}<small>${span(s.from,s.to)}</small></div>
    <h3>${headline}</h3>${body}
    <div class="news-actions"><button class="city-link" data-profile="${s.index}" data-pos="${positionOf(s.key)}">${art(s.city.art)}<span>View ${s.city.name}, ${s.city.state} profile</span></button>${extra}</div>
  </article>`

  const grid=cards=>cards.length?`<div class="news-grid">${cards.join('')}</div>`:''

  function observation(s){
    const {label:owner,available}=status(s.index)
    const score=s.points==null?`No league points at ${label(s.key)}: ${s.reason}.`
      :`${s.points.toFixed(2)} pts at ${label(s.key)}${s.complete?'':' so far'}, Week ${s.week}.`
    const next=available?` ${owner}: a pickup starts in Week ${current+1} and won't earn these points.`:` Rostered by ${owner}.`
    return card(s,s.headline,`<p>${s.comparison.join(' ')}</p><p><b>${score}</b>${next}</p><small>${s.source}</small>`)
  }
  function opportunity(s){
    const how=s.bench?'On your bench':s.label
    return card(s,`${s.city.name} projects ${s.gain.toFixed(2)} pts above ${s.starter} at ${label(s.key)}`,
      `<p><b>${s.projected.toFixed(2)} pts</b> for Week ${s.week}, against ${s.starterProjected.toFixed(2)} for ${s.starter}, your lowest-projected starter there. ${how}.</p>
      <p>Average of the comparable weeks starting ${list(s.prior.map(p=>`${day(p.weekStart)} (${formatAmount(s.key,p.value,{signed:p.signed})}, ${p.points.toFixed(2)} pts)`))}. Not a forecast.</p>`,
      s.bench?'<button class="secondary" data-page="Team">Open Team</button>':'')
  }
  return {html(){
    const stories=cityStories(catalog), chances=opportunities(catalog,team(),status)
    const recorded=week=>`<h2>Unusual weather · Week ${week}</h2>
      ${grid(stories.filter(s=>s.week===week).map(observation))||`<p>No city has reported unusual rain, snow or temperature for the week of ${day(dates[week-1])}.</p>`}`
    const updated=!replaying&&history.liveUpdatedAt
    return `<section class="news-page pool">
      <p class="news-intro">${replaying?`<b>Replay of past weather.</b> League Week ${current} began ${day(dates[current-1])}. Nothing here describes current conditions.`
        :`Built from recorded observations${updated?`, last checked ${day(updated.slice(0,10))} at ${updated.slice(11,16)} UTC`:''}. There are no weather forecasts on this page.`}</p>
      ${recorded(current)}
      <h2>Scoring opportunities · Week ${current+1}</h2>
      <p>Bench and unrostered cities that project above one of your starters. Projections average prior years and don't know what the weather will do.</p>
      ${grid(chances.map(opportunity))||'<p>No bench or unrostered city projects above your starters.</p>'}
      ${recorded(current-1)}
      <details><summary>How stories are chosen</summary><p>A story needs at least ${KINDS.rain.least} in of precipitation, ${KINDS.snow.least} in of snow, or a mean ${KINDS.temperature.least}°F from normal, at a level reached in no more than ${RARE*100}% of the city's baseline weeks. Baselines use weeks within ${windowWeeks} of the same time of year in the ${season(fromSeason)} to ${season(toSeason)} seasons. Precipitation includes melted snow. The page shows the ${PER_WEEK} rarest stories per week. Each city gets one story per week, and unusual snow takes the place of precipitation from the same storm.</p></details>
    </section>`
  }}
}
