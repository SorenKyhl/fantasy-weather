import test from 'node:test'
import assert from 'node:assert/strict'
// Runs on whatever reports are checked in, so only rules that hold any week are tested.
delete process.env.REPLAY_WEEK
const {showDemo}=await import('../public/demo.js')
const {cityStories}=await import('../public/news.js')
const {history,replaying}=await import('../public/scoring/replay.js')
const {mergeLive}=await import('../public/scoring/live.js')
const {catalog}=await import('../public/cities.js')

test('live stories stop at the newest report and say when a week is unfinished',()=>{
  assert.equal(replaying,false)
  for(const s of cityStories(catalog)){
    assert.equal(s.replay,false)
    if(s.status==='final') continue
    assert.ok(s.to<=history.today)
    assert.match(s.source,/preliminary · \d of 7 days/)
    if(!s.complete){
      if(s.kind==='temperature') assert.doesNotMatch(s.comparison.join(' '),/baseline weeks/)
    }
  }
  const main={}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'News')
  if(cityStories(catalog).some(s=>!s.complete)) assert.match(main.innerHTML,/<b class="observed">Observed so far<\/b>/)
  assert.doesNotMatch(main.innerHTML,/class="replay"|undefined|NaN/)
})

test('merged history keeps the daily reports behind the week',()=>{
  const base={weekStarts:['2026-01-05'],stations:[{id:'A'}],series:{A:{snow:[0]}}}
  const live={dates:['2026-01-12'],stations:{A:{'2026-01-12':{snow:2}}},issued:{A:{'2026-01-12':'202601122100'}}}
  const merged=mergeLive(base,live)
  assert.equal(merged.daily.A['2026-01-12'].snow,2)
  assert.equal(merged.issued.A['2026-01-12'],'202601122100')
})
