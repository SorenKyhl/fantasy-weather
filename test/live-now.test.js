import test from 'node:test'
import assert from 'node:assert/strict'
import {falling,counts,parseReports,stationReports,liveNow,watchReports,RECHECK,FRESH_FOR} from '../public/live-now.js'

const NOW=Date.parse('2026-12-25T18:40:00Z'), MINUTE=60000
const row=(station,wxcodes,more={})=>({station,network:'NY_ASOS',utc_valid:'2026-12-25T18:29:00Z',local_valid:'2026-12-25T13:29:00',wxcodes,...more})
const stations=[{city:'Buffalo',nwsCli:'KBUF'},{city:'Miami',nwsCli:'KMIA'},{city:'Honolulu',nwsCli:'PHNL'},{city:'Fairbanks',nwsCli:null}]
const ok=data=>({ok:true,json:async()=>({data})})

test('present weather codes become plain words, and only falling precipitation counts',()=>{
  const label=codes=>falling(codes)?.label??null
  assert.equal(label('+SN BLSN'),'Heavy snow')
  assert.equal(label('-RA BR'),'Light rain')
  assert.equal(label('+TSRA'),'Heavy rain')
  assert.equal(label('-RASN'),'Light snow and rain')
  assert.equal(label('-FZRA'),'Light freezing rain')
  assert.equal(label('-DZ'),'Light drizzle')
  assert.equal(label('UP'),'Precipitation')
  for(const none of [null,'','BLSN','DRSN','VCSH','VCTS','TS','BR','FG','HZ FU']) assert.equal(falling(none),null,String(none))
})

test('rain slots count any precipitation, snow slots only frozen, temperature nothing',()=>{
  const snow=falling('-SN'), rain=falling('RA'), hail=falling('GR'), sleet=falling('PL')
  for(const key of ['rain','flex']) for(const sky of [snow,rain,hail,sleet]) assert.ok(counts(sky,key))
  for(const key of ['snow','snowBelt','sunBelt']) assert.deepEqual([snow,sleet,rain,hail].map(sky=>counts(sky,key)),[true,true,false,false])
  assert.ok(!counts(snow,'temperature'))
  assert.ok(!counts(null,'rain'))
})

test('reports keep airport stations only and reject unreadable replies',()=>{
  const reports=parseReports({data:[
    row('BUF','+SN'),row('BUF',null,{network:'NY_DCP'}),row('XYZ','RA'),
    row('PHNL','RA',{network:'HI_ASOS',local_valid:'2026-12-25T08:38:00'}),row('MIA','RA',{utc_valid:null})]},['KBUF','PHNL','KMIA'])
  assert.deepEqual([...reports.keys()],['KBUF','PHNL'])
  assert.equal(reports.get('KBUF').sky.label,'Heavy snow')
  assert.throws(()=>parseReports({},['KBUF']))
  assert.throws(()=>parseReports({data:[]},['KBUF']))
})

test('one request covers every station, at most every ten minutes even after a failure',async()=>{
  let now=NOW, fail=false
  const urls=[]
  const reports=stationReports(stations,async url=>{urls.push(url);if(fail) throw Error('offline');return ok([row('BUF','-SN')])},()=>now)
  assert.equal(reports.loaded(),false)
  await Promise.all([reports.refresh(),reports.refresh()])
  assert.equal(urls.length,1)
  assert.match(urls[0],/station=BUF&station=MIA&station=PHNL$/)
  assert.equal(reports.at('Buffalo').sky.label,'Light snow')
  assert.equal(reports.at('Miami'),null)
  assert.equal(reports.at('Fairbanks'),null)
  now+=RECHECK-1
  await reports.refresh()
  assert.equal(urls.length,1)
  fail=true
  now+=1
  await reports.refresh()
  await reports.refresh()
  assert.equal(urls.length,2)
  assert.ok(reports.at('Buffalo'),'a failed check keeps the last good report')
  now=Date.parse('2026-12-25T18:29:00Z')+FRESH_FOR+1
  assert.equal(reports.at('Buffalo'),null,'until it is stale')
})

const teams=['Soren','<b>Pat']
const cities=[['Buffalo','snow'],['Miami','snow'],['Buffalo','temperature'],['Miami','rain']]
function view(list,{replaying=false,loaded=true}={}){
  const found=new Map(list)
  return liveNow({reports:{at:city=>found.get(city)??null,loaded:()=>loaded},weeks:['2026-12-21','2026-12-28'],replaying,teams,
    labels:()=>['Snowfall 1','Snowfall 2','Temperature 1','Bench'],
    lineup:()=>cities.map(([name,key])=>({city:{name},key})),
    eligible:(city,key)=>({ok:city!=='Miami'||key!=='snow'})})
}
const at=(codes,date='2026-12-25')=>({at:NOW,date,sky:falling(codes)})

test('a matchup marks only starters whose slot can score what is falling',()=>{
  const now=view([['Buffalo',at('+SN')],['Miami',at('SN')]])
  assert.match(now.slot('city',0,0,1),/Heavy snow</)
  assert.equal(now.slot('city',0,1,1),'<span data-now="city:0:1:1"></span>','ineligible for snow')
  assert.equal(now.slot('city',0,2,1),'<span data-now="city:0:2:1"></span>','temperature slot')
  assert.match(now.slot('city',0,3,1),/Snow</,'bench rows still say what is falling')
  assert.match(now.slot('team',0,1),/>1<span/,'but never count toward the team')
  assert.match(now.slot('key',1),/Unofficial/)
  const panel=now.slot('matchup',0,1,1)
  assert.match(panel,/Unofficial/)
  assert.match(panel,/not yet scored/)
  assert.ok(panel.includes('&lt;b&gt;Pat') && !panel.includes('<b>Pat'))
})

test('falling now is one collapsed line that stays open once opened',()=>{
  const sum=list=>view(list).slot('matchup',0,1,1).match(/<summary>.*?<\/summary>/s)[0]
  assert.match(sum([['Buffalo',at('+SN')]]),/2 starters · Buffalo, Buffalo|Buffalo · Heavy snow/)
  assert.match(sum([['Buffalo',at(null)]]),/No rain or snow/)
  const now=view([['Buffalo',at('+SN')]])
  assert.doesNotMatch(now.slot('matchup',0,1,1),/<details[^>]* open/)
  now.keep({querySelector:()=>({open:true})})
  assert.match(now.slot('matchup',0,1,1),/<details class="now-panel" open>/)
  now.keep({querySelector:()=>null})
  assert.match(now.slot('matchup',0,1,1),/<details class="now-panel" open>/,'a page without the panel forgets nothing')
})

test('replays, other weeks and quiet weather show no live activity',()=>{
  const snowing=[['Buffalo',at('+SN')]]
  for(const [view_,...args] of [['matchup',0,1,1],['team',0,1],['cities',0,1],['key',1],['city',0,0,1],['profile',0]])
    assert.match(view(snowing,{replaying:true}).slot(view_,...args),/^<span data-now="[^"]+"><\/span>$/)
  assert.doesNotMatch(view(snowing).slot('matchup',0,1,2),/Falling now/)
  assert.match(view([['Buffalo',at(null)]]).slot('matchup',0,1,1),/No rain or snow falling/)
  // Early Monday belongs to the new week, though its reports start scoring later.
  const monday=view([['Buffalo',at('-SN','2026-12-28')]])
  assert.match(monday.slot('city',0,0,2),/Light snow/)
  assert.doesNotMatch(monday.slot('city',0,0,1),/snow/)
})

test('live reports never reach scoring, and a failed check says so without hiding the matchup',async t=>{
  t.mock.timers.enable({apis:['Date'],now:NOW})
  const quiet=view([])
  assert.match(quiet.slot('matchup',0,1,1),/unavailable right now/)
  assert.match(view([],{loaded:false}).slot('matchup',0,1,1),/Checking/)
  delete process.env.REPLAY_WEEK
  const {showDemo,standings,total}=await import('../public/demo.js')
  const before=JSON.stringify([standings(),total(0,4),total(0,4,'projected')])
  const {current,dates}=await import('../public/scoring/replay.js')
  let codes=null
  const reports={at:()=>({at:NOW,date:dates[current-1],sky:falling(codes)}),loaded:()=>true}
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[],reports},'Matchups')
  const points=()=>[...main.innerHTML.matchAll(/class="(?:points|stat)"[^]*?<\/(?:div|button)>/g)].map(m=>m[0])
  const dry=points()
  assert.match(main.innerHTML,/No rain or snow falling/)
  codes='+SN'
  main.onclick({target:{closest:()=>({dataset:{focus:'0'}})}})
  assert.match(main.innerHTML,/Falling now/)
  assert.deepEqual(points(),dry)
  assert.equal(JSON.stringify([standings(),total(0,4),total(0,4,'projected')]),before)
  leave()
})

test('checks pause while the page is hidden and stop when the league closes',async()=>{
  let checks=0, tick, visible
  const document={hidden:true,addEventListener:(_,f)=>{visible=f},removeEventListener:()=>{visible=null}}
  const win={document,setInterval:f=>{tick=f},clearInterval:()=>{tick=null}}
  const stop=watchReports({refresh:async()=>{checks++}},()=>{},win)
  tick()
  assert.equal(checks,0)
  document.hidden=false
  visible()
  assert.equal(checks,1)
  stop()
  assert.deepEqual([tick,visible],[null,null])
})
