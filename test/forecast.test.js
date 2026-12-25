import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {parseForecast,forecastLoader,cityForecast,localDate,freshness,condition}=await import('../public/forecast.js')
const {forecastCard,forecastCredit}=await import('../public/forecast-card.js')
const {forecastResults,forecastView}=await import('../public/forecast-view.js')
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

test('saved forecast covers every league city with a week of dated days',()=>{
  const saved=parseForecast(JSON.parse(read('public/data/weather-forecast.json')))
  assert.deepEqual(Object.keys(saved.cities).sort(),catalog.map(c=>c.name).sort())
  for(const [name,{days}] of Object.entries(saved.cities)){
    assert.equal(days.length,7,name)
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

test('card shows units, local days and small amounts, and never fills in missing values',()=>{
  const html=forecastCard(buffalo,snapshot,now)
  assert.match(html,/Local days, EST/)
  assert.match(html,/<table aria-label="Buffalo daily forecast">/)
  assert.match(html,/Today<small>1\/10/)
  assert.match(html,/Sun<small>1\/11/)
  assert.match(html,/High <small>°F<\/small><\/th><td>32°/)
  assert.match(html,/Low <small>°F<\/small><\/th><td>0°/)
  assert.match(html,/Precip <small>in<\/small><\/th><td>&lt;\.01/)
  assert.match(html,/Snow <small>in<\/small><\/th><td>4\.5/)
  assert.match(html,/aria-label="Snow"/)
  assert.equal(condition(1234).icon,null)
  const gap={fetchedAt,cities:{Buffalo:{timezone:'America/New_York',days:[{date:'2026-01-10',code:null,high:null,low:20,chance:0,precip:0,snow:null}]}}}
  assert.equal(forecastCard(buffalo,gap,now).match(/Not available/g).length,3)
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
  for(const file of ['forecast.js','forecast-card.js','forecast-view.js','data/weather-forecast.json'])
    assert.equal(read('docs/'+file),read('public/'+file),file)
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
