import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createScorer,loadHistory,mergeLive,priorWeeks} from '../public/scoring/index.js'
import {expectedFinal} from '../public/scoring/expected.js'
import {starterChange,teamChange,projectionPanel} from '../public/projection.js'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {projectionChanges,showDemo,total}=await import('../public/demo.js')

const history=await loadHistory(undefined,{live:false})
const DAY=86400000
const plus=(date,n)=>new Date(Date.parse(date)+n*DAY).toISOString().slice(0,10)
const week=plus(history.weekStarts.at(-1),7)
const priors=priorWeeks(week,history.weekStarts[0])
const id=city=>history.stations.find(s=>s.city===city).id
// The first week after the archive, with the given daily reports.
function scorerWith(reports,config){
  const stations=Object.fromEntries(Object.entries(reports).map(([city,days])=>
    [id(city),Object.fromEntries(days.map((d,i)=>[plus(week,i),d]))]))
  const dates=Array.from({length:7},(_,i)=>plus(week,i))
  return createScorer(mergeLive(history,{dates,stations}),config)
}
const day={high:40,low:30,precip:.3,snow:1,snowDepth:0,gust:10}
const near=(a,b,text)=>assert.ok(Math.abs(a-b)<.02,`${text}: ${a} vs ${b}`)
const original=(s,city,key)=>{
  const points=priors.map(d=>s.score(city,key,d).points).filter(Number.isFinite)
  return points.reduce((a,b)=>a+b,0)/points.length
}

test('expected points equal the original before any report and the score after seven',()=>{
  for(const methods of [{},{rain:'percentile',temperature:'rarity'}]){
    const none=scorerWith({Seattle:[day]},{methods}), all=scorerWith({Buffalo:Array(7).fill(day)},{methods})
    for(const key of ['rain','snow','temperature','flex']){
      const before=expectedFinal(none,'Buffalo',key,week,priors)
      assert.equal(before.days,0)
      near(before.points,original(none,'Buffalo',key),key)
      const after=expectedFinal(all,'Buffalo',key,week,priors)
      assert.equal(after.days,7)
      near(after.points,all.score('Buffalo',key,week).points,key)
    }
  }
})

test('a live week scores reported weather plus each past year at an even pace',()=>{
  const s=scorerWith({Buffalo:Array(4).fill(day)})
  const finished=priors.map(d=>s.score('Buffalo','rain',d).observed).filter(v=>v!=null)
    .map(rain=>Math.round((1.2+rain*3/7)*10))
  near(expectedFinal(s,'Buffalo','rain',week,priors).points,finished.reduce((a,b)=>a+b,0)/finished.length,'rain')
})

test('temperature averages days instead of adding them, so warm and cold offset',()=>{
  const normal=scorerWith({Buffalo:[day]}).score('Buffalo','temperature',week).normal
  const at=off=>({...day,high:normal+off,low:normal+off})
  const s=scorerWith({Buffalo:Array(4).fill(at(10))})
  const expected=expectedFinal(s,'Buffalo','temperature',week,priors)
  const finished=priors.map(d=>s.score('Buffalo','temperature',d)).filter(r=>r.points!=null)
    .map(r=>Math.abs(10*4/7+(r.observed-r.normal)*3/7))
  assert.ok(Math.abs(expected.value-finished.reduce((a,b)=>a+b,0)/finished.length)<.1)
})

test('a report missing one field counts only the days that field was reported',()=>{
  const s=scorerWith({Buffalo:[day,{...day,precip:null},day]})
  assert.equal(expectedFinal(s,'Buffalo','rain',week,priors).days,2)
  assert.equal(expectedFinal(s,'Buffalo','snow',week,priors).days,3)
})

const player=(over={})=>({city:{name:'Buffalo'},key:'rain',score:500,projected:300,projectedValue:.3,value:.5,observation:'0.50 in rain',status:'live',days:2,...over})
test('starter changes explain live, waiting, final, missing and upcoming weeks',()=>{
  const live=starterChange(player(),{phase:'live',elapsed:3,expected:{points:7.2,value:.72,days:2}})
  assert.equal(live.delta,420)
  assert.match(live.reason,/0\.50 in rain in 2 of 7 days\. Expected final 0\.72 in rain, originally 0\.30 in rain\. 1 daily report not in yet/)
  const waiting=starterChange(player({score:null}),{phase:'live',elapsed:3,expected:{points:3,value:.3,days:0}})
  assert.deepEqual([waiting.kind,waiting.delta],['waiting',0])
  assert.equal(starterChange(player({status:'final'}),{phase:'final'}).delta,200)
  const missing=starterChange(player({score:null,reason:'No complete report this week'}),{phase:'final'})
  assert.deepEqual([missing.kind,missing.now,missing.delta],['unscored',null,null])
  assert.equal(starterChange(player({projected:null}),{phase:'final'}).delta,null)
  // Replays can hold archived scores for weeks the league hasn't played.
  const upcoming=starterChange(player(),{phase:'upcoming'})
  assert.deepEqual([upcoming.now,upcoming.delta],[null,null])
})

test('team changes compare like with like and never count a missing report as a loss',()=>{
  const rows=[starterChange(player(),{phase:'final'}),starterChange(player({city:{name:'Erie'},score:null,projected:900}),{phase:'final'})]
  const team=teamChange(rows)
  assert.deepEqual([team.original,team.now,team.delta],[300,500,200])
  const html=projectionPanel({names:['<Me>','B'],sides:[rows,[]],phase:'final',start:'Jan 3',format:n=>(n/100).toFixed(2)})
  assert.match(html,/Left out of the comparison: Erie, originally 9\.00/)
  assert.match(html,/1 of 2 starters compared/)
  assert.match(html,/Nothing to compare/)
  assert.match(html,/class="sr">up 2\.00 points/)
  assert.doesNotMatch(html,/<Me>/)
})

test('the matchup lead is compared only when every starter has both numbers',()=>{
  const row=(name,projected,score)=>starterChange(player({city:{name},projected,score}),{phase:'final'})
  const panel=(sides,phase='final')=>projectionPanel({names:['Me','You'],sides,phase,start:'Jan 3',format:n=>(n/100).toFixed(2)})
  assert.match(panel([[row('Erie',300,500)],[row('Reno',400,400)]]),/Original lead: <b>You by 1\.00<\/b> →<\/span> <span>Final: <b>Me by 1\.00<\/b>/)
  assert.match(panel([[row('Erie',300,400)],[row('Reno',300,400)]]),/<b>Tied<\/b> →<\/span> <span>Final: <b>Tied</)
  const partial=panel([[row('Erie',300,500)],[row('Reno',400,null)]])
  assert.match(partial,/Matchup lead not compared: 1 starter is missing a score or projection/)
  assert.doesNotMatch(partial,/Original lead/)
  const upcoming=starterChange(player(),{phase:'upcoming'})
  assert.match(panel([[upcoming],[{...upcoming,original:100}]],'upcoming'),/Original lead: <b>Me by 2\.00</)
})

test('matchups show final changes and hold upcoming projections still',()=>{
  const rows=projectionChanges(0,4), team=teamChange(rows)
  assert.equal(rows.length,7)
  if(!team.left.length) assert.deepEqual([team.original,team.now],[total(0,4,'projected'),total(0,4)])
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  assert.match(main.innerHTML,/<details class="changes"/)
  assert.match(main.innerHTML,/→ <span class="nowrap">Final/)
  main.onclick({target:{closest:()=>({dataset:{week:'1'}})}})
  const panel=main.innerHTML.match(/<details class="changes".*?<\/details>/s)[0]
  assert.match(panel,/No changes yet/)
  assert.match(panel,/reports begin on Jan 31/)
  assert.doesNotMatch(panel,/[▲▼]/)
  leave()
})

test('the server and static build ship the projection modules',()=>{
  const server=readFileSync('server.js','utf8')
  assert.ok(server.includes("'/projection.js'") && server.includes("'expected'"))
  for(const file of ['projection.js','scoring/expected.js'])
    assert.equal(readFileSync('docs/'+file,'utf8'),readFileSync('public/'+file,'utf8'))
})

test('projections and plain weather average every earlier year and skip missing ones',async()=>{
  const {replay,weather,history:league,dates,current}=await import('../public/scoring/replay.js')
  for(const week of [current,current+1]){
    const row=replay('Buffalo','snow',week), weeks=priorWeeks(dates[week-1],league.weekStarts[0])
    const s=createScorer(league)
    const points=weeks.map(d=>s.score('Buffalo','snow',d).points).filter(Number.isFinite)
    assert.ok(points.length>10)
    assert.equal(row.prior.length,points.length)
    near(row.projected,points.reduce((a,b)=>a+b,0)/points.length,'snow')
    const raw=weeks.map(d=>league.series[id('Buffalo')].snow[league.weekStarts.indexOf(d)]).filter(v=>v!=null)
    near(weather('Buffalo','snow',week).projected,raw.reduce((a,b)=>a+b,0)/raw.length,'weather')
  }
})
