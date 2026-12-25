import test from 'node:test'
import assert from 'node:assert/strict'

delete process.env.REPLAY_WEEK
const {lineup,games,total}=await import('../public/demo.js')
const {history,configure,dates,rules}=await import('../public/scoring/replay.js')
const {dailyTimeline}=await import('../public/scoring/timeline.js')
function dailySeries(week,sides){
  const lineups=sides.map(team=>team.slice(0,-1).map(p=>({city:p.city.name,key:p.key})))
  return dailyTimeline({history,config:rules(),weekStart:dates[week-1],lineups,scores:[null,null]}).days
}


test('actual NWS endpoints agree with starting lineups across scoring settings',()=>{
  try{
    for(const [field,value] of [['reset'],['snowSlots','split'],['rain','percentile'],['dryWeeks','penalty']]){
      configure(field,value)
      for(const pair of games(4)){
        const sides=pair.map(id=>lineup(id,4))
        const rows=dailySeries(4,sides)
        const last=rows.findLast(row=>row.totals.some(Number.isFinite))
        assert.deepEqual(last.totals,pair.map(id=>total(id,4)))
        assert.ok(last.date<=history.today)
        assert.ok(rows.filter(r=>r.date>history.today).every(r=>r.status==='upcoming'&&!r.teams))
      }
    }
  }finally{configure('reset')}
})

test('each daily score matches replay with later station reports withheld',async()=>{
  const {createScorer,mergeLive,loadHistory}=await import('../public/scoring/index.js')
  const base=await loadHistory(undefined,{live:false})
  const sides=games(4)[0].map(id=>lineup(id,4))
  for(const row of dailySeries(4,sides)){
    if(!row.teams || row.status==="none") continue
    const stations=Object.fromEntries(Object.entries(history.daily).map(([id,days])=>
      [id,Object.fromEntries(Object.entries(days).filter(([date])=>date<=row.date))]))
    const scorer=createScorer(mergeLive(base,{dates:[...new Set(Object.values(stations).flatMap(Object.keys))].sort(),stations}))
    const expected=sides.map(side=>{
      const points=side.slice(0,-1).map(p=>scorer.score(p.city.name,p.key,row.date).points).filter(Number.isFinite)
      return points.length?points.reduce((sum,n)=>sum+Math.round(n*100),0):null
    })
    assert.deepEqual(row.totals,expected,row.date)
  }
})
