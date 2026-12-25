// League activity: results and highlights derived from scored weeks, plus the
// transactions managers make in this session.
//
// Event convention, shared with notifications:
//   {id,type,week,teamId,text,href}. Ids are stable, e.g. result:<week>:<teamId>.
//   New transactions fire a window CustomEvent 'fw:league-event' with that detail.
export const LEAGUE_EVENT='fw:league-event'
const HREF='#activity'

// Completed weeks only. Derived on demand, so scoring changes never leave stale results.
export function resultEvents({weeks,games,total,lineup,labels,teams,format}){
  const events=[]
  for(let week=weeks;week>=1;week--){
    const scored=games(week).filter(pair=>pair.every(id=>total(id,week)!=null))
    if(!scored.length) continue
    const add=(type,key,teamId,extra)=>events.push({id:`${type}:${week}:${key}`,type,week,teamId,href:HREF,...extra})
    for(const pair of scored){
      const [win,lose]=total(pair[1],week)>total(pair[0],week)?pair.toReversed():pair
      const tied=total(win,week)===total(lose,week)
      // Keyed by the first team in the pairing, which is always the user in their own game.
      add('result',pair[0],pair[0],{teams:pair,badge:win,
        text:tied?`${teams[win]} and ${teams[lose]} tied`:`${teams[win]} beat ${teams[lose]}`,
        context:`${format(total(win,week))} – ${format(total(lose,week))}`})
    }
    const ids=scored.flat(), high=Math.max(...ids.map(id=>total(id,week)))
    const leaders=ids.filter(id=>total(id,week)===high)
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

// In-memory like the demo roster: a reload resets both together.
export function transactionLog({teams,cityName}){
  const events=[]
  return {
    events:()=>[...events],
    post(type,{add,drop,week,teamId=0,reason}){
      const at=Date.now()
      const lost=type==='claim-lost', team=teams[teamId]
      const event={id:`${type}:${week}:${teamId}:${add}-${drop}:${at}`,type,week,teamId,href:HREF,
        text:lost?`Claim for ${cityName(add)} was unsuccessful`:
          type==='waiver'?`${team} claimed ${cityName(add)} off waivers`:`${team} added ${cityName(add)}`,
        context:lost?reason:`Dropped ${cityName(drop)}`,
        teams:[teamId],badge:teamId,city:add,at,private:lost}
      events.unshift(event)
      const target=globalThis.window
      if(target?.dispatchEvent){
        const {id,text,href}=event
        target.dispatchEvent(new CustomEvent(LEAGUE_EVENT,{detail:{id,type,week,teamId,text,href}}))
      }
    }
  }
}

const filters={
  All:()=>true,
  Results:e=>e.type==='result',
  Moves:e=>['add','waiver','claim-lost'].includes(e.type),
  Highlights:e=>['high-score','top-city'].includes(e.type)
}
const day=ms=>new Date(ms).toLocaleDateString('en-US',{month:'short',day:'numeric',timeZone:'UTC'})
const stamp=at=>`<time datetime="${new Date(at).toISOString()}">${new Date(at).toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'})}</time>`

export function activityPage({teams,badge,cityName,dates,liveWeek,cityPos,results,moves,claims}){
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
    const move=e.at!=null
    const links=(e.city==null?'':profile(e.city,e.pos??cityPos()))+
      (move?e.private?'':`<button class="secondary" data-page="Team" data-at="${e.week}" aria-label="View Week ${e.week} lineup">Lineup</button>`:
      e.type==='top-city'?'':`<button class="secondary" data-focus="${e.teamId}" data-at="${e.week}" aria-label="View Week ${e.week} matchup: ${e.text}">Matchup</button>`)
    const meta=move?`${stamp(e.at)} · ${e.private?'For':'Starts'} Week ${e.week} ${e.private?only:''}`:`Week ${e.week}${e.type==='result'?' · Final':''}`
    return row(e.badge,e.text,e.context,meta,links)
  }
  const section=(title,aside,rows)=>rows.length?`<h3>${title} <small>${aside}</small></h3><ul class="events">${rows.join('')}</ul>`:''
  function html(){
    const shown=e=>filters[filter](e) && (team<0 || e.teams.includes(team))
    const pending=['All','Moves'].includes(filter) && team<=0 ? claims() : []
    const recent=moves().filter(shown), scored=results().filter(shown)
    const weeks=[...new Set(scored.map(e=>e.week))]
    const waiting=liveWeek && ['All','Results'].includes(filter)?`<p>Week ${liveWeek} is in progress. Results appear when it’s final.</p>`:''
    const feed=section('Pending claims','Only you can see these',pending.map(c=>
        row(0,`Claim ${cityName(c.add)}`,`Drop ${cityName(c.drop)}`,`${stamp(c.at)} · For Week ${c.week}`,'<button class="secondary" data-action="queue">Manage</button>')))+
      section('Transactions','Resets on reload',recent.map(eventRow))+waiting+
      weeks.map(week=>section('Week '+week,span(week),scored.filter(e=>e.week===week).map(eventRow))).join('')
    const empty=pending.length+recent.length+scored.length?'':`<div class="event-empty"><b>${filter==='Moves'?'No transactions yet':'No activity to show'}</b>
      <p>${filter==='Moves'?team>0?`${teams[team]} hasn’t made any moves.`:'Adds and waiver results will appear here.':'Try another filter or team.'}</p>
      ${filter==='Moves'&&team<=0?'<button data-page="Cities">Browse cities</button>':'<button class="secondary" data-feed="reset">Clear filters</button>'}</div>`
    return `<section class="pool activity">
      <div class="subnav" role="group" aria-label="Activity type">${Object.keys(filters).map(name=>`<button data-feed="${name}" aria-pressed="${filter===name}">${name}</button>`).join('')}</div>
      <div class="tools"><select name="activity-team" aria-label="Team"><option value="-1">All teams</option>${teams.map((name,id)=>`<option value="${id}" ${id===team?'selected':''}>${name}</option>`).join('')}</select></div>
      ${feed}${empty}</section>`
  }
  return {html,
    filter(name){
      if(name==='reset'){filter='All';team=-1}
      else if(Object.hasOwn(filters,name)) filter=name
      return filter
    },
    team(id){team=id}
  }
}
