import test from 'node:test'
import assert from 'node:assert/strict'
// The live week, not a replayed one, so week 5 really is upcoming. Assert only what holds in any week.
delete process.env.REPLAY_WEEK
const {lineup,performanceFor} = await import('../public/demo.js')
const {replay} = await import('../public/scoring/replay.js')
const {usualFlex} = await import('../public/scoring/index.js')

test('upcoming flex starters say what usually wins instead of a mixed weather amount',()=>{
  for(let id=0;id<8;id++) for(const p of lineup(id,5).slice(6)){
    const row=replay(p.city.name,'flex',5)
    assert.equal(row.projectedObservation,null)
    assert.equal(p.observation,usualFlex(row.prior)??'Scheduled')
    assert.equal(p.reading,p.observation)
    assert.equal(p.projReading,p.observation)
    assert.equal(performanceFor(p.index,5,p.pos).projReading,p.observation)
  }
})
