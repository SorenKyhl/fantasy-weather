import {esc} from './identity.js'
import {current,dates,inProgress,eligible} from './scoring/replay.js'

const editable=week=>Number.isInteger(week)&&week>current&&week<=dates.length

export function teamPage({recordMove,changed,undoMoves,note,preview,teams,roster,lineup,total,games,labels,format,art,identity,record,falling=()=>''}){
  function blocked(players,a,b){
    for(const [from,to] of [[a,b],[b,a]]){
      if(to===players.length-1) continue
      const result=eligible(players[from].city.name,players[to].key)
      if(!result.ok) return result.reason
    }
  }

  function html(week,rank){
    const players=lineup(0,week)
    const opponent=games(week).find(pair=>pair.includes(0)).find(id=>id!==0)
    const open=editable(week)
    const state=week===current&&inProgress?'Live':'Final'
    const score=id=>open?'':format(total(id,week))+' pts · '
    const positions=labels()
    function row(p,i){
      const reason=i===players.length-1?'':
        eligible(p.city.name,p.key).reason
      return `<div class="team-row">
        <button class="city-link" data-profile="${p.index}" data-pos="${p.pos}">${art(p.city.art)}
          <div><small>${positions[i]}</small>${p.city.name} ${p.city.state}<small>${reason||(open?p.projReading:p.reading)}</small>${falling(i,week)}</div>
        </button>
        <div class="team-points">${open?format(p.projected):format(p.score)}<small>${open?'Projected':'Proj '+format(p.projected)}</small></div>
        ${open?`<button class="secondary" data-swap="${i}" aria-label="Swap ${p.city.name}, ${positions[i]}">Swap</button>`:''}
      </div>`
    }
    return `<section class="pool team-page">
      <div class="team-summary">
        ${identity.badge(0)}<div><b>${esc(teams[0])}</b><small>Rank ${rank} of ${teams.length} · ${record(0)}</small></div>
        <div class="team-actions">${identity.editButton}<button class="secondary" data-action="queue">Waivers</button></div>
      </div>
      <p class="identity-status" role="status"></p>
      <button class="team-opponent" data-focus="0">vs ${esc(teams[opponent])} (${record(opponent)}) <span>${score(opponent)}Proj ${format(total(opponent,week,'projected'))} ›</span></button>
      <div class="team-lock" role="status">${open?`<span>Swaps apply to Weeks ${current+1}–${dates.length}. ${note()}</span>${changed()?' <button class="secondary" data-lineup="undo">Undo all moves</button>':''}`:
        `${state} · Lineup locked <button data-week="${current+1-week}">Edit Week ${current+1}</button>`}</div>
      <h3>Starters <span>${score(0)}Proj ${format(total(0,week,'projected'))}</span></h3>
      ${players.slice(0,-1).map(row).join('')}
      <h3>Bench <small>Flex · Excluded from total</small></h3>${row(players.at(-1),players.length-1)}
      <dialog aria-labelledby="swap-title" class="team-dialog"></dialog>${identity.dialog}
    </section>`
  }

  function act(main,week,data,draw){
    if(!editable(week)) return
    if(data.lineup){
      const dialog=main.querySelector('.team-dialog')
      if(data.lineup==='undo'){
        dialog.innerHTML=`<h3 id="swap-title">Undo all moves? <button class="secondary" data-close="true">Cancel</button></h3>
          <p>Restores your original roster and lineup for Weeks ${current+1}–${dates.length} and clears pending claims. Locked weeks keep their lineups.</p>
          <button class="drop" data-lineup="restore">Restore original roster</button>`
        dialog.showModal()
      } else {
        dialog.close()
        undoMoves()
        draw()
        main.querySelector('h1').focus()
        main.querySelector('.team-lock span').textContent=`Original roster restored for Weeks ${current+1}–${dates.length}.`
      }
      return
    }
    const players=lineup(0,week), positions=labels()
    const a=Number(data.swap)
    if(!players[a]) return
    const dialog=main.querySelector('.team-dialog')
    const name=i=>players[i].city.name
    if(data.with===undefined){
      dialog.innerHTML=`<h3 id="swap-title">Swap ${name(a)} <button class="secondary" data-close="true">Cancel</button></h3>
        <p>Choose a city to trade places with ${name(a)} for Weeks ${current+1}–${dates.length}.</p>
        ${players.map((p,b)=>{
          if(a===b) return ''
          const reason=blocked(players,a,b)
          return `<button class="drop" data-swap="${a}" data-with="${b}" ${reason?'disabled':''}>${positions[b]} · ${name(b)}${reason?`<small>${reason}</small>`:preview(week,[[p.index,a],[players[a].index,b]])}</button>`
        }).join('')}`
      dialog.showModal()
      return
    }
    const b=Number(data.with)
    if(!players[b]||a===b||blocked(players,a,b)) return
    dialog.close()
    roster[a]=players[b].index
    roster[b]=players[a].index
    recordMove?.('swap',`moved ${name(b)} to ${positions[a]} and ${name(a)} to ${positions[b]}`)
    draw()
    main.querySelector(`[data-swap="${a}"]`).focus()
    main.querySelector('.team-lock span').textContent=`${name(b)} → ${positions[a]} · ${name(a)} → ${positions[b]} · Weeks ${current+1}–${dates.length}. ${note()}`
  }
  return {html,act}
}
