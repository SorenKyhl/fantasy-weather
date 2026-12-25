import {esc} from './identity.js'

// League activity: results and highlights derived from scored weeks, plus the
// transactions managers make in this session.
//
// Event convention, shared with notifications:
//   {id,type,week,teamId,text,href}. Ids are stable, e.g. result:<week>:<teamId>.
//   New public transactions fire a window CustomEvent 'fw:league-event' with that detail.
//   Pending and unsuccessful claims are private, so they are never broadcast.
//   Text is plain and carries team names as typed. Escape it wherever it enters HTML.
export const LEAGUE_EVENT='fw:league-event'
const HREF='#activity'

// Completed weeks only. Derived on demand, so scoring changes never leave stale results.
export function resultEvents({weeks,games,total,lineup,labels,teams,format}){
  const events=[]
  for(let week=weeks;week>=1;week--){
    const scores=teams.map((_,id)=>total(id,week))
    const scored=games(week).filter(pair=>pair.every(id=>Number.isFinite(scores[id])))
    if(!scored.length) continue
    const add=(type,key,teamId,extra)=>events.push({id:`${type}:${week}:${key}`,type,week,teamId,href:HREF,...extra})
    for(const pair of scored){
      const [win,lose]=scores[pair[1]]>scores[pair[0]]?pair.toReversed():pair
      const tied=scores[win]===scores[lose]
      // Keyed by the first team in the pairing, which is always the user in their own game.
      add('result',pair[0],pair[0],{teams:pair,badge:win,
        text:tied?`${teams[win]} and ${teams[lose]} tied`:`${teams[win]} beat ${teams[lose]}`,
        context:`${format(scores[win])} – ${format(scores[lose])}`})
    }
    const ids=scored.flat(), high=Math.max(...ids.map(id=>scores[id]))
    const leaders=ids.filter(id=>scores[id]===high)
    if(leaders.length===1) add('high-score',leaders[0],leaders[0],{teams:leaders,badge:leaders[0],
      text:`${teams[leaders[0]]} had the week’s highest score`,context:format(high)+' points'})
    const starters=ids.flatMap(id=>lineup(id,week).slice(0,-1).map((p,slot)=>({p,id,slot}))).filter(({p})=>p.score!=null)
    const best=Math.max(...starters.map(({p})=>p.score))
    const top=starters.filter(({p})=>p.score===best)
    if(top.length===1){
      const [{p,id,slot}]=top
      add('top-city',id,id,{teams:[id],badge:id,city:p.index,pos:p.pos,
        text:`${p.city.name} was the top starter for ${teams[id]}`,
        context:`${format(best)} points · ${labels()[slot]} · ${p.reading}`})
    }
  }
  return events
}

// Saved along with the roster it describes (see moves.js).
export function transactionLog({teams,cityName}){
  const events=[]
  function entry({type,add,drop,week,teamId=0,reason,swap},at){
    const lost=type==='claim-lost'
    return {id:`${type}:${week}:${teamId}:${swap?'lineup':add+'-'+drop}:${at}`,type,week,teamId,href:HREF,
      // Read on demand, so renaming a team also renames its earlier moves.
      get text(){
        return lost?`Claim for ${cityName(add)} was unsuccessful`:
          `${teams[teamId]} ${swap || (type==='waiver'?`claimed ${cityName(add)} off waivers`:`added ${cityName(add)}`)}`
      },
      context:swap?'Lineup change':lost?reason:`Dropped ${cityName(drop)}`,
      teams:[teamId],badge:teamId,city:add,drop,at,private:lost,
      record:{type,add,drop,week,teamId,reason,swap,at}}
  }
  return {
    events:()=>[...events],
    // What to save, and how to bring it back without announcing it again.
    records:()=>events.map(e=>e.record),
    restore(records){events.splice(0,events.length,...records.map(r=>entry(r,r.at)))},
    post(type,move){
      const event=entry({...move,type},Date.now())
      events.unshift(event)
      const target=globalThis.window
      if(!event.private && target?.dispatchEvent){
        const {id,week,teamId,text,href}=event
        target.dispatchEvent(new CustomEvent(LEAGUE_EVENT,{detail:{id,type,week,teamId,text,href}}))
      }
    }
  }
}

const filters={
  All:()=>true,
  Results:e=>e.type==='result',
  Moves:e=>['add','waiver','swap','claim-lost'].includes(e.type),
  Highlights:e=>['high-score','top-city'].includes(e.type)
}
const day=ms=>new Date(ms).toLocaleDateString('en-US',{month:'short',day:'numeric',timeZone:'UTC'})
const stamp=at=>`<time datetime="${new Date(at).toISOString()}">${new Date(at).toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'})}</time>`

const moveNames={add:'Free agent',waiver:'Waiver claim',swap:'Lineup change'}

export function activityPage({teams,badge,cityName,cityArt,dates,liveWeek,cityPos,results,moves,claims,kept=()=>false}){
  let filter='All', team=-1
  const span=week=>{
    const start=Date.parse(dates[week-1])
    return `${day(start)} – ${day(start+6*86400000)}`
  }
  const only='<span class="tag">Only you</span>'
  const row=(id,text,context,meta,links)=>`<li class="event">${badge(id)}
    <div><b>${text}</b><small>${context}</small><small>${meta}</small></div><div class="event-links">${links}</div></li>`
  const profile=(city,pos)=>`<button class="secondary" data-profile="${city}" data-pos="${pos}" aria-label="View ${cityName(city)}">City</button>`
  function eventRow(e){
    if(e.at==null){
      const city=e.type==='top-city'
      const target=city?`data-profile="${e.city}" data-pos="${e.pos}"`:`data-focus="${e.teamId}" data-at="${e.week}"`
      return `<li class="event"><button ${target} data-event="${e.id}">${badge(e.badge)}
        <span><b>${esc(e.text)}</b><small>${e.context}</small></span>
        <span>${city?'City':'Matchup'} ›</span></button></li>`
    }
    const links=(e.city==null?'':profile(e.city,cityPos()))+
      (e.private?'':`<button class="secondary" data-page="Team" data-at="${e.week}" aria-label="View Week ${e.week} lineup">Lineup</button>`)
    const meta=`${stamp(e.at)} · ${e.private?'For':'Starts'} Week ${e.week} ${e.private?only:''}`
    return row(e.badge,esc(e.text),esc(e.context),meta,links)
  }
  const section=(title,aside,rows)=>rows.length?`<h3>${title} <small>${aside}</small></h3><ul class="events">${rows.join('')}</ul>`:''
  function html(){
    const shown=e=>filters[filter](e) && (team<0 || e.teams.includes(team))
    const pending=['All','Moves'].includes(filter) && team<=0 ? claims() : []
    const recent=moves().filter(shown), scored=filter==='Moves'?[]:results().filter(shown)
    const weeks=[...new Set(scored.map(e=>e.week))]
    const waiting=liveWeek && ['All','Results'].includes(filter)?`<p>Week ${liveWeek} is in progress. Only final scores appear here.</p>`:''
    const feed=section('Pending claims','Only you can see these',pending.map(c=>
        row(0,`Claim ${cityName(c.add)}`,`Drop ${cityName(c.drop)}`,`${stamp(c.at)} · For Week ${c.week}`,'<button class="secondary" data-action="queue">Manage</button>')))+
      section('Transactions',kept()?'Saved in this browser':'Resets on reload',recent.map(eventRow))+waiting+
      weeks.map(week=>section('Week '+week+' · Final',span(week),scored.filter(e=>e.week===week).map(eventRow))).join('')
    const empty=pending.length+recent.length+scored.length?'':`<div class="event-empty" role="status"><b>${filter==='Moves'?'No transactions yet':'No activity to show'}</b>
      <p>${filter==='Moves'?team>0?`${esc(teams[team])} hasn’t made any moves.`:'Adds and waiver results will appear here.':'Try another filter or team.'}</p>
      ${filter==='Moves'&&team<=0?'<button data-page="Cities">Browse cities</button>':'<button class="secondary" data-feed="reset">Clear filters</button>'}</div>`
    return `<section class="pool activity">
      <div class="activity-tools"><div class="subnav" role="group" aria-label="Activity type">${Object.keys(filters).map(name=>`<button data-feed="${name}" aria-pressed="${filter===name}">${name}</button>`).join('')}</div>
      <select name="activity-team" aria-label="Team"><option value="-1">All teams</option>${teams.map((name,id)=>`<option value="${id}" ${id===team?'selected':''}>${esc(name)}</option>`).join('')}</select></div>
      ${feed}${empty}</section>`
  }
  // The League page's Activity section: the newest public moves, or the latest
  // week's highlights until someone makes one.
  function summary(limit=3){
    const recent=moves().filter(e=>!e.private).slice(0,limit)
    const highlights=recent.length?[]:results().filter(filters.Highlights)
    const latest=highlights.filter(e=>e.week===highlights[0].week)
    const side=(sign,label,city)=>`<button class="move-city ${label.toLowerCase()}" data-profile="${city}" data-pos="${cityPos()}">
      ${cityArt(city)}<span><small>${sign} ${label}</small>${cityName(city)}</span></button>`
    const move=e=>`<li class="move"><div class="move-by">${badge(e.badge)}<span><b>${esc(teams[e.teamId])}</b><small>${moveNames[e.type]}</small></span>${stamp(e.at)}</div>
      ${e.type==='swap'?`<p>${esc(e.text)}</p>`:`<div class="move-cities">${side('+','Added',e.city)}${side('−','Dropped',e.drop)}</div>`}</li>`
    return `<section class="league-section" aria-labelledby="league-activity"><header><h2 id="league-activity">Activity</h2><button class="view-all" data-page="Activity" aria-label="View all activity">View all ›</button></header>
      <div class="activity recent-activity">${recent.length?`<ul class="events">${recent.map(move).join('')}</ul>`:
        `<p>No roster moves yet.${latest.length?` Week ${latest[0].week} highlights:`:''}</p>${latest.length?`<ul class="events">${latest.map(eventRow).join('')}</ul>`:''}`}</div>
    </section>`
  }
  return {html,summary,
    filter(name){
      if(name==='reset'){filter='All';team=-1}
      else if(Object.hasOwn(filters,name)) filter=name
      return filter
    },
    team(id){team=id}
  }
}
