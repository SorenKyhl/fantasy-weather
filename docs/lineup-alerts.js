// Lineup alerts for one manager's upcoming week: starters who can't score, starters
// with no projection, and swaps that project more points.
//
// Everything comes from the league's own rosters, slot rules and projections. A swap
// lasts for every upcoming week, so it is only suggested when it gains in the week
// being viewed and across all the weeks it would change. That also means following
// suggestions always ends: no week can ask to undo what another week asked for.
// Points are in cents, like lineups and totals.

// Why two slots can't trade cities, or undefined when they can. The last slot is the
// bench, which takes anyone.
export function swapBlock(players,a,b,eligible){
  for(const [from,to] of [[a,b],[b,a]]){
    if(to===players.length-1) continue
    const {ok,reason}=eligible(players[from].city.name,players[to].key)
    if(!ok) return reason||'Ineligible'
  }
}

// `lineup(week)` lists the starters in slot order, then the bench. `performance(city,week,pos)`
// gives a city's projection at another slot. `first` to `last` are the unlocked weeks.
export function lineupAlerts({week,first,last,lineup,performance,eligible,labels}){
  if(!Number.isInteger(week) || week<first || week>last) return []
  const weeks=Array.from({length:last-first+1},(_,i)=>first+i)
  const lineups=new Map(weeks.map(w=>[w,lineup(w)]))
  const players=lineups.get(week), bench=players.length-1

  // How a full swap changes projected totals. Null when it isn't allowed or when an
  // incoming city has no projection to compare.
  function compare(a,b){
    if(swapBlock(players,a,b,eligible)) return null
    let gain=0, span=0, complete=true
    for(const [w,team] of lineups) for(const [slot,from] of [[a,b],[b,a]]){
      if(slot===bench) continue
      const before=team[slot].projected
      const after=performance(team[from].index,w,team[slot].pos).projected
      if(!Number.isFinite(after)) return null
      // Totals leave out a slot without a projection, so filling it adds everything.
      if(!Number.isFinite(before)) complete=false
      const change=after-(before??0)
      span+=change
      if(w===week) gain+=change
    }
    return {a,b,gain,span,complete}
  }
  const best=list=>list.filter(s=>s&&s.gain>0&&s.span>0).sort((x,y)=>y.gain-x.gain||y.span-x.span)[0]??null
  const slots=players.map((_,i)=>i)
  const alert=(kind,slot,swap,extra)=>({kind,week,slot,label:labels[slot],city:players[slot].city.name,index:players[slot].index,
    swap:swap&&{with:swap.b,label:labels[swap.b],city:players[swap.b].city.name,index:players[swap.b].index,gain:swap.gain,span:swap.span},...extra})

  // A replacement can restore a valid lineup even when it projects zero.
  // Rank repairs by the projected total, without claiming a gain over missing data.
  const repair=slot=>slots.filter(b=>b!==slot).map(b=>compare(slot,b))
    .filter(s=>s&&s.gain>=0&&s.span>=0).sort((x,y)=>y.gain-x.gain||y.span-x.span)[0]??null
  const problems=slots.slice(0,bench).flatMap(slot=>{
    const {ok,reason}=eligible(players[slot].city.name,players[slot].key)
    if(ok && Number.isFinite(players[slot].projected)) return []
    return [alert(ok?'projection':'eligibility',slot,repair(slot),{reason})]
  })
  // Fix a broken slot before fine-tuning: both would often want the same bench city.
  if(problems.some(p=>p.swap)) return problems

  // One suggestion at a time. Taking it can change what the next best swap is.
  const worthwhile=list=>best(list.filter(s=>s?.complete))
  const starters=slots.slice(0,bench)
  const upgrade=worthwhile(starters.map(slot=>compare(slot,bench)))
  if(upgrade) return [...problems,alert('upgrade',upgrade.a,upgrade)]
  const trade=worthwhile(starters.flatMap(a=>starters.slice(a+1).map(b=>compare(a,b))))
  return trade?[...problems,alert('position',trade.a,trade)]:problems
}

export function alertsPanel(alerts,{first,last,format}){
  if(!alerts.length) return ''
  const signed=n=>(n>0?'+':'')+format(n)
  const span=swap=>first===last?'':` · ${signed(swap.span)} across Weeks ${first}–${last}`
  const text={
    eligibility:a=>[`${a.city} can’t score at ${a.label}`,a.reason],
    projection:a=>[`${a.city} has no projection at ${a.label}`,'This slot is excluded from your projected total.'],
    upgrade:a=>[`Start ${a.swap.city} over ${a.city}`,`${a.label} · Bench upgrade`],
    position:a=>[`Swap ${a.city} and ${a.swap.city}`,`${a.label} ↔ ${a.swap.label}`]
  }
  function item(a){
    const [title,detail]=text[a.kind](a), {swap}=a
    const problem=a.kind==='eligibility'||a.kind==='projection'
    const fix=swap&&(problem?`Swap with ${swap.city} (${swap.label})`:`<b>${signed(swap.gain)} projected in Week ${a.week}</b>${span(swap)}`)
    return `<li class="lineup-alert${problem?' problem':''}"><div><b>${title}</b><small>${detail}</small>
        <small>${fix||'Check available cities for a replacement.'}</small></div>
      ${swap?`<button class="secondary" data-swap="${a.slot}" data-review="${swap.with}" aria-haspopup="dialog" aria-label="Review swap: ${a.city} and ${swap.city}">Review swap</button>`:
        `<button class="secondary" data-page="Cities" aria-label="Find a city to replace ${a.city}">Find a city</button>`}</li>`
  }
  return `<section class="lineup-alerts" aria-labelledby="lineup-alerts-title"><h3 id="lineup-alerts-title">Lineup alerts <small>Based on projections</small></h3>
    <ul role="list">${alerts.map(item).join('')}</ul></section>`
}
