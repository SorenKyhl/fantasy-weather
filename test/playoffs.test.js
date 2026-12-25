import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,games,lineup,standings,total,playoffScore}=await import('../public/demo.js')
const {bracket,playoffsPage,completeLineup}=await import('../public/playoffs.js')
const {configure,history,weekStart,dates}=await import('../public/scoring/replay.js')
const points=n=>(n/100).toFixed(2)

// Fixture season: teams 10–17 finish in seed order after seven weeks.
const row=(id,w,points,t=0)=>({id,w,t,l:7-w-t,points})
const table=[row(10,7,900),row(11,6,800),row(12,5,700),row(13,4,600),row(14,3,500),row(15,2,400),row(16,1,300),row(17,0,200)]
// results: {week:{teamId:points}}. A team listed as null has a missing score.
function play(results={},{settled=9,current=settled,rows=table}={}){
  const score=(id,week)=>{
    const value=results[week]?.[id]
    return Array.isArray(value)?{points:value[0],complete:false}:{points:value??null,complete:value!=null}
  }
  return bracket({table:rows,regularWeeks:7,current,settled,score})
}
const sides=game=>game.sides.map(side=>side?.id??null)
const statuses=({semis,final})=>[...semis,final].map(game=>game.status)

test('seeds follow the standings and stay provisional until every regular season game is scored',()=>{
  const early=play({8:{10:9,13:1,11:9,12:1}},{settled:4})
  assert.equal(early.locked,false)
  assert.deepEqual(early.seeds.map(s=>s.seed),[1,2,3,4,5,6,7,8])
  assert.equal(early.seeds.filter(s=>s.qualifies).length,4)
  assert.deepEqual(early.semis.map(sides),[[10,13],[11,12]])
  assert.deepEqual(statuses(early),['projected','projected','pending'])

  // Week 7 is over, but one result never came in.
  const gap=play({8:{10:9,13:1,11:9,12:1}},{rows:[...table.slice(0,7),{...table[7],l:6}]})
  assert.equal(gap.locked,false)
  assert.deepEqual(statuses(gap),['projected','projected','pending'])
  assert.equal(gap.champion,null)
})

test('winners advance round by round, including upsets, to a champion',()=>{
  assert.deepEqual(statuses(play({},{settled:7})),['upcoming','upcoming','pending'])
  const semis={10:100,13:200,11:300,12:250}
  const ready=play({8:semis},{settled:8})
  assert.deepEqual(statuses(ready),['final','final','upcoming'])
  assert.deepEqual(ready.final.sides,[{id:13,seed:4},{id:11,seed:2}])
  assert.equal(ready.champion,null)
  const done=play({8:semis,9:{13:400,11:100}})
  assert.equal(done.final.status,'final')
  assert.equal(done.champion,13)
})

test('a live week never decides a game',()=>{
  const live=play({8:{10:500,13:1,11:9,12:1}},{settled:7,current:8})
  assert.deepEqual(statuses(live),['live','live','pending'])
  assert.deepEqual(live.semis[0].points,[500,1])
  assert.ok(live.semis.every(game=>game.winner===null))
})

test('missing or incomplete scores stop advancement without touching the other semifinal',()=>{
  for(const score of [undefined,null,[999]]){
    const state=play({8:{10:score,13:1,11:9,12:1},9:{10:5,11:5}})
    assert.deepEqual(statuses(state),['awaiting','final','pending'])
    assert.equal(state.semis[0].winner,null)
    assert.deepEqual(sides(state.final),[null,11])
    assert.equal(state.champion,null)
  }
  // A real zero is a score.
  assert.equal(play({8:{10:0,13:1,11:9,12:1}}).semis[0].winner,13)
})

test('the higher seed wins a tied game, whichever side it is on',()=>{
  const state=play({8:{10:1,13:2,11:7,12:7},9:{13:5,11:5}})
  assert.equal(state.semis[0].tiebreak,false)
  assert.deepEqual([state.semis[1].winner,state.semis[1].tiebreak],[11,true])
  // Seed 4 is listed first in the final, so seed 2 wins from the second side.
  assert.deepEqual(state.final.sides.map(s=>s.seed),[4,2])
  assert.equal(state.champion,11)
})

test('teams level on every seeding tiebreaker keep standings order and are flagged',()=>{
  const rows=[...table]
  rows[3]=row(13,4,600);rows[4]=row(14,4,600)
  const {seeds}=play({},{rows})
  assert.deepEqual(seeds.filter(s=>s.level).map(s=>[s.id,s.qualifies]),[[13,true],[14,false]])
})

test('the page explains every state in words',()=>{
  const teams=[], names='Ada Bo Cy Di Eve Fay Gus Hal'.split(' ')
  names.forEach((name,i)=>teams[10+i]=name)
  teams[10]='<Ada>'
  const slot=score=>({city:{name:'Miami'},score,projected:100,reading:'0.41 in rain',projReading:'Proj 1 in',key:'rain'})
  const page=state=>playoffsPage({state:()=>state,teams,badge:()=>'',record:()=>'1–0',format:n=>n==null?'—':points(n),
    labels:()=>['Rain'],lineup:()=>[slot(null),slot(5)],total:()=>100,odds:()=>60,weekStart})
  const html=(...args)=>page(play(...args)).html()
  assert.match(html({}, {settled:4}),/Provisional<\/b> Standings through Week&nbsp;4/)
  assert.doesNotMatch(html({}, {settled:4}),/<Ada>|Advances|Champion</)
  assert.match(html({}, {settled:4}),/Each semifinal winner advances to the championship/)
  assert.match(html({},{settled:7}),/Seeds final/)
  assert.match(html({},{settled:4}),/% win/)
  // A regular season result is still missing after the semifinal week was scored.
  const gap=html({8:{10:9,13:1,11:9,12:1}},{settled:8,rows:[...table.slice(0,7),{...table[7],l:6}]})
  assert.match(gap,/A regular season result is still missing/)
  assert.doesNotMatch(gap,/% win|Advances/)
  assert.match(html({},{settled:7}),/Eliminated/)
  assert.match(html({8:{10:1,13:1}}),/Awaiting scores.*Nobody advances/s)
  const done=html({8:{10:100,13:100,11:300,12:250},9:{10:1,11:400}})
  assert.match(done,/Advances on seed/)
  assert.match(done,/Tied at 1\.00\. &lt;Ada&gt; wins as the higher seed/)
  assert.match(done,/Bo won the championship/)
  assert.doesNotMatch(done,/% win/)
  assert.match(page(play({8:{10:100,13:1,11:300,12:250}},{settled:8})).summary(),/Championship.*Ada.*vs.*Bo/s)
})

function open(page,main={}){
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},page)
  return {main,leave,click:dataset=>main.onclick({target:{closest:()=>({dataset})}})}
}

test('Summit League shows a provisional bracket from its real standings and projections',()=>{
  const {main,click}=open('League')
  const before=main.innerHTML
  assert.match(before,/<h2 id="league-playoffs">Playoffs/)
  click({page:'Playoffs'})
  const html=main.innerHTML
  assert.match(html,/<h1 tabindex="-1">Playoffs/)
  assert.match(html,/data-page="League" aria-current="page"/)
  assert.equal(html.match(/aria-current/g).length,1)
  assert.equal(html.match(/<details/g).length,2)
  const cards=html.match(/<details[\s\S]*?<\/details>/g), table=standings()
  ;[[0,3],[1,2]].forEach((pair,i)=>{
    assert.match(cards[i],/Projected/)
    for(const seed of pair){
      const {id,name}=table[seed]
      assert.ok(cards[i].includes(name))
      assert.ok(cards[i].includes(points(total(id,8,'projected'))))
      for(const p of lineup(id,8).slice(0,-1)) assert.ok(cards[i].includes(p.city.name))
    }
  })
  assert.doesNotMatch(html.replaceAll('--c:undefined',''),/NaN|undefined|null|Advances|Champion</)
  // A replayed season's later weather exists in the archive. It must not show up early.
  assert.ok(Number.isFinite(total(table[0].id,8)))
  assert.ok(!html.includes(points(total(table[0].id,8))))
  click({page:'League'})
  assert.equal(main.innerHTML,before)
})

test('playoff weeks follow the season without changing its schedule',()=>{
  assert.equal(dates.length,7)
  assert.equal(weekStart(7),dates[6])
  assert.equal(weekStart(8),'2022-02-21')
  assert.equal(new Set(Array.from({length:7},(_,i)=>games(i+1).map(g=>g.toSorted().join('-'))).flat()).size,28)
})

test('one missing report leaves a playoff score incomplete, but an ineligible slot does not',()=>{
  const id=[...Array(8).keys()].find(id=>playoffScore(id,8).complete)
  assert.notEqual(id,undefined)
  const at=history.weekStarts.indexOf(weekStart(8)), flex=lineup(id,8)[6]
  const change=(city,field,value)=>{
    const series=history.series[history.stations.find(s=>s.city===city).id][field], was=series[at]
    series[at]=value
    configure('reset')
    return ()=>{series[at]=was;configure('reset')}
  }
  // Flex still has a best score from its other categories, but the missing one could beat it.
  for(const [city,field] of [[lineup(id,8)[0].city.name,'precip'],[flex.city.name,'tavg']]){
    const undo=change(city,field,null)
    try{
      assert.ok(Number.isFinite(playoffScore(id,8).points))
      assert.equal(playoffScore(id,8).complete,false)
    }finally{undo()}
  }
  assert.equal(playoffScore(id,8).complete,true)
  try{
    // Now no city can score snow. That is a rule, not a missing report.
    configure('minSnowyWeeks',9999)
    assert.equal(lineup(id,8)[2].score,null)
    assert.equal(playoffScore(id,8).complete,true)
  }finally{configure('reset')}
})

test('#playoffs opens in the server app and the static demo',()=>{
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.match(read('public/app.js'),/'#playoffs'/)
  assert.match(read('server.js'),/'\/playoffs\.js'/)
  assert.equal(read('docs/playoffs.js'),read('public/playoffs.js'))
  try{
    globalThis.location={hash:'#playoffs'}
    const main={}
    showDemo(main,{art:()=>'',icon:()=>'',colors:[]})
    assert.match(main.innerHTML,/class="league-page playoffs"/)
  }finally{delete globalThis.location}
})

test('an incomplete lineup or nonfinal report cannot decide a playoff tie',()=>{
  const starters=Array.from({length:7},(_,i)=>({city:{name:'City'},key:i===6?'flex':'rain',score:0,status:'final'}))
  const complete=(slots,report={status:'final',points:0})=>
    completeLineup(slots,['rain','snow'],()=>({ok:true}),()=>report)
  assert.equal(complete(starters),true)
  assert.equal(complete(starters.slice(1)),false)
  for(const [score,status] of [[0,'live'],[42,'preliminary'],[NaN,'final'],[null,'final']]){
    assert.equal(complete(starters.with(0,{...starters[0],score,status})),false)
    assert.equal(complete(starters,{points:score,status}),false)
  }
  const rows=table.map((row,id)=>({...row,id}))
  const result=play({8:{0:0,3:0,1:0,2:0},9:{0:0,1:0}},{rows})
  assert.equal(result.champion,0)
  assert.equal(result.final.tiebreak,true)
})

test('browsing Week 7 leaves the playoff picture unchanged',()=>{
  const {main,click}=open('League')
  const picture=()=>main.innerHTML.split('id="league-playoffs"')[1].split('</section>')[0]
  const original=picture()
  click({at:'7'})
  assert.equal(picture(),original)
})
