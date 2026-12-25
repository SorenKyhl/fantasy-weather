import {teamPage} from './team.js'
import {moveStore} from './moves.js'
import {leaguePage} from './league.js'
import {catalog,slots,badgeFor} from './cities.js'
import {dataExplorer} from './explorer.js'
import {weatherMap} from './map.js'
import {forecastView} from './forecast-view.js'
import {forecastPoints} from './forecast-points.js'
import {sourcesView} from './sources.js'
import {detailDrawer} from './drawer.js'
import {cityProfile,averageNote,scoreMath,categoryName} from './profile.js'
import {newsPage} from './news.js'
import {managerEvents,notificationCenter} from './notifications.js'
import {teamIdentities,esc} from './identity.js'
import {activityPage,resultEvents,transactionLog} from './activity.js'
import {scoringFeed,feedView,eventMath,dayName} from './scoring-feed.js'
import {starterChange,projectionPanel} from './projection.js'
import {stationReports,liveNow,watchReports} from './live-now.js'
import {history,eligible,replay,replaying,outlook,elapsed,weather,dates,current,inProgress,categories,rules,configure,settingsPanel,formatAmount,formatShort} from './scoring/replay.js'
const split=()=>rules().snowSlots==='split'

const myName = 'Soren'
// showDemo replaces the first name with the manager's saved one.
const teams = [myName,'Michael','Nick','Brent','Rohit','Jack','Jordan','Patrick']
const rosters = [
  // Rain ×2, snow ×2, temperature ×2, flex, bench
  [8,51,0,47,4,55,40,5],
  [6,52,7,49,13,58,41,14],
  [12,57,10,50,9,59,42,15],
  [16,61,17,53,18,60,43,19],
  [2,62,1,54,21,48,64,22],
  [3,63,20,56,23,44,67,24],
  [26,38,27,11,29,45,68,28],
  [25,36,32,34,31,46,69,30]
]
// Weeks counted in standings: the live week isn't final until it ends.
const settled = inProgress ? current-1 : current
// The projection worth looking at: this week while it is live, otherwise the next one.
export const nextWeek = Math.min(settled+1,dates.length)
const format = n => n==null?'—':(n/100).toFixed(2)

// Hold team zero fixed and rotate the other seven through the bracket.
export function games(week) {
  const ring = [0,...Array.from({length:7},(_,i)=>1+(i+8-week)%7)]
  return ring.slice(0,4).map((team,i)=>[team,ring[7-i]])
}

const labels=()=>split()?slots.with(2,'Snow belt').with(3,'Sun belt'):slots
const keys=()=>['rain','rain',...(split()?['snowBelt','sunBelt']:['snow','snow']),'temperature','temperature','flex']
const options=()=>[...new Set([...keys(),...categories().map(p=>p.key)])]
const futureRoster=[...rosters[0]]
// A replayed week keeps its own moves, so it can't rewrite the live league's.
const book=moveStore({key:'fantasy-weather:summit:moves:v1'+(replaying?':replay:'+dates[current-1]:''),
  dates,current,original:rosters[0],rivals:new Set(rosters.slice(1).flat()),cities:catalog.length})
const browserStorage=()=>{try{return typeof window==='undefined'?null:window.localStorage}catch{return null}}
const movesNote=()=>book.kept?'Moves are saved in this browser.':'Moves last until reload. This browser blocked saving.'
const cityName=i=>catalog[i].name
// Lives as long as the roster it describes.
const transactions=transactionLog({teams,cityName})
export function performanceFor(index,week,pos) {
  const city=catalog[index]
  const key=options()[pos]
  const r=replay(city.name,key,week)
  const winner={rain:'Rain',snow:'Snow',snowBelt:'Snow',sunBelt:'Snow',temperature:'Temp'}[r.winner]
  const sofar=r.status==='live'&&r.points!=null?` · ${r.daysReported}/7 days`:r.status==='preliminary'&&r.points!=null?' · prelim':''
  // Observations always carry units: "0.41 in rain", "5.7 in snow", "45.6°F avg · +16.1°F vs normal"
  const projReading=r.projectedObservation?'Proj '+r.projectedObservation:'Scheduled'
  const upcoming=r.status==='upcoming' && !/eligible|history|averages|split|single/i.test(r.reason??'')
  const observation=upcoming?projReading:r.reason || (winner?winner+' · ':'') + r.observation
  const reading=r.reason||upcoming?observation:observation+sofar
  const cents=n=>n==null?null:Math.round(n*100)
  return {index,pos,key,city,winner:r.winner,score:cents(r.points),projected:cents(r.projected),observation,reading,projReading,
    value:r.points==null?null:r.value,signed:r.signed,projectedValue:r.projectedValue,projectedObservation:r.projectedObservation,reason:r.reason,status:r.status,days:r.daysReported}
}

// Weather amounts behind a set of weeks, in the scored units: totals for snow and
// rain, the average distance from normal for temperature. Flex gets one entry for
// each category that counted.
function amounts(key,weeks){
  const groups=new Map()
  for(const w of weeks){
    if(!Number.isFinite(w.value)) continue
    const category=key==='flex'?w.winner:key
    groups.set(category,[...groups.get(category)??[],w])
  }
  return [...groups].map(([category,list])=>{
    const total=['snow','snowBelt','sunBelt','rain','wetDays','thunder'].includes(category)
    const sum=list.reduce((a,w)=>a+w.value,0)
    const value=total?sum:sum/list.length
    // A single week of temperature keeps its direction: warmer or colder than normal.
    const short=formatShort(category,value,{signed:list.length===1?list[0].signed:null})
    return {category,value,short}
  })
}

const rosterFor=(id,week)=>id?rosters[id]:week>current?futureRoster:book.on(dates[week-1])

// Where a city sits in one week's lineups, or null when no team holds it.
export function spotFor(index,week){
  for(let owner=0;owner<teams.length;owner++){
    const i=rosterFor(owner,week).indexOf(index)
    if(i>=0) return {owner,slot:labels()[i],key:keys()[i]??'flex'}
  }
  return null
}

export function lineup(id,week) {
  const roster=rosterFor(id,week)
  const positions=keys()
  return roster.map((index,i)=>performanceFor(index,week,options().indexOf(positions[i]??'flex')))
}

export function total(id,week,field='score') {
  const values=lineup(id,week).slice(0,-1).map(p=>p[field]).filter(Number.isFinite)
  return values.length?values.reduce((a,b)=>a+b,0):null
}

// Everything the map shows for one week: each city's team, slot, points and weather.
export function mapCities(week) {
  const held=new Map(teams.flatMap((_,id)=>lineup(id,week).map((p,i)=>[p.index,{owner:id,slot:labels()[i],p}])))
  const flex=options().indexOf('flex')
  const cents=n=>n==null?null:n/100
  return catalog.map((city,index)=>{
    const {owner,slot,p}=held.get(index)??{owner:-1,slot:null,p:performanceFor(index,week,flex)}
    const swing=replay(city.name,'temperature',week), played=week<=current
    return {index,city,owner,slot,pos:p.pos,
      points:{actual:played?cents(p.score):null,projected:cents(p.projected)},
      rain:weather(city.name,'rain',week),snow:weather(city.name,'snow',week),temp:weather(city.name,'temp',week),
      swing:{actual:played?swing.value??null:null,signed:played?swing.signed??null:null,projected:swing.projectedValue}}
  })
}

export function standings() {
  const table=teams.map((name,id)=>({id,name,w:0,l:0,t:0,points:0,against:0}))
  for(let w=1;w<=settled;w++) for(const [a,b] of games(w)) {
    for(const [i,j] of [[a,b],[b,a]]) {
      if(total(i,w)==null || total(j,w)==null) continue
      const diff=total(i,w)-total(j,w)
      table[i][diff>0?'w':diff<0?'l':'t']++
      table[i].points+=total(i,w)
      table[i].against+=total(j,w)
    }
  }
  return table.sort((a,b)=>b.w-a.w || b.t-a.t || b.points-a.points)
}

// Each starter's original projection beside its expected or final points.
export function projectionChanges(id,week){
  const phase=week>current?'upcoming':week<=settled?'final':'live'
  return lineup(id,week).slice(0,-1).map((p,i)=>({slot:labels()[i],
    ...starterChange(p,{phase,elapsed,expected:phase==='live'?outlook(p.city.name,p.key,week):null})}))
}

// Estimate uncertainty from completed games' projection errors, in score cents.
function marginError(){
  const errors=[]
  for(let w=1;w<=settled;w++) for(const [a,b] of games(w)){
    const scores=[total(a,w),total(b,w),total(a,w,'projected'),total(b,w,'projected')]
    if(scores.every(Number.isFinite)) errors.push(scores[0]-scores[1]-scores[2]+scores[3])
  }
  // Fall back to a 30-point error when no usable completed games are available.
  return Math.sqrt(errors.reduce((sum,e)=>sum+e*e,0)/errors.length)||3000
}

export function winChance(margin,error,remaining){
  // Match a logistic distribution's standard deviation to the remaining uncertainty.
  const scale=error*Math.sqrt(3*Math.max(1/7,remaining))/Math.PI
  return Math.max(1,Math.min(99,Math.round(100/(1+Math.exp(-margin/scale)))))
}

// Only starters affect the total. Bench numbers show flex value for comparison.
function preview(week,changes){
  const players=lineup(0,week)
  let delta=0
  const rows=changes.map(([index,slot])=>{
    const before=players[slot], after=performanceFor(index,week,before.pos)
    if(slot<players.length-1) delta+=(after.projected??0)-(before.projected??0)
    return `<small>${after.city.name} → ${labels()[slot]} · ${format(after.projected)}</small>`
  })
  return `<div class="move-preview">${rows.join('')}<strong>W${week} projection ${format((total(0,week,'projected')??0)+delta)} (${delta>0?'+':''}${format(delta)})</strong></div>`
}

const routes={'#matchups':'Matchups','#demo':'Matchups','#team':'Team','#cities':'Cities','#players':'Cities','#league':'League','#standings':'League','#activity':'Activity','#scoring':'Scoring','#forecast':'Forecast','#map':'Map','#data':'Data','#sources':'Sources','#news':'News'}
export function showDemo(main,{art,icon,colors,storage,reports=stationReports(history.stations)},initial=routes[location.hash]??'Matchups') {
  let matchupView='lineup', feedGroups=[]
  let week=current, focus=0, page=initial
  // Load saved moves before anything reads a lineup.
  const saved=book.open(storage??browserStorage())
  futureRoster.splice(0,futureRoster.length,...book.on(dates[current]??dates.at(-1)))
  transactions.restore(saved.events)
  const persist=()=>book.save({roster:futureRoster,...cities.state(),events:transactions.records()})
  const cities=cityCenter(art,()=>Math.max(current+1,week),saved,persist)
  const changed=()=>{
    const {claims,dropped}=cities.state()
    return futureRoster.join()!==rosters[0].join() || claims.length>0 || dropped.length>0
  }
  // Back to the original roster from next week on. Locked weeks keep theirs.
  function undoMoves(){
    futureRoster.splice(0,futureRoster.length,...rosters[0])
    cities.clear()
    transactions.restore(transactions.records().filter(e=>e.week<=current))
    persist()
  }
  const explorer=dataExplorer()
  const identity=teamIdentities({league:'summit',teams,defaultName:myName,colors,icon,symbols:[0,1,2,3,2,1,0,3],storage})
  const {badge,colors:teamColors}=identity
  const map=weatherMap({teams,colors:teamColors,cities:mapCities,status:w=>({upcoming:w>current,live:inProgress&&w===current})})
  const forecast=forecastView({catalog,teams,roster:id=>id?rosters[id]:futureRoster,points:(snapshot,now)=>forecastPoints(snapshot,history,rules(),now)})
  const news=newsPage({catalog,team:()=>lineup(0,current+1),status:cities.availability,positionOf:key=>options().indexOf(key)})
  const sources=sourcesView({history})
  let table=standings(), error=marginError()
  const win=main.ownerDocument?.defaultView
  const notices=notificationCenter({main,win,me:0,weeks:dates.length,season:dates[0],routes,
    textFor:id=>transactions.events().find(e=>e.id===id)?.text,
    events:()=>managerEvents({me:0,teams,games,total,lineup,labels,eligible,format,current,settled,inProgress,weeks:dates.length})})
  const record=id=>{
    const {w,l,t}=table.find(row=>row.id===id)
    return w+'–'+l+(t?'–'+t:'')
  }
  function nav() {
    const paths={
      Matchups:'M3 4h6v16H3zM15 4h6v16h-6zM3 9h6m6 6h6',
      Team:'M3 21v-2a6 6 0 0 1 12 0v2M13 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0M16 3a4 4 0 0 1 0 8m1 3q4 1 4 7',
      Cities:'M2 21h20M4 21V8h6m0 13V3h9v18M14 8h1m-1 4h1m-1 4h1M7 12v1m0 3v1',
      League:'M6 3h12v6a6 6 0 0 1-12 0zM6 5H2q0 7 5 7m11-7h4q0 7-5 7M12 15v6m-5 0h10',
      Weather:'M5 12a5 5 0 1 1 9-4M8 1v1M1 8h1m1-5 1 1m10 0 1-1M8 21a4 4 0 1 1 1-8 6 6 0 0 1 12 2 3 3 0 0 1-1 6z'
    }
    const symbol=key=>`<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[key]}"/></svg>`
    // Activity opens from the League page, so League stays current there.
    const link=(key,label=key)=>`<button data-page="${key}" ${page===key||(key==='League'&&page==='Activity')?'aria-current="page"':''}>${paths[key]?symbol(key):''}${label}</button>`
    function group(name,items) {
      const current=items.includes(page)
      return `<div class="nav-group">
        <button data-group="${name}" aria-controls="nav-${name}" aria-expanded="false" ${current?`aria-label="${name}, current page ${page}" class="selected"`:''}>${symbol(name)}${name}</button>
        <div class="nav-heading">${symbol(name)}${name}</div>
        <div id="nav-${name}" class="nav-options">${items.map(key=>link(key)).join('')}</div>
      </div>`
    }
    return `<nav class="league-nav" aria-label="Fantasy league">
      ${link('Matchups')}${link('Team')}${link('Cities')}${link('League')}
      ${group('Weather',['Forecast','Map','Data','News','Sources'])}
    </nav>`
  }
  function closeGroup() {
    const open=main.querySelector('.league-nav [aria-expanded="true"]')
    open?.setAttribute('aria-expanded','false')
    return open
  }
  function dismissMenu(e){
    if(!e.target.closest('.nav-group')) closeGroup()
  }
  main.ownerDocument?.addEventListener("pointerdown",dismissMenu)
  main.onkeydown=e=>{
    if(e.key==='Escape') closeGroup()?.focus()
  }
  main.onfocusout=e=>{
    const group=e.target.closest('.nav-group')
    if(group && e.relatedTarget && !group.contains(e.relatedTarget)) closeGroup()
  }
  const weekSpan=w=>{
    const start=new Date(dates[w-1]), end=new Date(+start+6*86400000)
    const day=(date,month)=>date.toLocaleDateString('en-US',{...(month && {month:'short'}),day:'numeric',timeZone:'UTC'})
    return day(start,true)+'–'+day(end,start.getUTCMonth()!==end.getUTCMonth())
  }
  // The visible label sits under a transparent native select, so a tap still opens the system menu.
  function weekPicker(){
    const isLive=w=>inProgress&&w===current
    const step=(by,label,path,off)=>`<button aria-label="${label}" data-week="${by}" ${off?'disabled':''}><svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="${path}"/></svg></button>`
    return `<div class="week" role="group" aria-label="Week navigation">
    ${step(-1,'Previous week','M15 5l-7 7 7 7',week===1)}
    <div class="week-now">
      <select aria-label="Week">${dates.map((_,i)=>`<option value="${i+1}" ${week===i+1?'selected':''}>Week ${i+1} · ${weekSpan(i+1)}${isLive(i+1)?' · Live':''}</option>`).join('')}</select>
      <div class="week-label" aria-hidden="true"><b>Week ${week}</b><span class="${isLive(week)?'live':''}">${weekSpan(week)}</span></div>
      <div class="week-rail" aria-hidden="true">${dates.map((_,i)=>`<i class="${[i+1<=current?'played':'',week===i+1?'on':''].join(' ').trim()}"></i>`).join('')}</div>
    </div>
    ${step(1,'Next week','M9 5l7 7-7 7',week===dates.length)}</div>`
  }
  function title(){
    const weekly=['Matchups','Team','Map'].includes(page)
    const context=page==='Forecast'?'Next seven days':`League week ${current} · ${inProgress?'Live':'Final'}`
    return `<div class="title league-title">
      <div><small>Fisher Hall</small><h1 tabindex="-1">${page}</h1></div>
      ${notices.html()}
      ${weekly?weekPicker():`<div class="league-context">${context}</div>`}
    </div>`
  }
  // The open city profile, or null: {index,key,from,week,adding,message}. The page
  // underneath stays mounted; `opener` is the button to return to.
  let profile=null, opener=null
  const drawer=detailDrawer(main.ownerDocument,{label:'profile-name',onDismiss:dismissProfile})
  const now=liveNow({reports,weeks:dates,replaying,teams,labels,lineup,eligible})
  const cityCard=cityProfile({art,badge,teams,format,nextWeek,options,lineupKeys:keys,stats:cityStats,spot:spotFor,status:cities.status,offer:cities.offer,
    slots:{now:index=>now.slot('profile',index)},note:movesNote})
  function profileHtml(){
    const {index,from,week:shownWeek,adding,message}=profile
    if(adding) return cityCard.transaction(index,cities.picker(index,'profile-name'))
    const pos=Math.max(options().indexOf(profile.key),0)
    const shown=page==='Matchups'?games(week).find(game=>game.includes(focus)):null
    return cityCard.html({index,pos,from,week:shownWeek,back:page,shown,message})
  }
  const team=teamPage({recordMove:(type,swap)=>{transactions.post(type,{swap,week:current+1});persist()},
    changed,undoMoves,note:movesNote,
    preview,teams,roster:futureRoster,lineup,total,games,labels,format,art,identity,record,falling:(pos,week)=>now.slot('city',0,pos,week)})
  // Chance in percent that the first team wins, or null until both can be compared.
  function odds(pair,week) {
    const future=week>current, final=week<=settled
    const [a,b]=pair
    if(pair.some(i=>total(i,week,future?'projected':'score')==null)) return null
    if(final) return Math.sign(total(a,week)-total(b,week))*50+50
    if(future) return winChance(total(a,week,'projected')-total(b,week,'projected'),error,1)
    // A starter with no expected points would count as zero, so give no odds instead.
    const expected=pair.map(i=>projectionChanges(i,week).map(r=>r.now))
    if(expected.flat().includes(null)) return null
    const [mine,theirs]=expected.map(list=>list.reduce((x,y)=>x+y,0))
    return winChance(mine-theirs,error,(7-daysPlayed(pair,week))/7)
  }
  const daysPlayed=(pair,week)=>Math.max(...pair.flatMap(id=>lineup(id,week)).map(p=>p.days??0))
  const league=leaguePage({teams,games,total,odds,format,badge,record,falling:(id,week)=>now.slot('cities',id,week),fallingKey:week=>now.slot('key',week)})
  // Scoring opens from the gear in the site header, which sits outside main.
  const gear=main.ownerDocument?.querySelector('#settings')
  if(gear){
    gear.hidden=false
    gear.onclick=e=>main.onclick(e)
  }
  const activity=activityPage({teams,badge,cityName,cityArt:i=>art(catalog[i].art),dates,liveWeek:inProgress?current:null,
    cityPos:()=>options().indexOf('flex'),
    results:()=>resultEvents({weeks:settled,games,total,lineup,labels,teams,format}),
    moves:transactions.events,claims:cities.claims,kept:()=>book.kept})
  function draw() {
    drawPage()
    if(profile) drawer.update(profileHtml())
  }
  function drawPage() {
    if(page==='Scoring') gear?.setAttribute('aria-current','page')
    else gear?.removeAttribute('aria-current')
    const header=title()+nav()
    if(page==='Scoring'){main.innerHTML=header+settingsPanel();return}
    if(page==='Team'){
      main.innerHTML=header+team.html(week,table.findIndex(row=>row.id===0)+1)
      return
    }
    if(page==='League'){
      main.innerHTML=header+league({table,settled,week,weekPicker:weekPicker(),activity:activity.summary()})
      return
    }
    if(page==='Activity'){
      main.innerHTML=header+activity.html()
      return
    }
    if(page==='News'){
      main.innerHTML=header+news.html()
      return
    }
    if(page==='Data'){
      main.innerHTML=header+'<div class="data-page"></div>'
      explorer.mount(main.querySelector('.data-page'))
      return
    }
    if(page==='Sources'){
      main.innerHTML=header+'<div class="sources-page"></div>'
      sources.mount(main.querySelector('.sources-page'))
      return
    }
    if(page==='Forecast'){
      main.innerHTML=header+'<div class="forecast-page"></div>'
      forecast.mount(main.querySelector('.forecast-page'))
      return
    }
    if(page==='Map'){
      main.innerHTML=header+`<div class="map-page"></div>`
      map.mount(main.querySelector('.map-page'),week)
      return
    }
    if(page==='Cities'){
      main.innerHTML=header+cities.html()
      return
    }
    const schedule=games(week)
    const pair=schedule.find(game=>game.includes(focus))
    const [a,b]=pair
    const future=week>current, final=week<=settled, live=!future && !final
    const proj=i=>format(total(i,week,'projected'))
    const score=i=>future?proj(i):format(total(i,week))
    const sides=pair.map(id=>lineup(id,week))
    const days=daysPlayed(pair,week), chance=odds(pair,week)
    function summary(id) {
      return `<div class="club">${badge(id)}<div><b>${esc(teams[id])}</b><small>${record(id)} · #${table.findIndex(row=>row.id===id)+1} overall</small></div></div>`
    }
    function value(id) {
      return `<div class="points">${score(id)}<small>${future?'Projected':proj(id)+' proj'}</small></div>`
    }
    function slot(pos) {
      const [left,right]=sides.map(s=>s[pos])
      function cityEntry(p,id) {
        return `<button class="matchup-city" data-profile="${p.index}" data-pos="${p.pos}">${art(p.city.art)}<div><b>${p.city.name} <small>${p.city.state}</small></b><small>${live && p.status==='live' && p.days===days?p.observation:p.reading}</small>${now.slot('city',id,pos,week)}</div></button>`
      }
      function stat(p,id) {
        return `<button class="stat" data-math="${id}:${pos}" aria-label="${future?'Projection for '+p.city.name:'How '+p.city.name+' scored'}">${future?format(p.projected):format(p.score)+`<small>${format(p.projected)}</small>`}</button>`
      }
      const [label,color]=badgeFor(labels()[pos])
      return `<div class="duel">${cityEntry(left,a)}${stat(left,a)}<em style="--c:${colors[color]}">${label}</em>${stat(right,b)}${cityEntry(right,b)}</div>`
    }
    const feed=matchupView==='feed'
    feedGroups=feed && !future?scoringFeed(history,rules(),dates[week-1],sides.flatMap((side,i)=>
      side.slice(0,-1).map(({city,key},slot)=>({id:pair[i],slot,city:city.name,key})))):[]
    const views=`<div class="tabs" role="group" aria-label="Matchup view">
      <button data-matchup="lineup" aria-pressed="${!feed}" class="${feed?'':'selected'}">Lineup</button>
      <button data-matchup="feed" aria-pressed="${feed}" class="${feed?'selected':''}">Scoring Feed</button>
      ${feed?'<button class="feed-games" data-games="true">Games ↓</button>':''}
    </div>`
    const changes=projectionPanel({names:pair.map(id=>teams[id]),sides:pair.map(id=>projectionChanges(id,week)),
      phase:future?'upcoming':final?'final':'live',format,open:main.querySelector?.('.changes')?.open,
      start:new Date(dates[week-1]).toLocaleDateString('en-US',{month:'short',day:'numeric',timeZone:'UTC'})})
    const board=`<section class="board" style="--left:${teamColors[a]};--right:${teamColors[b]}">
      <div class="scoreboard">
        <div class="duo">${summary(a)}<small>${final?'FINAL':future?'UPCOMING':'● LIVE'}</small>${summary(b)}</div>
        <div class="duo totals">${value(a)}<small>VS</small>${value(b)}</div>
        ${chance==null?'<div class="odds"><small>NOT ENOUGH DATA FOR ODDS</small></div>':`<div class="odds"><b>${chance}%</b><small>${final?'RESULT':live?'LIVE ODDS':'SIMULATED ODDS'}</small><b>${100-chance}%</b></div>
        <div class="meter"><div style="width:${chance}%"></div></div>`}
      </div>
      ${now.slot('matchup',a,b,week)}
      ${views}
      ${feed?feedView(feedGroups,{future,pair,teams,badge,labels:labels(),format}):`${changes}
      <div class="label">7 starters${live?` · ${days}/7 days`:''} <small>${future?'':'Points / '} <span>Projected</span></small></div>
      ${keys().map((_,i)=>slot(i)).join('')}
      <div class="label">Bench <small>Flex value · excluded from totals</small></div>${slot(keys().length)}`}
    </section>`
    const list=`<section class="schedule"><h3>Week ${week} matchups</h3>
      ${schedule.map(game=>`<button class="game" aria-pressed="${pair===game}" data-focus="${game[0]}">${game.map(i=>`<span>${badge(i)}${esc(teams[i])}${now.slot('team',i,week)}<b>${score(i)}</b></span>`).join('')}</button>`).join('')}
      <p>${future?'Projected points':'Points scored'} · 8 teams${now.slot('key',week)}</p></section>`
    main.innerHTML=`${header}
      <div class="grid league-grid">${board}${list}</div>
      <dialog class="math" aria-label="Score math"></dialog>`
  }
  // How one city's points came about. Weeks not played yet show the projection.
  function mathCard(id,slot,event) {
    const p=lineup(id,week)[slot]
    const future=week>current
    const [label,color]=badgeFor(labels()[slot]??'Bench')
    return `<div><header><em style="--c:${colors[color]}">${label}</em><h3>${p.city.name}<small>Week ${week}${event?.date?' · Through '+dayName(event.date,'short'):''}</small></h3><button data-close="true" aria-label="Close">✕</button></header>
      <p>${event?eventMath(event):scoreMath(p,week)}</p><footer>${future?'Projected':'Points'}<b>${format(event?event.score:future?p.projected:p.score)}</b></footer></div>`
  }
  const snapshot=()=>({page,week,focus,city:cities.view()})
  function remember(push=false){
    if(!win) return
    const hash=Object.keys(routes).find(key=>routes[key]===page)
    const open=profile && {index:profile.index,key:profile.key,from:profile.from,week:profile.week}
    const state={demo:true,...snapshot(),profile:open,opener:opener?.selector,scroll:win.scrollY}
    win.history[push?'pushState':'replaceState'](state,'',hash)
  }
  function restore(){
    const state=win.history.state
    if(!state?.demo || routes[win.location.hash]!==state.page){
      // A plain link such as #activity: open that page without reloading the league.
      const next=routes[win.location.hash]
      if(!next) return
      page=next
      if(page==='Cities') cities.browse()
      profile=opener=null
      remember()
      drawer.hide()
      drawPage()
      drawn=true
      focusView()
      return
    }
    const {page:nextPage,week:nextWeek,focus:nextFocus,city}=state
    // Only the profile opened or closed: leave the page underneath alone.
    const moved=!drawn || JSON.stringify(snapshot())!==JSON.stringify({page:nextPage,week:nextWeek,focus:nextFocus,city})
    const returning=profile && !state.profile
    if(moved){
      page=nextPage
      week=nextWeek
      focus=nextFocus
      cities.restore(city)
      drawPage()
      drawn=true
    }
    if(opener?.selector!==state.opener) opener=state.opener?{selector:state.opener}:null
    if(state.profile){
      profile={...state.profile}
      drawer.show(profileHtml())
    } else if(returning || moved && opener) returnToPage(state.scroll)
    else if(moved) focusView()
  }
  let drawn=false
  const stopWatching=win && !replaying?watchReports(reports,()=>{now.update(main);now.update(drawer.el)},win):null
  function returnToPage(scroll){
    profile=null
    drawer.hide()
    // Hiding the drawer can move focus, and an added city may have redrawn the page.
    const target=opener?.button?.isConnected?opener.button:opener && main.querySelector(opener.selector)
    ;(target??main.querySelector('h1'))?.focus?.({preventScroll:true})
    if(win && scroll!=null) win.scrollTo(0,scroll)
  }
  function openProfile(button){
    const index=Number(button.dataset.profile), pos=Number(button.dataset.pos)
    opener={button,selector:`[data-profile="${index}"][data-pos="${pos}"]`}
    remember()
    // Pages without a week picker show the latest week.
    const shownWeek=['Matchups','Team','Map'].includes(page)?week:page==='Cities'&&cities.view().period||current
    const key=options()[pos]??'flex'
    profile={index,key,from:key,week:shownWeek}
    remember(true)
    drawer.show(profileHtml())
  }
  function closeProfile(){
    // One dismissal can report twice (cancel, then close) before popstate arrives.
    if(profile.leaving) return
    profile.leaving=true
    // The profile has its own history entry, so Back and this button agree.
    if(win?.history.state?.profile) win.history.back()
    else returnToPage()
  }
  function dismissProfile(closed=false){
    if(!profile) return
    if(profile.adding && !closed){
      profile.adding=false
      drawer.update(profileHtml())
    } else closeProfile()
  }
  // Leave the profile for another page. That page takes over the profile's
  // history entry, so Back still returns to where the city was opened.
  function leaveProfile(change){
    profile=opener=null
    drawer.hide()
    change()
    remember()
    drawPage()
    win?.scrollTo(0,0)
    focusView()
  }
  // Returns false for buttons the page handles the same way everywhere.
  function profileAction(data){
    if(data.action==='leave-profile') closeProfile()
    else if(data.action==='manage') leaveProfile(()=>{page='Team';week=Math.max(current+1,week)})
    else if(data.action==='queue') leaveProfile(()=>{page=cities.act(data)})
    else if(data.focus!==undefined) leaveProfile(()=>{page='Matchups';focus=Number(data.focus)})
    else if(data.position!==undefined) showPosition(data.position)
    else if(data.action==='offer' || data.action==='close'){
      profile.adding=data.action==='offer'
      profile.message=''
      drawer.show(profileHtml())
    } else if(data.action==='drop'){
      const message=cities.move(profile.index,Number(data.id))
      if(!message) return true
      profile.adding=false
      profile.message=message
      const scroll=win?.scrollY
      drawPage()
      drawer.show(profileHtml())
      win?.scrollTo(0,scroll)
    } else return false
    return true
  }
  function showPosition(key){
    profile.key=key
    profile.message=''
    remember()
    drawer.update(profileHtml())
  }
  function focusView(selector){
    if(!win) return
    const target=(selector && main.querySelector(selector)) || main.querySelector('.back') || main.querySelector('h1')
    target?.focus({preventScroll:true})
  }
  main.onclick=drawer.el.onclick=e=>{
    if(e.target===drawer.el){
      if(drawer.isBackdrop(e)) dismissProfile(true)
      return
    }
    // A tap on the dimmed backdrop lands on the dialog itself.
    if(e.target.matches?.('dialog.math,dialog.team-dialog,dialog.notice-dialog')){
      const box=e.target.getBoundingClientRect()
      if(e.clientX<box.left || e.clientX>box.right || e.clientY<box.top || e.clientY>box.bottom) e.target.close()
      return
    }
    const button=e.target.closest('button')
    if (!button) return
    const data=button.dataset
    const previousPage=page
    if(data.group){
      const previous=closeGroup()
      if(previous!==button) button.setAttribute('aria-expanded','true')
      return
    }
    if(profile && profileAction(data)) return
    if(data.profile!==undefined) return openProfile(button)
    if(data.close) return button.closest('dialog').close()
    if(data.notice){
      const link=notices.act(data)
      if(!link) return
      // Activity covers every week, so opening it keeps the selected one.
      const target=link.page==='Activity'?week:link.week??week
      const moved=link.page!==page || target!==week || focus!==0
      if(moved) opener=null
      page=link.page
      week=target
      focus=0
      if(page==='Cities') cities.browse()
      remember(moved)
      draw()
      focusView()
      win?.scrollTo(0,0)
      return
    }
    if(data.identity){
      // The editor's own form handles save and reset.
      if(data.identity==='edit') identity.edit(main,draw)
      return
    }
    if(page==='Team'&&(data.swap!==undefined||data.lineup)) return team.act(main,week,data,draw)
    if(data.feed){
      const selected=activity.filter(data.feed)
      draw()
      focusView(`[data-feed="${selected}"]`)
      return
    }
    if(data.games){
      const game=main.querySelector('.schedule [aria-pressed="true"]')
      game.focus({preventScroll:true})
      game.scrollIntoView({block:'center'})
      return
    }
    if(data.matchup){
      matchupView=data.matchup
      draw()
      focusView(`[data-matchup="${matchupView}"]`)
      return
    }
    if(data.math!==undefined || data.change!==undefined){
      const popup=main.querySelector('dialog.math')
      const [i,j]=(data.change??data.math).split(':').map(Number)
      const event=data.change?feedGroups[i].events[j]:null
      popup.innerHTML=event?mathCard(event.id,event.slot,event):mathCard(i,j)
      popup.showModal()
      return
    }
    if(data.reset){configure('reset');cities.resetPosition();table=standings();error=marginError();draw();return}
    // Keep the spot being left, for Back.
    if(win?.history.state?.demo) win.history.replaceState({...win.history.state,scroll:win.scrollY},'')
    if(data.action){
      page=cities.act(data)
    } else if (data.focus!==undefined) {focus=Number(data.focus);page='Matchups'}
    if (data.page==='Cities') cities.browse()
    if (data.page) {
      page=data.page
      if(page==='Matchups') focus=0
    }
    if (data.week) week+=Number(data.week)
    if (data.at) week=Number(data.at)
    const navigating=page!==previousPage || data.focus!==undefined
    if(navigating) opener=null
    remember(navigating)
    draw()
    if(data.week && win){
      const selector=`.week [data-week="${data.week}"]:enabled`
      focusView(main.querySelector(selector)?selector:'.week select')
    } else if(!data.page && (navigating || data.action==='offer' || data.action==='close')) focusView()
    if(data.sort) focusView(`[data-sort="${data.sort}"]`)
    if(data.page || page!==previousPage || data.focus!==undefined || data.action==='offer' || data.action==='drop')
      win?.scrollTo(0,0)
    if(data.page && win){
      // Links inside a page, such as View all, move focus to the new page's heading.
      const active=button.closest('.league-nav') && main.querySelector('.league-nav [aria-current]')
      if(!active) return focusView()
      const parent=active.closest('.nav-group')?.querySelector('[data-group]')
      const target=parent?.offsetWidth?parent:active
      target.focus({preventScroll:true})
    }
  }
  main.oninput=e=>{
    if(e.target.type==='search') cities.filter(e.target.value,main)
  }
  main.onchange=e=>{
    if(e.target.type==="search") return
    if(page==='Scoring'){
      configure(e.target.name,e.target.value)
      table=standings()
      error=marginError()
      cities.resetPosition()
    } else if(page==='Activity') activity.team(Number(e.target.value))
    else if(page==='Cities') cities.select(e.target)
    else if(e.target.closest('.week')) week=Number(e.target.value)
    else return
    remember()
    draw()
    if(e.target.closest('.week')) focusView('.week select')
    else if(e.target.name) focusView(`select[name="${e.target.name}"]`)
  }
  drawer.el.onchange=e=>{
    if(e.target.name==='position') showPosition(e.target.value)
  }
  if(win?.history.state?.demo && win.history.state.page===page) restore()
  else {remember();draw();drawn=true}
  win?.addEventListener('popstate',restore)
  return ()=>{
    win?.removeEventListener('popstate',restore)
    notices.stop()
    stopWatching?.()
    main.ownerDocument?.removeEventListener('pointerdown',dismissMenu)
    drawer.remove()
    if(gear){gear.hidden=true;gear.onclick=null}
    main.onkeydown=main.onfocusout=main.oninput=main.onclick=main.onchange=null
  }
}

export function cityStats(index,pos,period=0) {
  const weeks=Array.from({length:7},(_,i)=>performanceFor(index,i+1,pos))
  const played=weeks.slice(0,current).filter(w=>w.score!=null)
  const points=period?weeks[period-1].score:played.length?played.reduce((sum,w)=>sum+w.score,0):null
  const key=options()[pos]
  const counted=amounts(key,period?[weeks[period-1]]:played)
  const amount=counted.map(a=>formatAmount(a.category,a.value)).join(' · ')||'—'
  const shortAmounts=counted.map(a=>key==='flex'?a.short+' '+categoryName[a.category]:a.short)
  const projAmount=weeks[(period||nextWeek)-1].projectedValue
  // A live week is only part of a week, so averages and comparisons leave it out.
  const full=weeks.slice(0,settled).filter(w=>w.score!=null)
  const gaps=full.filter(w=>w.projected!=null).map(w=>w.score-w.projected)
  const versus={weeks:gaps.length,wins:gaps.filter(g=>g>0).length,margin:gaps.length?Math.round(gaps.reduce((a,b)=>a+b,0)/gaps.length):null}
  const proj=weeks[(period||nextWeek)-1].projected
  return {index,weeks,points,amount,shortAmounts,versus,
    shortProj:projAmount==null?'':formatShort(key,projAmount),
    avg:period?points:full.length?Math.round(full.reduce((sum,w)=>sum+w.score,0)/full.length):null,proj,
    diff:points==null||proj==null?null:points-proj}
}

function cityCenter(art,previewWeek,saved,persist) {
  let pos=0, period=0, sort='points', tab='Leaders', query='', transaction=null
  let priority=saved.priority, message=''
  const claims=[...saved.claims], dropped=new Set(saved.dropped)
  const owner=i=>futureRoster.includes(i)?0:rosters.findIndex((r,id)=>id>0&&r.includes(i))
  const waiver=i=>dropped.has(i)||[33,35,37,39].includes(i)
  const status=i=>owner(i)>=0?esc(teams[owner(i)]):waiver(i)?'Waivers':'Free agent'
  const pending=i=>claims.some(c=>c.add===i)
  const action=(name,label,attrs='')=>`<button data-action="${name}" ${attrs}>${label}</button>`
  const name=cityName
  const profileLink=i=>`<button class="city-link" data-profile="${i}" data-pos="${pos}">${art(catalog[i].art)}<div>${name(i)} <small>${catalog[i].state}</small><small>${status(i)}</small></div></button>`
  function offer(i) {
    if(owner(i)>=0) return ''
    return pending(i)?action('queue','Pending'):action('offer',waiver(i)?'Claim':'+ Add',`data-id="${i}"`)
  }
  const sortable=()=>period?['points','proj','diff']:['points','avg','proj']
  function ranked(){
    const by=sortable().includes(sort)?sort:'points'
    return catalog.map((_,i)=>cityStats(i,pos,period)).sort((a,b)=>(b[by]??-Infinity)-(a[by]??-Infinity)||a.index-b.index).map((s,j)=>({...s,rank:s[by]==null?'—':j+1}))
  }
  // Each number column, with its weather amount underneath.
  const signed=n=>n>0?'+'+format(n):format(n)
  const columns={
    points:{label:()=>'Pts',cell:s=>format(s.points)+s.shortAmounts.map(a=>`<small>${a}</small>`).join('')},
    avg:{label:()=>'Avg',cell:s=>format(s.avg)},
    proj:{label:()=>`W${period||nextWeek} proj`,cell:s=>format(s.proj)+(s.shortProj?`<small>${s.shortProj}</small>`:'')},
    diff:{label:()=>'+/−',cell:s=>signed(s.diff)}
  }
  function headings(){
    const by=sortable().includes(sort)?sort:'points'
    return `<div class="prow headings"><small>#</small><small>City</small>${sortable().map(key=>action('sort',columns[key].label(),`data-sort="${key}" aria-pressed="${key===by}" aria-label="Sort by ${{points:'points',avg:'average points',proj:'projected points',diff:'points above projection'}[key]}"`)).join('')}<span></span></div>`
  }
  function rows(){
    return ranked().map(s=>{
      const i=s.index
      if(tab!=='Leaders' && owner(i)>=0 || tab==='Waivers'&&!waiver(i)) return ''
      if(!(name(i)+' '+catalog[i].state).toLowerCase().includes(query.toLowerCase())) return ''
      return `<div class="prow"><small>${s.rank}</small>${profileLink(i)}${sortable().map(key=>`<span class="col-${key}">${columns[key].cell(s)}</span>`).join('')}<div>${offer(i)}</div></div>`
    }).join('')||'<p>No matching cities.</p>'
  }
  function filters(){
    const lineup=new Set(keys()), all=options().map((key,i)=>({key,i,...categories().find(c=>c.key===key)}))
    const group=(label,list)=>`<optgroup label="${label}">${list.map(c=>`<option value="${c.i}" ${pos===c.i?'selected':''}>${c.label}</option>`).join('')}</optgroup>`
    return `<div class="tools"><input type="search" aria-label="Search cities" placeholder="Search cities" value="${esc(query)}">
      <select aria-label="Position" name="position">${group('Lineup positions',all.filter(c=>lineup.has(c.key)))}${group('Other weather',all.filter(c=>!lineup.has(c.key)))}</select>
      <select aria-label="Scoring period" name="period">${['Season',...Array.from({length:current},(_,i)=>'Week '+(i+1))].map((t,i)=>`<option value="${i}" ${i===period?'selected':''}>${t}</option>`).join('')}</select></div>
      <p class="describe">${all[pos].describe.replace(/\.$/,'')}. ${period?'':averageNote}</p>`
  }
  function wire(){
    return `<h3>My claims · ${claims.length}<small>Priority ${priority} of 8</small></h3>
    ${claims.map(({add,drop},j)=>`<div class="claim"><b>${j+1}</b><div>+ ${name(add)}<small>Drop ${name(drop)}</small></div>${j?action('up','↑',`data-id="${j}" aria-label="Move claim up"`):''}${action('cancel','Cancel',`data-id="${j}"`)}</div>`).join('')}
    <p>Wednesday · 3 AM ET · Rolling priority. Simulate processing now without competing claims. Moves apply from Week 5.</p>
    ${claims.length?action('process','Process claims','class="process"'):''}`
  }
  function dropReason(add,drop){
    const slot=futureRoster.indexOf(drop)
    if(slot<0 || owner(add)>=0) return 'Roster changed'
    const key=keys()[slot]
    return key && eligible(name(add),key).reason
  }
  // Choose a city to drop for one that is being added or claimed.
  function picker(add,id){
    return `<h3 ${id?`id="${id}" tabindex="-1"`:''}>${waiver(add)?'Claim':'Add'} ${name(add)}</h3><p>Choose a city to drop from ${esc(teams[0])} for Week 5. ${waiver(add)?'This queues a waiver claim.':'This immediately updates your next lineup.'}</p>
      ${futureRoster.map((i,j)=>{
        const reason=dropReason(add,i)
        return action('drop',`${labels()[j]} · ${name(i)} <span>${reason||'Drop'}</span>${reason?'':preview(previewWeek(),[[add,j]])}`,`class="drop" data-id="${i}" ${reason?'disabled':''}`)
      }).join('')}`
  }
  // Add or claim a city. Returns what happened, or nothing if the move isn't allowed.
  function move(add,drop){
    if(dropReason(add,drop)) return ''
    if(waiver(add)){
      claims.push({add,drop,week:current+1,at:Date.now()})
      persist()
      return 'Claim queued for '+name(add)+'.'
    }
    acquire(add,drop,'add')
    persist()
    return name(add)+' replaces '+name(drop)+' in Week 5.'
  }
  function content(){
    if(transaction!==null) return action('close','‹ Cancel','class="back"')+picker(transaction)
    return `<div class="subnav">${['Leaders','Available','Waivers'].map(t=>action('tab',(t==='Leaders'?'All':t)+(t==='Waivers'&&claims.length?' ('+claims.length+')':''),`data-tab="${t}" aria-pressed="${tab===t}"`)).join('')}</div>
    ${tab==='Waivers'?wire():''}
    ${filters()}
    ${headings()}
    <div id="pool">${rows()}</div>`
  }
  function acquire(add,drop,type){
    futureRoster[futureRoster.indexOf(drop)]=add
    dropped.add(drop)
    transactions.post(type,{add,drop,week:current+1})
    for(let i=claims.length-1;i>=0;i--) if(claims[i].drop===drop){
      const [claim]=claims.splice(i,1)
      transactions.post('claim-lost',{...claim,reason:`${name(drop)} was already dropped`})
    }
  }
  return {
    html:()=>`<section class="pool cities-page">${message?`<p role="status">${message}</p>`:''}${content()}</section><p class="demo-note">${movesNote()}</p>`,
    claims:()=>[...claims],
    state:()=>({claims:[...claims],dropped:[...dropped],priority}),
    clear(){claims.length=0;dropped.clear();priority=3;message='';transaction=null},
    status,offer,picker,move,
    view:()=>({pos,tab,period,sort,query}),
    availability:i=>({label:status(i),available:owner(i)<0}),
    restore(view){
      ({pos,tab,period,sort='points',query}=view)
      if(!options()[pos]) pos=0
      transaction=null
      message=''
    },
    browse(){transaction=null;message=''},
    resetPosition(){pos=0},
    select(el){if(el.name==='position') pos=Number(el.value);else period=Number(el.value)},
    filter(value,root){query=value;root.querySelector('#pool').innerHTML=rows()},
    act(data){
      const i=Number(data.id)
      message=''
      switch(data.action){
        case 'sort':sort=data.sort;break
        case 'tab':tab=data.tab;query='';break
        case 'queue':transaction=null;tab='Waivers';query='';break
        case 'offer':transaction=i;break
        case 'close':transaction=null;break
        case 'drop':{
          if(transaction===null) break
          const claim=waiver(transaction), result=move(transaction,i)
          if(!result) break
          if(claim) tab='Waivers'
          message=result
          transaction=null;query='';break
        }
        case 'up':claims.splice(i-1,0,claims.splice(i,1)[0]);persist();break
        case 'cancel':claims.splice(i,1);persist();break
        case 'process':{
          const won=[], skipped=[]
          while(claims.length){
            const claim=claims.shift(), {add,drop}=claim
            const reason=dropReason(add,drop)
            if(reason){
              skipped.push(name(add))
              transactions.post('claim-lost',{...claim,reason})
              continue
            }
            acquire(add,drop,'waiver')
            won.push(name(add))
          }
          if(won.length) priority=8
          message='Week 5 additions: '+(won.join(', ')||'none')+'. Claims using the same drop were cleared.'
          if(skipped.length) message+=' Ineligible after lineup changes: '+skipped.join(', ')+'.'
          persist()
        }
      }
      return 'Cities'
    }
  }
}
