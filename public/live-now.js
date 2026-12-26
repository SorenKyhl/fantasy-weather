// What is falling at the scoring stations right now, from their airport reports.
// Separate from scoring: nothing here reads or changes points, standings or projections.
//
// One Iowa Environmental Mesonet request covers every station. The National Weather
// Service API carries the same reports, but needs a request per station and often
// leaves the description blank while snow is falling.
//
// Amounts are left out on purpose. The day's running precipitation did not match the
// hourly reports, gauges misread or fail in snow, and no report carries new snowfall.
import {mondayOf} from './scoring/index.js'
import {esc} from './identity.js'
import {catalog} from './cities.js'
import {localDate} from './forecast.js'

const MINUTE=60000
export const RECHECK=10*MINUTE
export const FRESH_FOR=90*MINUTE // most stations report hourly, a little late
const URL_='https://mesonet.agron.iastate.edu/api/1/currents.json?'

// 'KBUF' is BUF at the Mesonet. Alaska and Hawaii keep all four letters.
const shortId=icao=>icao.replace(/^K/,'')

// Present weather codes, such as '-SN BLSN' or '+TSRA BR'. Returns null when nothing is
// falling. Weather nearby (VC) and snow the wind picks up (BL, DR) do not count.
export function falling(codes){
  const groups=String(codes??'').split(/\s+/).filter(code=>code && !/^[+-]?(VC|BL|DR)/.test(code))
    .map(code=>/^([+-]?)(?:MI|PR|BC|SH|TS|FZ)*((?:DZ|RA|SN|SG|PL|GR|GS|UP)+)$/.exec(code)).filter(Boolean)
  if(!groups.length) return null
  const types=new Set(groups.flatMap(group=>group[2].match(/../g)))
  const has=(...list)=>list.some(type=>types.has(type))
  const freezing=/(^|\s)[+-]?FZ(RA|DZ)/.test(codes)
  // Official snowfall includes sleet. Hail and unidentified precipitation only count as water.
  const snow=has('SN','SG','PL')
  const names=[has('SN','SG')&&'snow',has('PL')&&'sleet',freezing?'freezing '+(has('RA')?'rain':'drizzle'):has('RA')?'rain':has('DZ')&&'drizzle',has('GR','GS')&&'hail'].filter(Boolean)
  const strength={'-':'light ','+':'heavy ','':''}[groups[0][1]]
  const label=strength+(names.join(' and ')||'precipitation')
  return {label:label[0].toUpperCase()+label.slice(1),snow}
}

// Whether what is falling can score in a slot. Rain counts all precipitation, melted
// snow included. Temperature scores a daily average, which one report can't show.
export function counts(sky,key){
  if(!sky) return false
  return key==='rain'||key==='flex'||['snow','snowBelt','sunBelt'].includes(key)&&sky.snow
}

// Station reports by four-letter id. The Mesonet also lists river gauges under the same ids.
export function parseReports(body,icaos){
  if(!Array.isArray(body?.data)) throw Error('Unreadable station reports')
  const ids=new Map(icaos.map(icao=>[shortId(icao),icao])), reports=new Map()
  for(const row of body.data){
    const icao=ids.get(row.station), at=Date.parse(row.utc_valid), date=String(row.local_valid).slice(0,10)
    if(!icao || !/_ASOS$/.test(row.network) || !Number.isFinite(at) || !/^\d{4}-\d\d-\d\d$/.test(date)) continue
    reports.set(icao,{at,date,sky:falling(row.wxcodes)})
  }
  if(!reports.size) throw Error('No station reports')
  return reports
}

// Keep the last good reports when a request fails. They drop out as they go stale.
export function stationReports(stations,get=url=>fetch(url,{signal:AbortSignal.timeout(15000)}),now=Date.now){
  const icaos=new Map(stations.filter(s=>s.nwsCli).map(s=>[s.city,s.nwsCli]))
  const url=URL_+[...icaos.values()].map(icao=>'station='+shortId(icao)).join('&')
  let reports=new Map(), checked=-Infinity, pending=null, loaded=false
  async function load(){
    checked=now()
    try{
      const response=await get(url)
      if(!response.ok) throw Error('HTTP '+response.status)
      reports=parseReports(await response.json(),[...icaos.values()])
    }catch{ /* The page says so once the last good reports are stale. */ }
    loaded=true
  }
  return {
    refresh(){
      if(!pending && now()-checked<RECHECK) return Promise.resolve()
      return pending??=load().finally(()=>{pending=null})
    },
    loaded:()=>loaded,
    // The city's latest report, or null when it has none from the last 90 minutes.
    at(city){
      const report=reports.get(icaos.get(city))
      return report && Math.abs(now()-report.at)<=FRESH_FOR?report:null
    }
  }
}

const glyph=snow=>`<svg aria-hidden="true" viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="${
  snow?'M12 2v20M3.3 7l17.4 10M3.3 17 20.7 7':'M12 3q6 7 6 11a6 6 0 0 1-12 0q0-4 6-11Z'}"/></svg>`
const clock=at=>`<time datetime="${new Date(at).toISOString()}">${new Date(at).toLocaleTimeString('en-US',{hour:'numeric',minute:'2-digit',timeZoneName:'short'})}</time>`
const chip=(sky,text)=>`<span class="now ${sky.snow?'snow':'rain'}">${glyph(sky.snow)}${text}</span>`

// Views of the reports for one league. Each is a <span data-now> that update() can
// refill in place, so new reports never redraw the page or move focus.
//
//   weeks            Monday dates of the league's weeks
//   replaying        true when the league shows a past week, which has no "now"
//   lineup(id,week)  that week's players, bench last
//   eligible(city,key)
export function liveNow({reports,weeks,replaying,teams,labels,lineup,eligible}){
  const weekOf=report=>weeks.indexOf(mondayOf(report.date))+1
  const canScore=(city,key)=>key==='flex'||key!=='temperature'&&eligible(city,key).ok
  // A report belongs to the week of the station's own date, so Sunday night and
  // Monday morning land in the right matchup.
  function entry({city,key},week){
    const report=replaying||!canScore(city.name,key)?null:reports.at(city.name)
    return report && weekOf(report)===week && counts(report.sky,key)?report:null
  }
  const starters=(id,week)=>lineup(id,week).slice(0,-1)
    .map((p,i)=>({city:p.city.name,slot:labels()[i],report:entry(p,week)})).filter(s=>s.report)

  // The matchup panel is redrawn often, so remember whether the manager opened it.
  let opened=false
  const keep=root=>{
    const panel=root?.querySelector?.('details.now-panel')
    if(panel) opened=panel.open
  }
  const views={
    city(id,pos,week){
      const report=entry(lineup(id,week)[pos],week)
      return report?chip(report.sky,report.sky.label+'<span class="sr"> now</span>'):''
    },
    // A count beside a team, for tight lists.
    team(id,week){
      const list=starters(id,week)
      if(!list.length) return ''
      return chip({snow:list.some(s=>s.report.sky.snow)},`${list.length}<span class="sr"> starter${list.length===1?'':'s'} with rain or snow now</span>`)
    },
    cities(id,week){
      const list=starters(id,week)
      if(!list.length) return ''
      return `<span class="sr">${esc(teams[id])}, falling now: </span>`+list.map(s=>chip(s.report.sky,s.city+`<span class="sr"> ${s.report.sky.label.toLowerCase()}. </span>`)).join('')
    },
    // Explains the marks beside teams, when there are any.
    key(week){
      return teams.some((_,id)=>starters(id,week).length)?`<span class="now-key">${glyph(true)}${glyph(false)} Snow or rain falling now for a starter. Unofficial, not yet scored.</span>`:''
    },
    profile(index){
      const report=replaying?null:reports.at(catalog[index].name)
      return report?.sky?`<div class="now-city">${chip(report.sky,report.sky.label+' now')}<small>Unofficial station report, ${clock(report.at)}. Points wait for the official daily report.</small></div>`:''
    },
    matchup(a,b,week){
      if(replaying) return ''
      const today=weekOf({date:localDate('America/Chicago')})
      const note=text=>`<p class="now-quiet">${text}</p>`
      const players=[a,b].flatMap(id=>lineup(id,week).slice(0,-1)).filter(p=>canScore(p.city.name,p.key))
      const current=players.map(p=>reports.at(p.city.name)).filter(report=>report && weekOf(report)===week)
      if(!current.length) return week!==today?'':note(reports.loaded()?'Live station reports are unavailable right now. Scores are not affected.':'Checking live station reports…')
      const sides=[a,b].map(id=>({id,list:starters(id,week)}))
      const silent=players.map(p=>p.city.name).filter(name=>!reports.at(name))
      const missing=silent.length?` No current report: ${silent.join(', ')}.`:''
      const falls=sides.flatMap(side=>side.list)
      // One collapsed line: what is falling, with the detail a tap away.
      const panel=(summary,body)=>`<details class="now-panel" ${opened?'open':''}><summary><b>Falling now</b><small>Unofficial</small><span class="now-sum">${summary}</span></summary>${body}</details>`
      if(!falls.length) return panel(`No rain or snow${silent.length?` · ${silent.length} not reporting`:''}`,
        `<p>No rain or snow falling at rain, snow or flex starters’ stations.${missing}</p>`)
      const melted=sides.some(({list})=>list.some(s=>s.report.sky.snow && s.slot.startsWith('Rain')))
      const summary=falls.length===1?`${falls[0].city} · ${falls[0].report.sky.label}`:
        `${falls.length} starters · ${falls.map(s=>s.city).join(', ')}`
      return panel(summary,`<div>${sides.map(({id,list})=>`<div><h4>${esc(teams[id])}</h4>${list.length?`<ul role="list">${list.map(({city,slot,report})=>
          `<li><b>${city}</b>${chip(report.sky,report.sky.label)}<small>${slot} · ${clock(report.at)}</small></li>`).join('')}</ul>`:'<p>Nothing falling</p>'}</div>`).join('')}</div>
        <p>Airport station reports, not yet scored. Official totals usually arrive overnight and decide the points.${melted?' Snow counts as melted water in rain slots.':''}${missing}</p>`)
    }
  }
  const fill=name=>{
    const [view,...args]=name.split(':')
    return views[view](...args.map(Number))
  }
  return {
    slot:(...parts)=>`<span data-now="${parts.join(':')}">${fill(parts.join(':'))}</span>`,
    keep,
    update(root){
      keep(root)
      for(const el of root?.querySelectorAll?.('[data-now]')??[]){
        const html=fill(el.dataset.now), next=el.cloneNode(false)
        next.innerHTML=html
        // Leave unchanged views alone, so the manager keeps their place.
        if(next.innerHTML===el.innerHTML) continue
        const focused=el.contains(el.ownerDocument.activeElement)
        el.innerHTML=html
        if(focused) el.querySelector('summary')?.focus({preventScroll:true})
      }
    }
  }
}

// Check while the page is visible. refresh() decides whether a request is due. The
// minute tick also clears reports as they go stale.
export function watchReports(reports,onChange,win){
  const check=()=>{
    if(win.document.hidden) return
    reports.refresh().then(onChange)
  }
  const timer=win.setInterval(check,MINUTE)
  win.document.addEventListener('visibilitychange',check)
  check()
  return ()=>{
    win.clearInterval(timer)
    win.document.removeEventListener('visibilitychange',check)
  }
}
