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
const PER_WEEK=3, PER_POSITION=1

const addDays=(date,n)=>new Date(Date.parse(date)+n*DAY).toISOString().slice(0,10)
const day=(date,year=true)=>new Date(date+'T00:00:00Z').toLocaleDateString('en-US',{month:'short',day:'numeric',...(year&&{year:'numeric'}),timeZone:'UTC'})
const span=(from,to)=>from===to?day(from):day(from,from.slice(0,4)!==to.slice(0,4))+' – '+day(to)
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
  const amount=n=>`${n.toFixed(kind==='snow'?1:2)} inches`
  const past=`${r.baselineWeeks} comparable past weeks`
  const headline=temperature
    ?`${city.name} ${complete?'averaged':'is running'} ${Math.abs(r.signed).toFixed(1)}°F ${direction} normal`
    :`${city.name} ${complete?'had':'has had'} ${amount(r.observed)} of ${KINDS[kind].noun}`
  const body=[]
  if(temperature){
    body.push(`The ${complete?'week averaged':'average so far is'} ${r.observed.toFixed(1)}°F, against a normal of ${r.normal.toFixed(1)}°F for this time of year.`)
    // A few days swing further than a whole week, so they aren't ranked against whole weeks.
    body.push(complete?`${r.atLeast?`Only ${r.atLeast}`:'None'} of ${past} strayed as far.`:'The rest of the week could still pull it back.')
  }else{
    const peak=days.reduce((a,b)=>b.value>a.value?b:a,{value:0})
    if(peak.value && days.length>1) body.push(peak.value>=r.observed-.001?`All of it came on ${day(peak.date,false)}.`
      :peak.value>r.observed/2?`Most of it came on ${day(peak.date,false)}, with ${amount(peak.value)}.`
      :`The biggest day was ${day(peak.date,false)}, with ${amount(peak.value)}.`)
    body.push(`A typical full week brings ${r.normal<.05?'little or none':amount(r.normal)}, and ${r.atLeast?`only ${r.atLeast}`:'none'} of ${past} had this much.`)
  }
  const from=r.status==='final'?r.weekStart:days[0].date
  const to=r.status==='final'?addDays(r.weekStart,6):last
  const source=r.status==='final'?'NOAA GHCN-Daily':`NWS daily reports, preliminary · ${days.length} of 7 days`
    +(early.length?` · ${list(early.map(d=>day(d.date,false)))} report${early.length>1?'s':''} issued before the day ended`:'')
  const key=positionFor(city.name,kind)
  const league=replay(city.name,key,week)
  return {type:'observed',replay:replaying,index,city,kind,key,week,status:r.status,complete,share,
    value:r.value,signed:r.signed,atLeast:r.atLeast,baselineWeeks:r.baselineWeeks,
    from,to,source,headline,body,points:league.points,reason:league.reason}
}

// Precipitation includes melted snow, so unusual snow already covers the same storm.
const oneStorm=stories=>stories.some(s=>s.kind==='snow')?stories.filter(s=>s.kind!=='rain'):stories

// Unusual weeks already on record, one story per city per week, rarest first.
// Only the two latest league weeks count, and never one that hasn't been played.
export function cityStories(catalog){
  return [current,current-1].filter(week=>week>0).flatMap(week=>catalog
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

export function newsPage({catalog,team,status,positionOf}){
  const label=key=>categories().find(c=>c.key===key).label
  const kindOf=s=>s.type==='projected'?'Projected':s.status==='final'?'Observed':s.complete?'Observed, preliminary':'Observed so far'
  const meta=s=>`<small class="news-meta">${s.replay?'<b class="replay">Replay</b> · ':''}<b class="${s.type}">${kindOf(s)}</b> · ${span(s.from,s.to)}${s.type==='projected'?' · Past-year averages, not forecasts':''}</small>`
  const place=({label,available})=>!available?`on ${label}’s roster`:label==='Waivers'?'on waivers':'a free agent'

  function observation(s){
    const where=place(status(s.index))
    const points=s.points==null?`The city is ${where} and earns no ${label(s.key)} points: ${s.reason}.`
      :`That’s ${s.points.toFixed(2)} ${label(s.key)} points${s.complete?'':' so far'} for ${where.startsWith('on')?'a city '+where:where}.`
    return [s.headline,[...s.body,points]]
  }
  function opportunity(s){
    // An average carried by one year is worth knowing about before a pickup.
    const best=s.prior.reduce((a,b)=>b.points>a.points?b:a)
    const total=s.prior.reduce((sum,p)=>sum+p.points,0)
    return [`${s.city.name} projects ahead of ${s.starter}`,[
      `${s.city.name} averaged ${s.projected.toFixed(2)} ${label(s.key)} points in this week over ${s.prior.length} past years${best.points>total/2?`, mostly from the week of ${day(best.weekStart)}`:''}.`,
      `${s.starter}, your lowest-projected starter there, projects ${s.starterProjected.toFixed(2)}.`,
      `${s.city.name} is ${s.bench?'on your bench':place(status(s.index))}.`]]
  }
  function story(s,shared){
    const [headline,body]=s.type==='projected'?opportunity(s):observation(s)
    return `<article class="news-story">${shared?'':meta(s)}
      <h3><button data-profile="${s.index}" data-pos="${positionOf(s.key)}">${headline}</button></h3>
      <p>${body.join(' ')}</p>
    </article>`
  }
  // Stories that share a label and dates say so once, under the section heading.
  function section(title,stories,empty){
    const shared=new Set(stories.map(meta)).size===1
    return `<section><h2>${title}</h2>${shared?meta(stories[0]):''}
      ${stories.map(s=>story(s,shared)).join('')||`<p>${empty}</p>`}</section>`
  }
  function detail(s){
    if(s.type==='projected') return `<li><b>${s.city.name}, ${label(s.key)}, Week ${s.week}.</b> Weeks starting ${list(s.prior.map(p=>`${day(p.weekStart)} (${formatAmount(s.key,p.value,{signed:p.signed})}, ${p.points.toFixed(2)} pts)`))}.</li>`
    return `<li><b>${s.city.name}, Week ${s.week}.</b> ${s.source}.</li>`
  }
  return {html(){
    const stories=cityStories(catalog), next=current<dates.length
    const chances=next?opportunities(catalog,team(),status):[]
    const updated=!replaying&&history.liveUpdatedAt
    const recorded=week=>section(`Unusual weather in Week ${week}`,stories.filter(s=>s.week===week),`No city has reported unusual rain, snow or temperature for the week of ${day(dates[week-1])}.`)
    return `<section class="news-page pool">
      ${replaying?`<p>Replay of past weather. League Week ${current} began ${day(dates[current-1])}.</p>`:''}
      ${current?recorded(current):''}
      ${next?section(`Worth a look for Week ${current+1}`,chances,'No bench or unrostered city projects above your starters.'):''}
      ${current>1?recorded(current-1):''}
      <details><summary>Sources and how stories are chosen</summary>
        ${updated?`<p>Reports last checked ${day(updated.slice(0,10))} at ${updated.slice(11,16)} UTC.</p>`:''}
        <p>A story needs at least ${KINDS.rain.least} in of precipitation, ${KINDS.snow.least} in of snow, or a mean ${KINDS.temperature.least}°F from normal, at a level reached in no more than ${RARE*100}% of the city's comparable past weeks. Comparable past weeks are those within ${windowWeeks} of the same time of year in the ${season(fromSeason)} to ${season(toSeason)} seasons, and a typical week is their median. Precipitation includes melted snow. The page shows the ${PER_WEEK} rarest stories per week. Each city gets one story per week, and unusual snow takes the place of precipitation from the same storm.</p>
        <p>Cities worth a look are on your bench or unrostered, and project above your lowest starter at a position. The page shows the best one per position. A pickup starts the following week and doesn't earn earlier points.</p>
        <ul>${[...stories,...chances].map(detail).join('')}</ul></details>
    </section>`
  }}
}
