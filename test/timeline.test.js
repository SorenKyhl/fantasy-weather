import test from 'node:test'
import assert from 'node:assert/strict'
import {loadHistory,mergeLive,createScorer} from '../public/scoring/index.js'
import {dailyTimeline} from '../public/scoring/timeline.js'
import {scale,stepPath,matchupTimeline} from '../public/timeline.js'

const archive=await loadHistory(undefined,{live:false})
const after=n=>new Date(Date.parse(archive.weekStarts.at(-1))+n*86400000).toISOString().slice(0,10)
const last=after(7), week=after(14)
const id=city=>archive.stations.find(s=>s.city===city).id
const calm={high:40,low:30,precip:0,snow:0,snowDepth:0,gust:10}
// Reports for each city by day offset from the Monday `start`; null means no report.
function reports(start,cities){
  const stations={}, dates=new Set()
  for(const [city,list] of Object.entries(cities)) list.forEach((report,i)=>{
    if(!report) return
    const date=new Date(Date.parse(start)+i*86400000).toISOString().slice(0,10)
    dates.add(date)
    ;(stations[id(city)]??={})[date]={...calm,...report}
  })
  return mergeLive(archive,{dates:[...dates].sort(),stations})
}
const rain=(...inches)=>inches.map(n=>n==null?null:{precip:n})
function run(history,lineups,weekStart=week,overrides={}){
  const scorer=createScorer(history,overrides)
  const scores=lineups.map(team=>{
    const points=team.map(p=>scorer.score(p.city,p.key,weekStart).points).filter(Number.isFinite)
    return points.length?points.reduce((sum,p)=>sum+Math.round(p*100),0):null
  })
  return {scores,...dailyTimeline({history,config:scorer.config,weekStart,lineups,scores})}
}
const A=[{city:'Buffalo',key:'rain'}], B=[{city:'Chicago',key:'rain'}]

test('daily totals accumulate reports, find lead changes and end on the scoreboard',()=>{
  const r=run(reports(week,{Buffalo:rain(.5,0,1),Chicago:rain(.2,.6,0)}),[A,B])
  assert.equal(r.state,'daily')
  assert.deepEqual(r.days.map(d=>d.totals),[[500,200],[500,800],[1500,800],...Array(4).fill([null,null])])
  assert.deepEqual(r.changes,[1,2])
  assert.deepEqual(r.days.map(d=>d.status),['complete','complete','complete',...Array(4).fill('upcoming')])
  assert.deepEqual(r.days[2].totals,r.scores)
  assert.equal(r.days[2].teams[0][0].change,1000)
})

test('a tie is not a lead change unless the other team comes out ahead',()=>{
  assert.deepEqual(run(reports(week,{Buffalo:rain(.5,0,.1),Chicago:rain(.2,.3,0)}),[A,B]).changes,[])
  assert.deepEqual(run(reports(week,{Buffalo:rain(.5,0,0),Chicago:rain(.2,.3,.1)}),[A,B]).changes,[2])
})

test('missing reports mark a day incomplete, and a day with none is a gap',()=>{
  const r=run(reports(week,{Buffalo:rain(.5,null,null,.1),Chicago:rain(.2,.6,null,0)}),[A,B])
  assert.deepEqual(r.days.map(d=>d.status).slice(0,4),['complete','partial','none','complete'])
  assert.equal(r.days[1].teams[0][0].change,null)
  assert.equal(r.days[1].reported,1)
  assert.deepEqual(r.days[2].totals,[null,null])
  assert.deepEqual(r.days[3].totals,r.scores)
})

test('weekly settlement preserves the provisional scores before a missing rain report',()=>{
  const wet=rain(1,1,null,1,1,1,1,0)
  const history=reports(last,{Buffalo:wet,Chicago:rain(0,0,0,0,0,0,0,0)})
  const r=run(history,[A,B],last)
  assert.deepEqual(r.days[6].totals,[6000,0])
  assert.deepEqual(r.settlement,[null,0])
  assert.equal(r.days[2].status,'partial')
  const view=matchupTimeline({teams:['A','B'],format:n=>String(n??'—'),labels:()=>['Rain'],history,config:()=>({})})
  const html=view.html({week:3,weekStart:last,pair:[0,1],lineups:[A,B].map(([p])=>[{city:{name:p.city},key:p.key},{}]),scores:r.scores})
  assert.match(html,/<tfoot>.*Weekly settlement.*<td>—<\/td><td>0<\/td>/)
})

test('archive and unscored weeks produce no daily scores',()=>{
  assert.equal(run(archive,[A,B],'2022-01-24').state,'weekly')
  assert.equal(run(archive,[A,B],week).state,'unscored')
})

test('the chart steps between reports, breaks at gaps and always includes zero',()=>{
  const at=(x,y)=>({x,y})
  assert.equal(stepPath([at(50,9),at(150,5),null,at(350,4),null]),'M50 9H150V5M350 4')
  assert.deepEqual(scale([0,0]),[0,50])
  for(const values of [[0],[1500,800],[-150,40],[-500,-20],[12345]]){
    const ticks=scale(values)
    assert.ok(ticks.includes(0)&&ticks[0]<=Math.min(...values)&&ticks.at(-1)>=Math.max(...values))
    assert.ok(ticks.length>=2&&ticks.length<=7)
  }
})

test('the view labels gaps, escapes team names and offers a table for the chart',()=>{
  const history=reports(week,{Buffalo:rain(.5,null,.1),Chicago:rain(.2,.6,0)}), {config}=createScorer(history)
  const view=matchupTimeline({teams:['<b>Me</b>','Them'],format:n=>n==null?'—':(n/100).toFixed(2),labels:()=>['Rainfall 1'],history,config:()=>config})
  const lineups=[A,B].map(([p])=>[{city:{name:p.city},key:p.key},{city:{name:'Miami'},key:'flex'}])
  const options={week:4,weekStart:week,pair:[0,1],lineups,scores:[600,800]}
  const html=view.html(options)
  assert.doesNotMatch(html,/<b>Me/)
  assert.match(html,/Incomplete · 1 of 2 scoring starters/)
  assert.match(html,/Lead change/)
  assert.equal(html.match(/<th scope="row">\w{3} \d/g).length,7)
  assert.equal(html.match(/ disabled>/g).length,4)
  assert.match(html,/data-day="2"[^>]*aria-pressed="true"/)
  assert.doesNotMatch(html,/<details[^>]* open/)
  assert.equal(view.act({day:'1'},4),'[data-day="1"]')
  // Choosing a day opens its reports, and saved history brings the same day back.
  assert.match(view.html(options),/<details[^>]* open/)
  const saved=structuredClone(view.view())
  view.restore(undefined)
  assert.doesNotMatch(view.html(options),/<details[^>]* open/)
  view.restore(saved)
  assert.match(view.html(options),/No report/)
  assert.match(view.html({...options,future:true}),/Not played yet/)
  assert.doesNotMatch(view.html({...options,future:true}),/tl-chart/)
})

test('Matchups switches to Timeline and back, and keeps the choice across weeks',async()=>{
  process.env.REPLAY_WEEK='2022-01-24'
  const {showDemo}=await import('../public/demo.js')
  const main={}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const before=main.innerHTML
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  click({view:'Timeline'})
  assert.match(main.innerHTML,/Weekly totals only/)
  assert.doesNotMatch(main.innerHTML,/class="duel"|tl-chart/)
  click({week:'1'})
  assert.match(main.innerHTML,/Not played yet/)
  click({week:'-1'})
  click({view:'Lineups'})
  assert.equal(main.innerHTML,before)
})

test('the static build and the Node server both ship the timeline modules',async()=>{
  const {readFile}=await import('node:fs/promises')
  const read=path=>readFile(new URL('../'+path,import.meta.url),'utf8')
  const server=await read('server.js')
  assert.match(server,/'\/timeline\.js'/)
  assert.match(server,/'live','timeline'\]/)
  for(const file of ['timeline.js','scoring/timeline.js']) assert.equal(await read('docs/'+file),await read('public/'+file))
})
