import test from 'node:test'
import assert from 'node:assert/strict'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {rowsFor,summarize,histogram,inWeeks,inSeasons,YEAR}=await import('../public/explorer.js')
const {history,configure,settingsPanel}=await import('../public/scoring/replay.js')
const {createScorer}=await import('../public/scoring/index.js')
const city=name=>history.stations.findIndex(s=>s.city===name)

test('summary reports percentiles and the share of zero weeks',()=>{
  const s=summarize([4,0,2,0,1])
  assert.deepEqual([s.n,s.mean,s.median,s.max,s.zero],[5,1.4,1,4,.4])
  assert.deepEqual(summarize([]),{n:0})
})

test('histogram counts every week once, with common zeros kept apart',()=>{
  for(const [metric,measure] of [['snow','weather'],['rain','fixed'],['temperature','weather'],['snow','zscore'],['tavg','weather'],['wetDays','weather']]){
    const v=rowsFor(metric,measure).map(r=>r.v), h=histogram(v)
    assert.equal(h.bins.reduce((n,b)=>n+b.count,0)+(h.split?h.zeros:0),v.length,metric+'/'+measure)
    assert.ok(h.bins.length>3&&h.bins.length<=32,`${metric}/${measure}: ${h.bins.length} bins`)
  }
  assert.equal(histogram([0,0,0]).bins.length,0)
  assert.equal(histogram([]).total,0)
  assert.equal(histogram([5]).bins.reduce((n,b)=>n+b.count,0),1)
})

test('explorer leaves missing reports and the week in progress out',()=>{
  const rows=rowsFor('snow')
  const reported=history.series[history.stations[city('Los Angeles')].id].snow.filter(v=>v!=null).length
  assert.equal(rows.filter(r=>r.s===city('Los Angeles')).length,reported)
  assert.ok(reported<50)
  assert.ok(!rows.some(r=>history.status?.[history.stations[r.s].id]?.[r.w]?.status==='live'))
  for(const r of rows.slice(0,2000)) assert.equal(r.v,history.series[history.stations[r.s].id].snow[r.w])
})

test('points match the league scorer and follow rule changes, even with split snow slots',()=>{
  const at=(measure,date)=>rowsFor('snow',measure).find(r=>r.s===city('Buffalo')&&history.weekStarts[r.w]===date).v
  assert.equal(at('fixed','2024-01-01'),23)
  assert.equal(at('percentile','2024-01-01'),createScorer(history).score('Buffalo','snow','2024-01-01',{method:'percentile'}).points)
  try{
    configure('snowSlots','split')
    assert.equal(at('fixed','2024-01-01'),23)
    configure('dryWeeks','penalty')
    assert.ok(rowsFor('snow','fixed').some(r=>r.v<0))
  }finally{configure('reset')}
})

test('week and season filters cover the calendar',()=>{
  assert.equal(new Set(YEAR).size,52)
  assert.ok(inWeeks('w3')({week:3})&&!inWeeks('w3')({week:4}))
  assert.ok(inWeeks('winter')({week:1,month:1})&&!inWeeks('winter')({week:27,month:7}))
  assert.ok(inSeasons('baseline')({season:2018})&&!inSeasons('heldout')({season:2018}))
})

test('scoring panel puts the three league metrics ahead of optional settings',()=>{
  const order=html=>[...html.matchAll(/<select name="(\w+)"/g)].map(m=>m[1])
  assert.deepEqual(order(settingsPanel()).slice(0,6),['rain','snow','temperature','dryWeeks','snowSlots','snowEligibility'])
  assert.ok(!settingsPanel().includes('Changed'))
  try{
    configure('snowSlots','split')
    assert.deepEqual(order(settingsPanel()).slice(0,4),['rain','snowBelt','sunBelt','temperature'])
    assert.equal(settingsPanel().match(/Changed/g).length,1)
  }finally{configure('reset')}
})
