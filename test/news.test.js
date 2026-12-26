import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,lineup}=await import('../public/demo.js')
const {cityStories,opportunities}=await import('../public/news.js')
const {configure,replay,weather,current,dates}=await import('../public/scoring/replay.js')
const {catalog}=await import('../public/cities.js')

function open(page='News'){
  const main={querySelector:()=>null}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},page)
  return {main,click:dataset=>main.onclick({target:{closest:()=>({dataset})}})}
}
const available=()=>({label:'Free agent',available:true})

test('news stories match recorded weather and never use unplayed weeks',()=>{
  const stories=cityStories(catalog)
  assert.ok(stories.length)
  const field={rain:'rain',snow:'snow',temperature:'temp'}
  for(const s of stories){
    assert.ok(s.week===current||s.week===current-1)
    assert.equal(s.from,dates[s.week-1])
    assert.ok(s.replay&&s.complete)
    assert.ok(s.atLeast/s.baselineWeeks<=.1)
    const actual=weather(s.city.name,field[s.kind],s.week).actual
    if(s.kind==='temperature') assert.ok(s.body[0].includes(actual.toFixed(1)))
    else assert.equal(s.value,actual)
    assert.equal(s.points,replay(s.city.name,s.key,s.week).points)
  }
  assert.equal(new Set(stories.map(s=>s.week+s.city.name)).size,stories.length)
  const boston=cityStories(catalog.filter(c=>c.name==='Boston')).find(s=>s.week===4)
  assert.equal(boston.headline,'Boston had 24.3 inches of snow')
})

test('unusual snow replaces precipitation from the same storm',()=>{
  const boston=cityStories(catalog.filter(c=>c.name==='Boston')).filter(s=>s.week===4)
  assert.deepEqual(boston.map(s=>s.kind),['snow'])
  // Melted snow is part of the precipitation total, so the two are never both reported.
  assert.ok(weather('Boston','rain',4).actual>.5)
})

test('scoring rules change points but not which weather is news',()=>{
  const summary=()=>cityStories(catalog).map(s=>s.headline).sort()
  const before=summary()
  try{
    configure('snow','raw')
    configure('snowSlots','split')
    assert.deepEqual(summary(),before)
    for(const s of cityStories(catalog)) assert.ok(s.points!=null||s.reason)
    assert.doesNotMatch(open().main.innerHTML,/undefined|NaN|data-pos="-1"/)
  }finally{configure('reset')}
})

test('opportunities compare prior-year averages with the weakest starter',()=>{
  const team=lineup(0,5)
  const found=opportunities(catalog,team,available)
  assert.ok(found.length)
  for(const s of found){
    assert.ok(s.gain>0)
    assert.equal(s.week,5)
    assert.ok(s.prior.length>=2)
    assert.ok(s.prior.every(p=>p.weekStart<dates[current-1]))
    const mean=s.prior.reduce((sum,p)=>sum+p.points,0)/s.prior.length
    assert.ok(Math.abs(mean-s.projected)<.006)
    const starters=team.slice(0,-1).filter(p=>p.key===s.key)
    assert.equal(s.starterProjected,Math.min(...starters.map(p=>p.projected))/100)
  }
  const benchOnly=opportunities(catalog,team,()=>({label:'Taken',available:false}))
  assert.ok(benchOnly.every(s=>s.index===team.at(-1).index))
})

test('News sits under Weather, labels replays and links to city profiles and back',()=>{
  const {main,click}=open('Matchups')
  click({page:'News'})
  assert.match(main.innerHTML,/<h1 tabindex="-1">News<\/h1>/)
  assert.match(main.innerHTML,/id="nav-Weather"[^]*data-page="News" aria-current="page"/)
  const sections=main.innerHTML.split('<section><h2>').slice(1)
  assert.equal(sections.length,3)
  for(const section of sections){
    const cards=section.split('<article').slice(1)
    assert.ok(cards.length)
    // The label sits under the heading when every story shares it, otherwise on each story.
    const labels=section.match(/<b class="replay">Replay<\/b> · <b class="(observed|projected)">/g)
    assert.ok(section.split('<article')[0].includes('news-meta')?labels.length===1:labels.length===cards.length)
    for(const card of cards) assert.match(card,/data-profile="\d+" data-pos="\d+"/)
  }
  assert.match(main.innerHTML,/Past-year averages, not forecasts/)
  const [,index,pos]=main.innerHTML.match(/<h3><button data-profile="(\d+)" data-pos="(\d+)"/)
  const name=catalog[index].name
  click({profile:index,pos})
  // The profile opens over News, which stays as it was.
  assert.match(main.innerHTML,/<h1 tabindex="-1">News/)
  click({action:'leave-profile'})
  assert.match(main.innerHTML,/class="news-page pool"/)
})

test('the static demo ships the news module and both hosts accept #news',()=>{
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.equal(read('docs/news.js'),read('public/news.js'))
  assert.match(read('server.js'),/'\/news\.js'/)
  assert.match(read('public/routes.js'),/'#news'/)
})
