import {current,dates,inProgress} from './scoring/replay.js'

const startDate=new Date(dates[0]+'T00:00:00Z').toLocaleDateString('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})

// The League landing view: where I stand, this week's game and ways into the rest.
// The matchup and standings always describe the league's current week. Only the
// schedule follows the week being browsed.
export function leagueHome({teams,games,total,format,badge,record}){
  function result(pair){
    const [mine,theirs]=pair.map(id=>total(id,current))
    if(mine==null || theirs==null) return 'Waiting for scores'
    const margin=mine-theirs
    if(!margin) return 'Tied'
    const verb=inProgress?(margin>0?'Leading':'Trailing'):(margin>0?'Won':'Lost')
    return `${verb} by ${format(Math.abs(margin))}`
  }

  return function html({table,settled,schedule}){
    const rank=table.findIndex(row=>row.id===0)+1
    const pair=games(current).find(game=>game.includes(0)).toSorted((a,b)=>a-b)
    const open=id=>`data-focus="${id}" data-current="true"`
    // The top four, plus my own row when it falls below them.
    const rows=table.map((row,i)=>({...row,place:i+1})).filter(row=>row.place<=4 || row.id===0)
    return `<div class="grid league-grid league-home"><div class="home-main">
      <section class="home-summary" aria-label="My season">
        <button class="home-team" data-page="Team">${badge(0)}<span>${teams[0]}<small>My team ›</small></span></button>
        <div class="metrics">
          <div><small>Rank</small><b>#${rank} <small>of ${teams.length}</small></b></div>
          <div><small>Record</small><b>${record(0)}</b></div>
          <div><small>Points for</small><b>${format(table[rank-1].points)}</b></div>
        </div>
        <button class="home-rules" data-page="Scoring"><span>${teams.length} teams · ${dates.length} weeks from ${startDate}<small>2 rain, 2 snow, 2 temperature, 1 flex</small></span><b>Scoring ›</b></button>
      </section>
      <section class="home-matchup"><h3>Week ${current} matchup <small>${inProgress?'● Live':'Final'}</small></h3>
        <button class="featured-game" ${open(0)}>
          ${pair.map(id=>`<span>${badge(id)}${teams[id]}
            <small>#${table.findIndex(row=>row.id===id)+1} · ${record(id)}</small>
            <b>${format(total(id,current))}</b><small>${format(total(id,current,'projected'))} proj</small>
          </span>`).join('')}
          <span class="home-result">${result(pair)}<b>View matchup ›</b></span>
        </button>
      </section>
      <section class="rank home-standings"><h3>Standings <small>Through week ${settled}</small></h3>
        ${rows.map(({id,name,points,place})=>`<button ${open(id)} ${id===0?'class="mine"':''} aria-label="Rank ${place}, ${name}, ${record(id)}, ${format(points)} points for. View week ${current} matchup">${place} ${badge(id)}${name}<span>${record(id)}</span><b>${format(points)}</b></button>`).join('')}
        <button data-page="Standings">Full standings <span>›</span></button>
      </section>
    </div>${schedule}</div>`
  }
}
