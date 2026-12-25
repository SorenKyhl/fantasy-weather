import test from 'node:test'
import assert from 'node:assert/strict'
// Pin the replay to Jan 2022 so results don't change with today's weather.
process.env.REPLAY_WEEK ??= '2022-01-24'
const {games,lineup,total,standings} = await import('../public/demo.js')

test('all eight demo teams meet each other exactly once',()=>{
  const pairs=new Set()
  for(let w=1;w<=7;w++){
    assert.equal(new Set(games(w).flat()).size,8)
    for(const pair of games(w)) pairs.add(pair.sort().join('-'))
  }
  assert.equal(pairs.size,28)
})

test('demo records cover completed weeks and totals exclude reserves',()=>{
  const cities=new Set()
  for(const {id,w,l,t,points} of standings()){
    assert.equal(w+l+t,4)
    assert.equal(points,total(id,1)+total(id,2)+total(id,3)+total(id,4))
    const roster=lineup(id,4)
    roster.forEach(p=>cities.add(p.city.name))
    for(const field of ['score','projected']){
      assert.equal(total(id,4,field),roster.slice(0,7).reduce((sum,p)=>sum+p[field],0))
    }
  }
  assert.equal(cities.size,64)
})

test('city logs agree with matchup points and projections at each position',async()=>{
  const {cityStats}=await import('../public/demo.js')
  for(let id=0;id<8;id++) {
    for(const p of lineup(id,4)){
      const log=cityStats(p.index,p.pos)
      assert.equal(log.proj,p.projected)
      assert.equal(cityStats(p.index,p.pos,4).points,p.score)
      assert.equal(log.points,log.weeks.slice(0,4).reduce((sum,w)=>sum+w.score,0))
    }
  }
})

test('replay uses NOAA observations and scores its projection in the same units',async()=>{
  const {configure,replay}=await import('../public/scoring/replay.js')
  const result=replay('Buffalo','snow',4)
  assert.equal(result.observed,5.2)
  assert.equal(result.points,26) // 52 tenths x 0.5
  assert.equal(result.projected,47.67)
  assert.equal(replay('Miami','snow',4).points,null)
  try {
    configure('snow','raw')
    assert.equal(lineup(0,4)[2].score,520)
    configure('snowSlots','split')
    const teams=Array.from({length:8},(_,i)=>lineup(i,4))
    assert.equal(new Set(teams.flat().map(p=>p.index)).size,64)
    assert.equal(total(0,4),teams[0].slice(0,-1).reduce((sum,p)=>sum+p.score,0))
  } finally {configure('reset')}
})

test('both snow modes have seven starters and a bench with only the best flex result counted',async()=>{
  const {configure,replay}=await import('../public/scoring/replay.js')
  try {
    for(const mode of ['single','split']){
      configure('snowSlots',mode)
      const snow=mode==='split'?['snowBelt','sunBelt']:['snow','snow']
      for(let id=0;id<8;id++) for(let week=1;week<=7;week++){
        const team=lineup(id,week)
        assert.equal(team.length,8)
        const keys=['rain','rain',...snow,'temperature','temperature']
        const expected=keys.map((key,i)=>replay(team[i].city.name,key,week).points)
        const flex=team[6]
        const best=Math.max(...keys.map(k=>replay(flex.city.name,k,week).points).filter(Number.isFinite))
        assert.equal(flex.score,Math.round(best*100))
        assert.equal(total(id,week),[...expected,best].reduce((sum,n)=>sum+Math.round(n*100),0))
      }
    }
  } finally { configure('reset') }
})

test('demo header separates week navigation from league context',async()=>{
  const {showDemo}=await import('../public/demo.js')
  const main={}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  const header=()=>main.innerHTML.split('class="schedule"')[0]
  assert.match(header(),/Summit League/)
  assert.match(header(),/Previous week/)
  click({week:'1'})
  for(const page of ['Cities','Scoring','Standings']){
    click({page})
    assert.ok(header().includes(`<h1 tabindex="-1">${page}</h1>`))
    assert.doesNotMatch(header(),/Previous week/)
    assert.match(header(),page==='Standings'?/Through week 4/:/League week 4/)
  }
  assert.match(main.innerHTML,/class="schedule".*Week 5 matchups.*Previous week/s)
  click({page:'Matchups'})
  assert.match(header(),/value="5" selected/)
})

test('persistent navigation opens Team once and releases demo handlers for the draft',async()=>{
  const {showDemo}=await import('../public/demo.js')
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  click({week:'2'})
  click({page:'Team'})
  assert.match(main.innerHTML,/class="pool team-page"/)
  assert.match(main.innerHTML,/value="6" selected/)
  assert.equal(main.innerHTML.match(/data-page="Team"/g).length,1)
  assert.equal(main.innerHTML.match(/aria-current="page"/g).length,1)
  assert.equal(main.innerHTML.match(/aria-label="Week"/g).length,1)
  assert.deepEqual([...main.innerHTML.matchAll(/data-group="(\w+)"/g)].map(m=>m[1]),['League','Weather'])
  click({focus:'0'})
  assert.match(main.innerHTML,/Week 6 matchups/)
  leave()
  for(const event of ['onclick','onchange','oninput','onkeydown','onfocusout']) assert.equal(main[event],null)
})

test('unfinished game odds scale with uncertainty and never declare a winner',async()=>{
  const {winChance}=await import('../public/demo.js')
  assert.equal(winChance(0,3000,1),50)
  assert.equal(winChance(100000,3000,1),99)
  assert.equal(winChance(-100000,3000,1),1)
  assert.ok(winChance(1100,3000,3/7)<90)
  assert.ok(winChance(1100,3000,1)<winChance(1100,3000,3/7))
  assert.equal(winChance(1100,3000,1),winChance(11000,30000,1))
})

test('upcoming matchups lead with projected scores and preserve final results',async()=>{
  const {showDemo}=await import('../public/demo.js')
  const main={}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const before=main.innerHTML
  assert.match(before,/FINAL/)
  const step=week=>main.onclick({target:{closest:()=>({dataset:{week}})}})
  step('1')
  assert.ok(main.innerHTML.includes((total(0,5,'projected')/100).toFixed(2)+'<small>Projected'))
  assert.match(main.innerHTML,/aria-label="Projection for Seattle">[0-9]/)
  step('-1')
  assert.equal(main.innerHTML,before)
})

test('returning from a city profile restores the filtered list',async()=>{
  const {showDemo}=await import('../public/demo.js')
  const history={
    replaceState(state){this.state=state},
    pushState(state){this.previous=this.state; this.state=state}
  }
  const win={history,location:{hash:'#cities'},addEventListener(){},scrollTo(){}}
  const main={ownerDocument:{defaultView:win,addEventListener(){}},querySelector:()=>null}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Cities')
  const pool={}
  main.querySelector=selector=>selector==='#pool'?pool:null
  main.oninput({target:{type:'search',value:'Cinc'}})
  const profile=pool.innerHTML.match(/data-profile="(\d+)"/)[1]
  main.onclick({target:{closest:()=>({dataset:{profile,pos:'0'}})}})
  assert.equal(history.previous.city.query,'Cinc')
})
