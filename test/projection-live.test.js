import test from 'node:test'
import assert from 'node:assert/strict'
// Runs on whatever reports are checked in, so only rules that hold any week are tested.
delete process.env.REPLAY_WEEK
const {projectionChanges,lineup,showDemo}=await import('../public/demo.js')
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
