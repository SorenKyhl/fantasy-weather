import test from 'node:test'
import assert from 'node:assert/strict'
// Runs on whatever reports are checked in, so only rules that hold any week are tested.
delete process.env.REPLAY_WEEK
const {projectionChanges,lineup,showDemo,games}=await import('../public/demo.js')
const {current,inProgress}=await import('../public/scoring/replay.js')

test('live expected points start at the original and end at the score',()=>{
  for(let id=0;id<8;id++){
    const team=lineup(id,current)
    projectionChanges(id,current).forEach((row,i)=>{
      if(row.kind==='waiting') assert.equal(row.delta,0,row.city)
      if(row.kind==='live' && team[i].key!=='flex' && team[i].days===7) assert.ok(Math.abs(row.now-team[i].score)<=1,row.city)
      if(row.delta!=null) assert.equal(row.delta,row.now-row.original)
    })
  }
})

test('the live matchup labels its numbers as expected and never as a forecast',()=>{
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const panel=main.innerHTML.match(/<details class="changes".*?<\/details>/s)[0]
  if(inProgress){
    assert.match(panel,/Expected/)
    assert.match(panel,/This is not a weather forecast/)
  }
  assert.doesNotMatch(panel,/undefined|NaN/)
  leave?.()
})

test('live odds sit beside the expected totals they favor, on every game',{skip:!inProgress},()=>{
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'League')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  const cents=text=>Math.round(Number(text)*100)
  const expected=id=>projectionChanges(id,current).reduce((sum,row)=>sum+row.now,0)
  // The higher total never has the lower odds. Totals close enough to round to 50% may tie.
  const agree=([a,b],[p,q])=>{
    assert.equal(p+q,100)
    if(a!==b) assert.ok(a>b?p>=q:q>=p,`${a} v ${b} shows ${p}% v ${q}%`)
    else assert.equal(p,q)
  }
  const cards=main.innerHTML.match(/<button class="versus"[\s\S]*?<\/button>/g)
  assert.equal(cards.length,4)
  games(current).forEach((pair,i)=>{
    click({page:'League'})
    const card=cards[i]
    const totals=[...card.matchAll(/<small>([\d.]+)<i> expected<\/i>/g)].map(m=>cents(m[1]))
    const chances=[...card.matchAll(/>(\d+)% win</g)].map(m=>Number(m[1]))
    assert.deepEqual(totals,pair.map(expected))
    agree(totals,chances)

    click({focus:String(pair[0])})
    const board=main.innerHTML.match(/<div class="scoreboard">[\s\S]*?<div class="meter">/)[0]
    assert.deepEqual([...board.matchAll(/<small>([\d.]+) expected</g)].map(m=>cents(m[1])),totals)
    assert.deepEqual([...board.matchAll(/<b>(\d+)%<\/b>/g)].map(m=>Number(m[1])),chances)
    const list=main.innerHTML.match(/<section class="schedule">[\s\S]*?<\/section>/)[0]
    assert.deepEqual([...list.matchAll(/<small>([\d.]+) expected</g)].map(m=>cents(m[1])),games(current).flat().map(expected))
  })
  // Upcoming weeks still show the original projection.
  click({week:'1'})
  assert.doesNotMatch(main.innerHTML.match(/<section class="board"[\s\S]*?<details/)[0],/expected/)
  assert.doesNotMatch(main.innerHTML.match(/<section class="schedule">[\s\S]*?<\/section>/)[0],/expected/)
  leave?.()
})
