import {esc} from './identity.js'

// The Summit League postseason. bracket() holds the rules and knows nothing about the
// page; playoffsPage() draws whatever state it returns.
//
// The playoffs are extra weeks after the regular season, so they never replace a
// scheduled matchup. Seeds come from the League standings, in the order shown there.
export const QUALIFIERS=4
const semifinals=[[1,4],[2,3]]
const level=(a,b)=>!!a && !!b && a.w===b.w && a.t===b.t && a.points===b.points

// A flex score can look final even when a missing category could still win.
export function completeLineup(starters,categories,eligible,report){
  return starters.length===7 && starters.every(({city,key,score,status})=>{
    if(!eligible(city.name,key).ok) return true
    if(status!=='final' || !Number.isFinite(score)) return false
    return key!=='flex' || categories.every(category=>{
      if(!eligible(city.name,category).ok) return true
      const result=report(city.name,category)
      return result.status==='final' && Number.isFinite(result.points)
    })
  })
}

// table: standings rows, best first: {id,w,l,t,points}.
// settled: the last week with final scores. current: the last week that has started.
// score(id,week): {points,complete}. complete is false while a report is missing.
//
// Each game's status:
//   projected  the seeds can still change, so this is only who would meet today
//   pending    waiting for an earlier round to decide who plays
//   upcoming, live
//   awaiting   the week is over but a score is missing, so nobody advances
//   final      winner is the team id that advances
export function bracket({table,regularWeeks,current,settled,score}){
  const locked=settled>=regularWeeks && table.every(({w,l,t})=>w+l+t===regularWeeks)
  const seeds=table.map((row,i)=>({...row,seed:i+1,qualifies:i<QUALIFIERS,
    level:level(row,table[i-1])||level(row,table[i+1])}))
  const seeded=seed=>({id:table[seed-1].id,seed})

  function play(name,week,sides,from){
    const game={name,week,sides,from,points:[null,null],winner:null,tiebreak:false}
    if(!sides.every(Boolean)) return {...game,status:'pending'}
    if(!locked) return {...game,status:'projected'}
    if(week>current) return {...game,status:'upcoming'}
    const scores=sides.map(({id})=>score(id,week))
    game.points=scores.map(s=>s.points)
    if(week>settled) return {...game,status:'live'}
    if(!scores.every(s=>s.complete && Number.isFinite(s.points))) return {...game,status:'awaiting'}
    const [a,b]=game.points
    const higherSeed=sides[0].seed<sides[1].seed?sides[0]:sides[1]
    return {...game,status:'final',tiebreak:a===b,winner:(a>b?sides[0]:b>a?sides[1]:higherSeed).id}
  }
  const semis=semifinals.map((pair,i)=>
    play('Semifinal '+(i+1),regularWeeks+1,pair.map(seeded),pair.map(seed=>'Seed '+seed)))
  const through=game=>game.sides.find(side=>side.id===game.winner)??null
  const final=play('Championship',regularWeeks+2,semis.map(through),semis.map(game=>'Winner of '+game.name))
  return {locked,seeds,semis,final,champion:final.winner,regularWeeks,settled}
}

const day=ms=>new Date(ms).toLocaleDateString('en-US',{month:'short',day:'numeric',timeZone:'UTC'})
const span=start=>`${day(Date.parse(start))} – ${day(Date.parse(start)+6*86400000)}`
const statusLabel={projected:'Projected',pending:'To be decided',upcoming:'Upcoming',live:'Live',awaiting:'Awaiting scores',final:'Final'}

export function playoffsPage({state,teams,badge,record,format,labels,lineup,total,odds,weekStart}){
  const name=id=>esc(teams[id])
  const played=game=>['live','awaiting','final'].includes(game.status)

  function headline({locked,settled,regularWeeks,champion}){
    if(champion!=null) return ['Final',`${name(champion)} won the championship.`]
    if(locked) return ['Seeds final',`The regular season is over and the top ${QUALIFIERS} seeds are set.`]
    if(settled>=regularWeeks) return ['Provisional','A regular season result is still missing. Seeds lock once every game is scored.']
    return ['Provisional',`${settled?`Standings through Week&nbsp;${settled}.`:'No results yet. Teams appear in their original league order.'} The top four qualify after Week&nbsp;${regularWeeks}.`]
  }

  function explanation(game){
    const [a,b]=game.sides
    if(game.status==='awaiting') return 'Some scores are missing or preliminary. Nobody advances until every eligible starter has a final score.'
    if(game.status==='live') return 'Scores so far. The winner is set when the week is final.'
    if(game.status==='projected') return 'This pairing is provisional. Projections average the same week in the three prior years.'
    if(game.status==='upcoming') return 'Not played yet. Projections average the same week in the three prior years.'
    if(game.tiebreak) return `Tied at ${format(game.points[0])}. ${name(game.winner)} wins as the higher seed.`
    return `${name(game.winner)} outscored ${name(game.winner===a.id?b.id:a.id)}.`
  }

  function detail(game){
    const rosters=game.sides.map(({id})=>lineup(id,game.week).slice(0,-1))
    const cell=p=>{
      const reading=played(game)?p.reading:p.projected==null?'No projection':p.key==='flex'?'Best category':p.projReading
      return `<td><b>${esc(p.city.name)}</b><small>${esc(reading)}</small><span>${played(game)?`${format(p.score)} <small>${format(p.projected)} proj</small>`:`${format(p.projected)} <small>proj</small>`}</span></td>`
    }
    const sum=({id},i)=>`<td>${played(game)?format(game.points[i]):format(total(id,game.week,'projected'))}</td>`
    return `<div class="playoff-detail"><p>${explanation(game)}</p>
      <table><caption>${game.name} starters, ${played(game)?'points and projections':'projected points'}</caption>
      <thead><tr><th scope="col">Slot</th>${game.sides.map(({id})=>`<th scope="col">${name(id)}</th>`).join('')}</tr></thead>
      <tbody>${rosters[0].map((p,i)=>`<tr><th scope="row">${labels()[i].replace('Temperature','Temp')}</th>${cell(p)}${cell(rosters[1][i])}</tr>`).join('')}</tbody>
      <tfoot><tr><th scope="row">Total</th>${game.sides.map(sum).join('')}</tr></tfoot></table></div>`
  }

  function card(game,isFinal,settled){
    // Odds for a week already scored are its result, so leave them off a pairing that isn't set.
    const chance=['projected','upcoming','live'].includes(game.status) && game.week>settled?odds(game.sides.map(s=>s.id),game.week):null
    const sides=game.sides.map((side,i)=>{
      if(!side) return `<span class="playoff-side open"><span class="seed">–</span><span class="who"><b>${game.from[i]}</b></span></span>`
      const {id,seed}=side, won=game.winner===id
      const result=game.status==='final'?won?(isFinal?'Champion':'Advances')+(game.tiebreak?' on seed':''):'Out'
        :chance==null?'':`${i?100-chance:chance}% win`
      const projected=format(total(id,game.week,'projected'))
      return `<span class="playoff-side ${won?'won':''}"><span class="seed"><span class="spoken">Seed </span>${seed}</span>${badge(id)}
        <span class="who"><b>${name(id)}</b><small>${record(id)}${result?` · <span class="result">${result}</span>`:''}</small></span>
        <span class="tally"><b>${played(game)?format(game.points[i]):projected}</b><small>${played(game)?projected+' proj':'proj'}</small></span></span>`
    }).join('')
    const head=`<span class="playoff-head"><b>${game.name}</b><span class="tag ${game.status}">${statusLabel[game.status]}</span></span>`
    if(game.status==='pending') return `<div class="playoff-game playoff-title-game">${head}${sides}<p>Each semifinal winner advances to the championship.</p></div>`
    return `<details class="playoff-game"><summary>${head}${sides}<span class="playoff-more">Matchup detail</span></summary>${detail(game)}</details>`
  }

  const round=(title,games,settled,isFinal=false)=>`<div class="playoff-round"><h3>${title} <small>Week ${games[0].week} · ${span(weekStart(games[0].week))}</small></h3>
    <ul role="list">${games.map(game=>`<li>${card(game,isFinal,settled)}</li>`).join('')}</ul></div>`

  function seeding({seeds,locked,settled,regularWeeks}){
    return `<section class="league-section" aria-labelledby="playoff-seeds"><header><h2 id="playoff-seeds">Seeding</h2><small>Through week ${Math.min(settled,regularWeeks)} of ${regularWeeks}</small></header>
      <table class="playoff-seeds"><thead><tr><th scope="col">Seed</th><th scope="col">Team</th><th scope="col">Points for</th><th scope="col">Status</th></tr></thead>
      <tbody>${seeds.map(({id,seed,points,qualifies,level})=>`<tr class="${qualifies?'in':''} ${id===0?'mine':''}"><td>${seed}</td>
        <th scope="row"><span class="seed-team">${badge(id)}<span><b>${name(id)}</b><small>${record(id)}${level?' · level on all tiebreakers':''}</small></span></span></th>
        <td>${format(points)}</td><td>${qualifies?locked?'Qualified':'In for now':locked?'Eliminated':'Outside top '+QUALIFIERS}</td></tr>`).join('')}</tbody></table></section>`
  }

  function rules({regularWeeks}){
    return `<section class="league-section" aria-labelledby="playoff-rules"><header><h2 id="playoff-rules">Playoff rules</h2></header><ul class="playoff-rules">
      <li><b>Schedule.</b> The playoffs follow the ${regularWeeks}-week regular season. Semifinals are Week ${regularWeeks+1} and the championship is Week ${regularWeeks+2}. Regular season matchups don’t change.</li>
      <li><b>Seeding.</b> The top ${QUALIFIERS} teams qualify, ranked by wins, then ties, then points for. Teams still level keep their original league order.</li>
      <li><b>Bracket.</b> Seed 1 plays seed 4 and seed 2 plays seed 3. The winners meet for the championship.</li>
      <li><b>Scoring.</b> Lineups and scoring settings work as they do in the regular season. If a playoff game is tied, the higher seed wins.</li>
      <li><b>Missing reports.</b> Nobody advances until the week is final and every eligible starter has a final score, including all eligible flex categories. Live scores and projections never decide a game. A missing report never counts as zero. A city that can’t score in its slot is left out of the total.</li></ul></section>`
  }

  function html(){
    const now=state(), [tag,text]=headline(now)
    return `<div class="league-page playoffs">
      <p class="playoff-status"><b>${tag}</b> ${text}</p>
      <section class="league-section" aria-labelledby="playoff-bracket"><header><h2 id="playoff-bracket">Bracket</h2></header>
        <div class="playoff-bracket">${round('Semifinals',now.semis,now.settled)}${round('Championship',[now.final],now.settled,true)}</div></section>
      ${seeding(now)}${rules(now)}</div>`
  }

  // The League page's entry point: who is playing in the latest round that is set.
  function summary(){
    const now=state(), [tag,text]=headline(now)
    const games=now.final.status==='pending'?now.semis:[now.final]
    return `<section class="league-section" aria-labelledby="league-playoffs"><header><h2 id="league-playoffs">Playoffs</h2><button class="view-all" data-page="Playoffs" aria-label="View playoff bracket">View bracket ›</button></header>
      <div class="playoff-brief"><p><b>${tag}</b> ${text}</p><ul role="list">${games.map(({name:title,sides})=>
        `<li><small>${title}</small><span>${sides.map(({id,seed})=>`<span class="spoken">Seed </span>${seed} <b>${name(id)}</b>`).join(' vs ')}</span></li>`).join('')}</ul></div></section>`
  }
  return {html,summary}
}
