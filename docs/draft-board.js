// Pick indices are chronological. Columns stay in join order on reverse rounds.
export function draftRounds({size,slots,picks,turn,me}) {
  return slots.map((_,round)=>Array.from({length:size},(_,team)=>{
    const index=round*size+(round%2?size-1-team:team)
    return {team,index,pick:picks[index],mine:team===me,
      current:turn!=null && index===picks.length,
      next:turn!=null && index===picks.length+1}
  }))
}

export function draftBoard(g,{colors,esc,art}) {
  const rounds=draftRounds(g)
  const cells=rounds.flat()
  const next=cells.find(c=>c.next)
  const mine=cells.find(c=>c.mine&&!c.pick)
  const wait=mine && mine.index-g.picks.length
  const cities=new Map(g.cities.map(c=>[c.name,c]))
  const manager=i=>esc(g.teams[i])+(i===g.me?' (you)':'')
  function tile({index,pick,current,next,mine,team}) {
    const city=cities.get(pick?.city)
    const label=pick?esc(pick.city):current?'On the clock':next?'Up next':''
    return `<td class="${mine?'mine ':''}${pick?'picked':current?'now':next?'next':''}" style="--team:${colors[team]}"${current?' aria-current="step"':''}>
      ${city?`<span aria-hidden="true" class="pick-art">${art(city.art)}</span>`:''}<small>#${index+1}${city?' · '+esc(city.state):''}</small><b>${label}</b></td>`
  }
  return `<section class="snake">
    <div class="snake-info"><h2>${g.complete?'Final draft board':'Draft board'}</h2>
    <div>${g.complete?g.picks.length+' picks made':
      next?`<span>Up next <b>${next.mine?'You':manager(next.team)} · #${next.index+1}</b></span>`:'Last pick underway'}
    <span>My picks <b>${g.picks.filter(p=>p.team===g.me).length}/${rounds.length}</b></span>
    ${wait?`<span>Your turn in <b>${wait} ${wait===1?'pick':'picks'}</b></span>`:''}</div>
    <button class="secondary" data-jump="mine">My column</button>
    ${g.complete?'':'<button class="secondary" data-jump="now">Current pick</button>'}</div>
    <div class="snake-scroll" tabindex="0" role="region" aria-label="Scrollable snake draft board">
    <table aria-label="Picks by round and manager" style="min-width:${56+g.size*126}px">
    <thead><tr><th scope="col">Round</th>${g.teams.map((_,i)=>`<th scope="col" style="--team:${colors[i]}" class="${i===g.me?'mine':''}">${manager(i)}</th>`).join('')}</tr></thead>
    <tbody>${rounds.map((row,i)=>`<tr><th scope="row"><span class="draft-sr">Round </span>${i+1} <span aria-hidden="true">${i%2?'←':'→'}</span><span class="draft-sr">${i%2?'right to left':'left to right'}</span></th>${row.map(tile).join('')}</tr>`).join('')}</tbody>
    </table></div></section>`
}

export function revealPick(root,target) {
  const box=root.querySelector('.snake-scroll')
  if(!box) return
  const cell=target==='mine' ? box.querySelector('td.mine:not(.picked)') || box.querySelector('td.mine')
    : box.querySelector(target==='last'?'tbody tr:last-child td':'td.now')
  if(!cell) return
  const header=box.querySelector('thead')
  const corner=box.querySelector('th')
  box.scrollLeft=cell.offsetLeft-(box.clientWidth+corner.offsetWidth-cell.offsetWidth)/2
  box.scrollTop=cell.offsetTop-(box.clientHeight+header.offsetHeight-cell.offsetHeight)/2
}

export function turnMessage(g) {
  if (!g.started) return ''
  const last=g.picks.at(-1)
  const made=last?`${last.team===g.me?'You':g.teams[last.team]} drafted ${last.city}. `:''
  return made+(g.complete?'Draft complete.':g.turn===g.me?'Your pick.':g.teams[g.turn]+' is on the clock.')
}

export function pickList(g,personal,{art,esc}) {
  const items=personal ? draftRounds(g).map(row=>row[g.me])
    : g.picks.map((pick,index)=>({pick,index})).reverse()
  if(!items.length) return '<p>No picks yet.</p>'
  const cities=new Map(g.cities.map(c=>[c.name,c]))
  return `<ol class="pick-list">${items.map(({pick,index,current,next})=>{
    const city=cities.get(pick?.city)
    const label=pick?esc(pick.city):current?'Your pick':next?'Up next':'Upcoming'
    return `<li><span>R${Math.floor(index/g.size)+1} · #${index+1}</span>
      ${city?`<span aria-hidden="true">${art(city.art)}</span>`:''}
      <div><b>${label}</b>${city?`<small>${esc(city.state)} · ${esc(city.region)}</small>`:''}</div>
      ${personal?'':`<span>${pick.team===g.me?'You':esc(g.teams[pick.team])}</span>`}</li>`
  }).join('')}</ol>`
}
