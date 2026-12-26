import {esc} from './identity.js'
import {current,dates} from './scoring/replay.js'

// The League page: every game of the browsed week, the standings, then recent
// activity when the caller supplies it.
export function leaguePage({teams,games,total,expected=()=>null,odds,format,badge,record,falling=()=>'',fallingKey=()=>''}){
  // How many settled weeks in a row a team has won, lost or tied.
  function streak(id,settled){
    let run='', count=0
    for(let week=settled;week>=1;week--){
      const pair=games(week).find(game=>game.includes(id))
      const [mine,theirs]=[id,pair.find(other=>other!==id)].map(team=>total(team,week))
      if(mine==null || theirs==null) continue
      const result=mine>theirs?'W':mine<theirs?'L':'T'
      if(run && result!==run) break
      run=result
      count++
    }
    return run?`<span class="streak ${run}">${count}${run}</span>`:''
  }

  function card(pair,week,settled,place){
    const future=week>current, final=week<=settled, live=!future && !final
    const chance=odds(pair,week)
    const sides=pair.map((id,i)=>{
      const win=chance==null?null:i?100-chance:chance
      const result=win==null?'':final?(win===50?'Tied':win?'Won':'Lost'):`${win}% win`
      return {id,win,result,score:format(total(id,week,future?'projected':'score')),projected:format(live?expected(id,week):total(id,week,'projected'))}
    })
    // A live week pairs its odds with the expected final total they come from.
    const kind=live?'expected':'projected'
    const label=sides.map(({id,result,score,projected})=>
      `${esc(teams[id])} ${score} ${future?'projected':'points, '+projected+' '+kind}${result?', '+result:''}`).join(', versus ')
    return `<button class="versus" data-focus="${pair[0]}" aria-label="${label}. View matchup" aria-describedby="now-${pair[0]} now-${pair[1]}">
      ${sides.map(({id,win,result,score,projected})=>`<span class="side ${win==null?'':win>=50?'ahead':'behind'}" style="--win:${win??0}%">
        ${badge(id)}<span class="odds-line">${result}</span>
        <span class="score"><b>${score}</b><small>${future?'proj':projected+`<i> ${live?'expected':'proj'}</i>`}</small></span>
        <span class="bar"><span></span></span>
        <strong>${esc(teams[id])}</strong><small class="form">${record(id)} ${streak(id,settled)} (#${place(id)})</small><span class="side-now" id="now-${id}">${falling(id,week)}</span>
      </span>`).join('<em>VS</em>')}</button>`
  }

  return function html({table,settled,week,weekPicker,activity=''}){
    const place=id=>table.findIndex(row=>row.id===id)+1
    return `<div class="league-page">
      <section class="league-section" aria-labelledby="league-matchups"><header><h2 id="league-matchups">Matchups</h2>${weekPicker}</header>
        <div class="versus-list">${games(week).map(pair=>card(pair,week,settled,place)).join('')}</div>${fallingKey(week)}
      </section>
      <section class="league-section" aria-labelledby="league-standings"><header><h2 id="league-standings">Standings</h2><small>Through week ${settled} of ${dates.length}</small></header>
        <div class="table">
          <div class="table-row table-head" aria-hidden="true"><span>Rank</span><span>Name</span><span>PF</span><span>PA</span></div>
          ${table.map(({id,points,against},i)=>`<button class="table-row ${id===0?'mine':''}" data-focus="${id}" aria-label="Rank ${i+1}, ${esc(teams[id])}, ${record(id)}, ${format(points)} points for, ${format(against)} against. View week ${week} matchup">
            <span class="place">${i+1}</span>${badge(id)}<span class="name"><b>${esc(teams[id])}</b><small>${record(id)} ${streak(id,settled)}</small></span><span>${format(points)}</span><span>${format(against)}</span></button>`).join('')}
        </div>
      </section>
      ${activity}
    </div>`
  }
}
