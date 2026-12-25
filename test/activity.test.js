import test from 'node:test'
import assert from 'node:assert/strict'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,games,lineup,standings,total}=await import('../public/demo.js')
const {activityPage,resultEvents}=await import('../public/activity.js')
const {configure}=await import('../public/scoring/replay.js')

const league={weeks:4,games,total,lineup,labels:()=>Array(8).fill('Slot'),teams:[...'ABCDEFGH'],format:n=>(n/100).toFixed(2)}

function open(page='Activity',extra={}){
  const main={querySelector:()=>null,...extra}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},page)
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  const change=(name,value)=>main.onchange({target:{name,value,closest:()=>null}})
  return {main,click,change,leave}
}

test('results cover each completed matchup once, with stable ids and scores that match standings',()=>{
  const events=resultEvents(league)
  const results=events.filter(e=>e.type==='result')
  assert.equal(results.length,16)
  assert.equal(new Set(events.map(e=>e.id)).size,events.length)
  for(let week=1;week<=4;week++) assert.ok(results.some(e=>e.id===`result:${week}:0`))
  const wins=Array(8).fill(0)
  for(const e of results) if(!e.text.includes('tied')) wins[e.badge]++
  for(const {id,w} of standings()) assert.equal(wins[id],w)
  try{
    configure('snow','raw')
    assert.deepEqual(resultEvents(league).filter(e=>e.type==='result').map(e=>e.id),results.map(e=>e.id))
  }finally{configure('reset')}
})

test('unscored matchups and unfinished weeks create no events',()=>{
  assert.deepEqual(resultEvents({...league,weeks:0}),[])
  assert.deepEqual(resultEvents({...league,total:()=>null}),[])
  assert.ok(resultEvents({...league,weeks:3}).every(e=>e.week<=3))
})

test('ties name both teams and never pick a high scorer',()=>{
  const events=resultEvents({...league,weeks:1,total:()=>500})
  assert.ok(events.filter(e=>e.type==='result').every(e=>/ and .* tied/.test(e.text)))
  assert.ok(!events.some(e=>e.type==='high-score'))
})

test('Activity follows standings on the League page, filters, and opens the matchup behind a result',()=>{
  const {main,click,change}=open()
  assert.match(main.innerHTML,/<h1 tabindex="-1">Activity/)
  assert.match(main.innerHTML,/data-page="League" aria-current="page"/)
  assert.equal(main.innerHTML.match(/aria-current/g).length,1)
  click({page:'League'})
  assert.ok(main.innerHTML.indexOf('>Standings</h2>')<main.innerHTML.indexOf('>Activity</h2>'))
  click({page:'Activity'})
  assert.match(main.innerHTML,/Jan 24 – Jan 30/)
  click({feed:'Moves'})
  assert.match(main.innerHTML,/No transactions yet/)
  change('activity-team','3')
  assert.match(main.innerHTML,/Brent hasn’t made any moves/)
  click({feed:'Results'})
  assert.equal(main.innerHTML.match(/class="event"/g).length,4)
  click({feed:'reset'})
  assert.match(main.innerHTML,/data-feed="All" aria-pressed="true"/)
  click({focus:'0',at:'2'})
  assert.match(main.innerHTML,/Week 2 matchups/)
  click({page:'Activity'})
  click({profile:'5',pos:'0'})
  click({action:'leave-profile'})
  assert.match(main.innerHTML,/<h1 tabindex="-1">Activity/)
})

test('claims stay private until processed, and only public moves are broadcast',()=>{
  const seen=[]
  globalThis.window=new EventTarget()
  window.addEventListener('fw:league-event',e=>seen.push(e.detail))
  try{
    const {main,click}=open('Cities')
    const [first,second]=lineup(0,5).map(p=>String(p.index))
    const claim=(id,drop)=>{click({page:'Cities'});click({action:'offer',id});click({action:'drop',id:drop})}
    claim('33',first)
    claim('35',first)
    assert.deepEqual(seen,[])
    click({page:'Activity'})
    assert.match(main.innerHTML,/Pending claims <small>Only you can see these/)
    assert.equal(main.innerHTML.match(/data-action="queue"/g).length,2)
    assert.doesNotMatch(main.innerHTML,/<h3>Transactions/)
    main.onchange({target:{name:'activity-team',value:'1',closest:()=>null}})
    assert.doesNotMatch(main.innerHTML,/Pending claims/)
    click({feed:'reset'})

    click({action:'queue'})
    click({action:'process'})
    assert.deepEqual(seen.map(e=>e.type),['waiver'])
    click({page:'Cities'})
    click({action:'offer',id:'71'})
    click({action:'drop',id:second})
    assert.equal(seen.at(-1).type,'add')
    for(const e of seen){
      assert.deepEqual(Object.keys(e).sort(),['href','id','teamId','text','type','week'])
      assert.equal(e.week,5)
      assert.equal(e.href,'#activity')
    }
    assert.equal(new Set(seen.map(e=>e.id)).size,2)

    click({page:'Activity'})
    assert.doesNotMatch(main.innerHTML,/Pending claims/)
    const rows=main.innerHTML.split('<li class="event">').slice(1)
    assert.match(rows[0],/Soren added/)
    assert.match(rows[0],/<time datetime=/)
    assert.doesNotMatch(rows[0],/Only you/)
    assert.match(rows[1],/unsuccessful.*Only you/s)
    assert.match(rows[2],/off waivers/)
    click({page:'Team',at:'5'})
    assert.match(main.innerHTML,/value="5" selected/)
    main.querySelector=()=>({close(){},focus(){}})
    click({swap:'0',with:'1'})
    assert.equal(seen.at(-1).type,'swap')
    click({page:'Activity'})
    assert.ok(main.innerHTML.includes(seen.at(-1).text))
    assert.match(main.innerHTML,/<small>Lineup change/)
  }finally{delete globalThis.window}
})

test('a plain #activity link opens the page in place and leaves invitation links alone',()=>{
  let popstate
  const win={location:{hash:'#demo'},scrollTo(){},removeEventListener(){},
    addEventListener:(_,fn)=>{popstate=fn},
    history:{state:null,replaceState(state,_,hash){this.state=state;win.location.hash=hash},pushState(state,_,hash){this.replaceState(state,_,hash)}}}
  const {main}=open('Matchups',{ownerDocument:{defaultView:win,querySelector:()=>null,addEventListener(){},removeEventListener(){},createElement:()=>({}),body:{append(){}}}})
  win.location.hash='#activity'
  win.history.state=null
  popstate()
  assert.match(main.innerHTML,/<h1 tabindex="-1">Activity/)
  assert.equal(win.history.state.page,'Activity')
  win.location.hash='#'+'a'.repeat(32)
  win.history.state=null
  popstate()
  assert.equal(win.history.state,null)
})

test('the League summary shows the newest public moves, or highlights before any are made',()=>{
  let made=[]
  const {summary}=activityPage({teams:league.teams,badge:()=>'',cityName:i=>'City '+i,cityArt:()=>'',dates:[],
    cityPos:()=>0,results:()=>resultEvents(league),moves:()=>made,claims:()=>[]})
  const moved=(type,city,more)=>({id:type+city,type,week:5,teamId:0,teams:[0],badge:0,city,drop:9,at:0,text:type+' text',...more})
  assert.match(summary(),/data-page="Activity"[^>]*>View all/)
  assert.match(summary(),/No roster moves yet\. Week 4 highlights:/)
  assert.doesNotMatch(summary(),/data-event="(result|[a-z-]+:3)/)
  made=[moved('claim-lost',1,{private:true}),moved('swap',null),moved('waiver',2),moved('add',3),moved('add',4)]
  const html=summary()
  assert.equal(html.match(/class="move"/g).length,3)
  assert.doesNotMatch(html,/City 1<|City 4<|highlights/)
  assert.match(html,/swap text/)
  assert.match(html,/Waiver claim.*Added<\/small>City 2<.*Dropped<\/small>City 9</s)
})
