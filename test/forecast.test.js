import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {parseForecast,forecastLoader,cityForecast,localDate,freshness,condition}=await import('../public/forecast.js')
const {forecastCard,forecastCredit}=await import('../public/forecast-card.js')
const {forecastResults,forecastView}=await import('../public/forecast-view.js')
const {forecastPoints,pointLevels}=await import('../public/forecast-points.js')
const {createScorer,loadHistory}=await import('../public/scoring/index.js')
const {normalize,requestUrl}=await import('../scripts/update-forecast.mjs')
const {catalog}=await import('../public/cities.js')
const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')

const HOUR=3600000
const fetchedAt='2026-01-10T06:00:00.000Z', now=Date.parse(fetchedAt)
const days=(...dates)=>dates.map(date=>({date,code:73,high:31.6,low:-.4,chance:62,precip:.004,snow:4.465}))
const snapshot={fetchedAt,cities:{
  Buffalo:{timezone:'America/New_York',days:days('2026-01-09','2026-01-10','2026-01-11')},
  Honolulu:{timezone:'Pacific/Honolulu',days:days('2026-01-09','2026-01-10','2026-01-11')},
}}
const buffalo={name:'Buffalo',state:'NY'}

test('saved forecast covers every league city with enough days to score this week and next',()=>{
  const saved=parseForecast(JSON.parse(read('public/data/weather-forecast.json')))
  assert.deepEqual(Object.keys(saved.cities).sort(),catalog.map(c=>c.name).sort())
  for(const [name,{days}] of Object.entries(saved.cities)){
    assert.equal(days.length,22,name)
    days.forEach((d,i)=>i&&assert.equal(Date.parse(d.date)-Date.parse(days[i-1].date),24*HOUR))
  }
})

test('days start at each city\'s own local date',()=>{
  // 06:00 UTC is already the 10th in Buffalo and still the 9th in Honolulu.
  assert.equal(localDate('America/New_York',now),'2026-01-10')
  assert.deepEqual(cityForecast(snapshot,'Buffalo',now).days.map(d=>d.date),['2026-01-10','2026-01-11'])
  assert.equal(cityForecast(snapshot,'Honolulu',now).days.length,3)
  assert.equal(cityForecast(snapshot,'Buffalo',now+72*HOUR).status,'expired')
  assert.equal(cityForecast(snapshot,'Atlantis',now).status,'missing')
  assert.equal(cityForecast(snapshot,'constructor',now).status,'missing')
})

test('card shows local days, snow or rain amounts, and never fills in missing values',()=>{
  const html=forecastCard(buffalo,snapshot,now)
  assert.match(html,/<table aria-label="Buffalo daily forecast">/)
  assert.match(html,/>Today<\/th><th scope="col">Sun</)
  assert.match(html,/High <\/span>32°/)
  assert.match(html,/Low <\/span>0°/)
  assert.match(html,/4\.5″<small>snow/)
  assert.match(html,/aria-label="Snow"/)
  assert.equal(condition(1234).icon,null)
  const one=day=>forecastCard(buffalo,{fetchedAt,cities:{Buffalo:{timezone:'America/New_York',days:[{date:'2026-01-10',code:3,high:40,low:20,precip:0,snow:0,...day}]}}},now)
  assert.match(one({precip:.14}),/0\.1″<small>rain/)
  assert.match(one({precip:1.6,snow:.6}),/1\.6″<small>rain/)
  assert.match(one({precip:.01}),/Little or none/)
  assert.equal(one({code:null,high:null,snow:null}).match(/Not available/g).length,3)
  assert.match(forecastCard({name:'Atlantis',state:'XX'},snapshot,now),/No forecast is available/)
  assert.match(forecastCard(buffalo,snapshot,now+72*HOUR),/forecast has ended/)
})

test('results carry attribution, age, and loading, offline and stale messages',()=>{
  assert.match(forecastCredit(snapshot,now+2*HOUR),/open-meteo\.com.*CC BY 4\.0.*2 hours ago/s)
  assert.equal(freshness(snapshot,now+12*HOUR).stale,false)
  assert.equal(freshness(snapshot,now+13*HOUR).stale,true)
  assert.match(freshness(snapshot,now-HOUR).label,/less than an hour/)
  const show=(result,at=now)=>forecastResults([buffalo],result,at)
  assert.match(show(null),/Loading/)
  assert.doesNotMatch(show({snapshot,error:null}),/role="status"/)
  assert.match(show({snapshot,error:null},now+13*HOUR),/fetched 13 hours ago, so conditions/)
  assert.match(show({snapshot:null,error:Error('offline')}),/Could not load.*data-retry/s)
  assert.match(show({snapshot,error:Error('offline')}),/data-retry.*forecast-card/s)
})

test('loader shares one request, rechecks after a while and keeps the last good copy offline',async()=>{
  let calls=0, clock=now, online=true
  const load=forecastLoader(async()=>{calls++;if(!online) throw Error('offline');return {ok:true,json:async()=>snapshot}},()=>clock)
  await Promise.all([load(),load()])
  await load()
  assert.equal(calls,1)
  clock+=HOUR;online=false
  const offline=await load()
  assert.equal(calls,2)
  assert.equal(offline.snapshot,snapshot)
  assert.equal(offline.error.message,'offline')
  online=true
  assert.equal((await load()).error,null)
  const broken=await forecastLoader(async()=>({ok:true,json:async()=>({})}))()
  assert.equal(broken.snapshot,null)
  assert.ok(broken.error)
  assert.equal((await forecastLoader(async()=>({ok:false,status:404}))()).error.message,'HTTP 404')
})

test('one request covers every station, and unexpected responses are rejected',()=>{
  const stations=[{city:'Buffalo',lat:42.95,lon:-78.74,elevationM:241},{city:'Miami',lat:25.8,lon:-80.3,elevationM:9}]
  const url=new URL(requestUrl(stations))
  assert.equal(url.searchParams.get('latitude'),'42.95,25.8')
  const result=s=>({latitude:s.lat,longitude:s.lon,timezone:'America/New_York',
    daily_units:{weather_code:'wmo code',temperature_2m_max:'°F',temperature_2m_min:'°F',precipitation_probability_max:'%',precipitation_sum:'inch',snowfall_sum:'inch'},
    daily:{time:['2026-01-10'],weather_code:[3],temperature_2m_max:[40],temperature_2m_min:[30],precipitation_probability_max:[null],precipitation_sum:[0],snowfall_sum:[0]}})
  const good=stations.map(result)
  assert.deepEqual(normalize(good,stations,fetchedAt).cities.Miami.days,[{date:'2026-01-10',code:3,high:40,low:30,chance:null,precip:0,snow:0}])
  assert.throws(()=>normalize(good.slice(1),stations,fetchedAt),/expected 2/)
  assert.throws(()=>normalize([...good].reverse(),stations,fetchedAt),/wrong location/)
  assert.throws(()=>normalize([good[0],{...good[1],daily_units:{...good[1].daily_units,snowfall_sum:'cm'}}],stations,fetchedAt),/snowfall_sum is in cm/)
})

test('Forecast opens from Weather and its files ship with the server and static builds',async()=>{
  const {showDemo}=await import('../public/demo.js')
  const mounted={querySelector:()=>({})}
  const main={querySelector:()=>mounted}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Forecast')
  assert.match(main.innerHTML,/<h1 tabindex="-1">Forecast<\/h1>/)
  assert.match(main.innerHTML,/data-page="Forecast" aria-current="page"/)
  assert.match(main.innerHTML,/class="forecast-page"/)
  assert.doesNotMatch(main.innerHTML,/Previous week/)
  assert.match(mounted.innerHTML,/All 72 cities/)
  leave()
  for(const file of ['forecast.js','forecast-points.js','forecast-card.js','forecast-view.js','data/weather-forecast.json'])
    assert.equal(read('docs/'+file),read('public/'+file),file)
  for(const name of ['forecast','forecast-points','forecast-card','forecast-view']) assert.ok(read('server.js').includes(`'/${name}.js'`),name)
})

test('a page left open refreshes when it is seen again, until it is replaced',async()=>{
  const page=Object.assign(new EventTarget(),{visibilityState:'visible'}), parts={select:{},'.forecast-results':{}}
  const root={isConnected:true,ownerDocument:page,querySelector:key=>parts[key]}
  let loads=0
  forecastView({catalog:[buffalo],teams:['Team'],roster:()=>[0],load:async()=>{loads++;return {snapshot,error:null}}}).mount(root)
  const seen=()=>page.dispatchEvent(new Event('visibilitychange'))
  assert.equal(loads,1)
  seen()
  assert.equal(loads,2)
  page.visibilityState='hidden';seen()
  assert.equal(loads,2)
  page.visibilityState='visible';root.isConnected=false;seen()
  assert.equal(loads,2)
})

const history=await loadHistory(undefined,{live:false})
const addDays=(date,n)=>new Date(Date.parse(date)+n*24*HOUR).toISOString().slice(0,10)
// Wednesday January 7, 2026 in Buffalo. The scoring week starts Monday the 5th.
const wednesday=Date.parse('2026-01-07T17:00:00Z')
const outlook=(count,day)=>({fetchedAt:'2026-01-07T17:00:00Z',cities:{Buffalo:{timezone:'America/New_York',
  days:Array.from({length:count},(_,i)=>({date:addDays('2025-12-31',i),code:73,chance:50,high:30,low:20,precip:.1,snow:1,...day}))}}})
const station=history.stations.find(s=>s.city==='Buffalo').id

test('predicted points score whole weeks from past reports plus the forecast',()=>{
  const report={high:30,low:20,precip:.5,snow:null}
  const daily={[station]:{'2026-01-05':report,'2026-01-06':report,'2026-01-07':{...report,precip:9}}}
  const [week,next]=forecastPoints(outlook(22),{...history,daily},{},wednesday).city('Buffalo')
  assert.deepEqual([week.start,week.end,next.start],['2026-01-05','2026-01-11','2026-01-12'])
  const points=w=>Object.fromEntries(w.scores.map(s=>[s.label,s.points]))
  // Two reported days of 0.5 in, then five forecast days of 0.1 in. Today's partial report is ignored,
  // and the forecast file fills in the snow the reports left out.
  assert.equal(points(week).Rain,15)
  assert.equal(points(week).Snow,35)
  assert.equal(points(next).Rain,7)
  assert.ok(Number.isFinite(points(next).Temp))
})

test('predicted points follow the league rules and never score part of a week',()=>{
  const snow=(count,config)=>forecastPoints(outlook(count),history,config,wednesday).city('Buffalo').map(w=>w.scores[1])
  assert.equal(snow(22,{fixed:{snow:{points:1,per:.1}}})[0].points,70)
  assert.equal(snow(22,{snowSlots:'split'})[0].key,'snowBelt')
  const [week,next]=snow(14)
  assert.equal(week.points,35)
  assert.equal(next.points,null)
  assert.match(next.reason,/whole week/)
  assert.equal(forecastPoints(outlook(22),history,{},wednesday).city('Atlantis'),null)
})

test('cards color big weeks, label them in words and explain empty cells',()=>{
  const levels=pointLevels(createScorer(history),['2026-01-05'])
  assert.ok(0<levels[0]&&levels[0]<levels[1]&&levels[1]<levels[2],levels.join())
  const points={...forecastPoints(outlook(22),history,{},wednesday),levels:[10,20,30]}
  const html=forecastCard(buffalo,outlook(22),wednesday,points)
  assert.match(html,/aria-label="Buffalo predicted points"/)
  assert.match(html,/class="points-3"><span class="sr-only">huge <\/span>35<small>7\.0″</)
  assert.match(html,/<td>7<small>0\.70″</)
  assert.match(forecastCard(buffalo,outlook(14),wednesday,{...forecastPoints(outlook(14),history,{},wednesday),levels:[]}),/aria-label="The forecast does not cover/)
  assert.doesNotMatch(forecastCard(buffalo,outlook(22),wednesday),/predicted points/)
})

test('each day shows the points it adds, and the days add up to the week',()=>{
  const warm=outlook(22), all=warm.cities.Buffalo.days
  all.find(d=>d.date==='2026-01-08').high=90
  all.find(d=>d.date==='2026-01-09').high=0
  const points=forecastPoints(warm,history,{},wednesday), [week,next]=points.city('Buffalo')
  for(const w of [week,next]) for(const s of w.scores){
    assert.equal(Object.keys(s.days).length,7)
    assert.ok(Math.abs(Object.values(s.days).reduce((a,b)=>a+b.points,0)-s.points)<.011,s.label)
  }
  const [rain,snow,temp]=week.scores
  assert.ok(Math.abs(rain.days['2026-01-08'].points-1)<.001)
  assert.ok(Math.abs(snow.days['2026-01-08'].points-5)<.001)
  assert.ok(Object.values(temp.days).some(d=>d.points<0),'a day back toward normal takes points away')
  const html=forecastCard(buffalo,warm,wednesday,points)
  assert.match(html,/<th scope="row">Snow<\/th>(<td>5<small>1\.0″<\/small><\/td>){7}/)
  assert.match(html,/<th scope="row">Temp<\/th>.*<small>[+]\d+°<\/small>.*<small>−\d+°/)
  assert.doesNotMatch(html,/<small>(snow|rain)/)
  // Traces can round up to a point together. The day that tips it still says why.
  const trace=forecastPoints(outlook(22,{precip:.004,snow:0}),history,{},wednesday)
  assert.match(forecastCard(buffalo,outlook(22,{precip:.004,snow:0}),wednesday,{...trace,city:name=>trace.city(name).map(w=>({...w,scores:w.scores.map(s=>({...s,days:Object.fromEntries(Object.entries(s.days).map(([d,v])=>[d,{...v,points:1}]))}))}))}),/1<small>&lt;\.01″/)
  // A partly covered week still has points for the days it does cover.
  assert.equal(Object.keys(forecastPoints(outlook(14),history,{},wednesday).city('Buffalo')[1].scores[1].days).length,2)
  // Cities that can't score snow get no snow row.
  const miami=outlook(22);miami.cities={Miami:miami.cities.Buffalo}
  assert.doesNotMatch(forecastCard({name:'Miami',state:'FL'},miami,wednesday,forecastPoints(miami,history,{},wednesday)),/scope="row">Snow/)
})
