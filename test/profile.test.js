import test from 'node:test'
import assert from 'node:assert/strict'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,lineup,cityStats,spotFor}=await import('../public/demo.js')
const {cityProfile}=await import('../public/profile.js')
const {explain,configure}=await import('../public/scoring/replay.js')

// Enough of a browser to follow history, scroll and focus around the drawer.
function browser(initial='Matchups'){
  const listeners={}, entries=[], focused=[], draws=[]
  let at=-1
  const location={hash:'#'}
  const win={scrollY:0,location,scrollTo:(_,y)=>{win.scrollY=y},
    addEventListener:(name,fn)=>{listeners[name]=fn},removeEventListener(){},
    history:{
      get state(){return entries[at]?.state??null},
      replaceState(state,_,hash=location.hash){at=Math.max(at,0);entries[at]={state:structuredClone(state),hash};location.hash=hash},
      pushState(state,_,hash=location.hash){entries.splice(++at,Infinity,{state:structuredClone(state),hash});location.hash=hash},
      go(){at--;location.hash=entries[at].hash;listeners.popstate()},
      back(){this.pending?this.pending.push(1):this.go()},
      forward(){at++;location.hash=entries[at].hash;listeners.popstate()}
    }}
  const drawer={open:false,innerHTML:'',showModal(){this.open=true},close(){this.open=false},contains:()=>false,setAttribute(){},remove(){},
    getBoundingClientRect:()=>({left:500,right:1000,top:0,bottom:800})}
  const ownerDocument={defaultView:win,addEventListener(){},removeEventListener(){},createElement:()=>drawer,body:{append(){}}}
  const element=selector=>({focus:()=>focused.push(selector),closest:()=>null})
  let html=''
  const main={ownerDocument,querySelector:element,get innerHTML(){return html},set innerHTML(v){html=v;draws.push(v)}}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},initial)
  const click=(dataset,button={})=>main.onclick({target:{closest:()=>({dataset,isConnected:true,focus:()=>focused.push(button.name??'button'),...button})}})
  return {main,win,drawer,click,focused,draws,entries,leave,at:()=>at}
}

for(const [page,open] of [['Matchups',{profile:'8',pos:'0'}],['Team',{profile:'8',pos:'0'}],['Cities',{profile:'8',pos:'0'}]]){
  test(`closing a profile opened from ${page} leaves the page, scroll and focus as they were`,()=>{
    const app=browser(page)
    if(page==='Cities'){
      app.click({action:'tab',tab:'Available'})
      app.main.onchange({target:{name:'position',value:'2',closest:()=>null}})
    }
    app.win.scrollY=640
    const before=app.main.innerHTML, draws=app.draws.length, at=app.at()
    app.click(open,{name:'opener'})
    assert.equal(app.drawer.open,true)
    assert.ok(app.drawer.innerHTML.includes('‹ '+page))
    assert.match(app.drawer.innerHTML,/Seattle, WA/)
    app.click({position:'temperature'})
    app.click({action:'leave-profile'})
    assert.equal(app.drawer.open,false)
    assert.equal(app.at(),at)
    assert.equal(app.draws.length,draws,'the page underneath is not redrawn')
    assert.equal(app.main.innerHTML,before)
    assert.equal(app.win.scrollY,640)
    assert.equal(app.focused.at(-1),'opener')
    app.win.history.forward()
    assert.equal(app.drawer.open,true)
    assert.match(app.drawer.innerHTML,/value="temperature" selected/)
  })
}

test('browser Back from a profile keeps the Cities search and focuses the city again',()=>{
  const app=browser('Cities')
  const pool={innerHTML:''}
  app.main.querySelector=(find=>selector=>selector==='#pool'?pool:find(selector))(app.main.querySelector)
  app.main.oninput({target:{type:'search',value:'seat',closest:()=>null}})
  assert.match(pool.innerHTML,/Seattle/)
  assert.doesNotMatch(pool.innerHTML,/Mobile/)
  const draws=app.draws.length
  app.click({profile:'8',pos:'0'},{name:'opener'})
  app.win.history.back()
  assert.equal(app.drawer.open,false)
  assert.equal(app.draws.length,draws)
  assert.equal(app.focused.at(-1),'opener')
  // Coming back from another page redraws the list, still filtered.
  app.click({profile:'8',pos:'0'})
  app.click({action:'manage'})
  app.win.history.back()
  assert.match(app.main.innerHTML,/type="search"[^>]*value="seat"/)
  assert.equal(app.focused.at(-1),'[data-profile="8"][data-pos="0"]')
})

test('Escape, backdrop and a system close all use the same way back',()=>{
  const app=browser('Team'), at=app.at()
  const opened=()=>app.click({profile:'33',pos:'0'})
  let prevented=0
  opened()
  app.click({action:'offer',id:'33'})
  assert.match(app.drawer.innerHTML,/Choose a city to drop/)
  // Escape first steps back out of the move, then out of the profile.
  const escape=()=>app.drawer.oncancel({target:app.drawer,preventDefault:()=>prevented++})
  escape()
  assert.match(app.drawer.innerHTML,/Philadelphia, PA/)
  escape()
  assert.equal(prevented,2)
  assert.equal(app.drawer.open,false)
  opened()
  app.drawer.onclick({target:app.drawer,clientX:700,clientY:20})
  assert.equal(app.drawer.open,true)
  app.drawer.onclick({target:app.drawer,clientX:20,clientY:20})
  assert.equal(app.drawer.open,false)
  opened()
  // A browser may ignore preventDefault, so cancel and close both arrive before popstate.
  const {history}=app.win
  history.pending=[]
  app.drawer.oncancel({target:app.drawer,preventDefault(){}})
  app.drawer.close()
  app.drawer.onclose({target:app.drawer})
  assert.equal(history.pending.length,1)
  history.pending=null
  history.go()
  assert.equal(app.at(),at)
})

test('a reload keeps the profile open over its page',()=>{
  const app=browser('Team')
  app.win.scrollY=300
  app.click({profile:'8',pos:'0'})
  const saved=app.entries.map(e=>structuredClone(e))
  const again=browser('Team')
  again.win.history.replaceState(saved[0].state,'',saved[0].hash)
  again.win.history.pushState(saved[1].state,'',saved[1].hash)
  again.win.history.back()
  again.win.history.forward()
  assert.equal(again.drawer.open,true)
  again.click({action:'leave-profile'})
  assert.equal(again.win.scrollY,300)
  assert.equal(again.focused.at(-1),'[data-profile="8"][data-pos="0"]')
})

test('profile actions follow ownership and leaving returns to the opener on Back',()=>{
  const app=browser('Matchups')
  app.click({profile:'8',pos:'0'})
  assert.match(app.drawer.innerHTML,/Rostered by.*Soren.*data-action="manage"/s)
  assert.doesNotMatch(app.drawer.innerHTML,/data-action="offer"/)
  app.click({action:'manage'})
  assert.equal(app.drawer.open,false)
  assert.match(app.main.innerHTML,/team-page/)
  assert.match(app.main.innerHTML,/value="5" selected/)
  app.win.history.back()
  assert.match(app.main.innerHTML,/class="scoreboard"/)
  assert.equal(app.focused.at(-1),'[data-profile="8"][data-pos="0"]')
  // Another team's city: no pickup, and no link to the matchup already on screen.
  const rival=lineup(1,4)[0].index
  app.click({page:'Cities'})
  app.click({profile:String(rival),pos:'0'})
  assert.match(app.drawer.innerHTML,/data-focus="1">View Michael/)
  assert.doesNotMatch(app.drawer.innerHTML,/data-action="(offer|manage)"/)
  app.click({focus:'1'})
  assert.match(app.main.innerHTML,/Michael/)
  app.click({profile:String(rival),pos:'0'})
  assert.doesNotMatch(app.drawer.innerHTML,/data-focus=/)
})

test('moves made in a profile keep it open and the list filters unchanged',()=>{
  const app=browser('Cities')
  app.click({action:'tab',tab:'Available'})
  app.click({profile:'33',pos:'0'})
  assert.match(app.drawer.innerHTML,/>Claim</)
  const drop=lineup(0,5)[0].index
  app.click({action:'offer',id:'33'})
  app.click({action:'drop',id:String(drop)})
  assert.match(app.drawer.innerHTML,/Claim queued for Philadelphia/)
  assert.match(app.drawer.innerHTML,/data-action="queue"[^>]*>Pending/)
  app.click({action:'leave-profile'})
  assert.match(app.main.innerHTML,/data-tab="Available" aria-pressed="true"/)
  const free=[...Array(72).keys()].find(i=>!spotFor(i,5)&&![33,35,37,39].includes(i))
  app.click({profile:String(free),pos:'0'})
  app.click({action:'offer',id:String(free)})
  app.click({action:'drop',id:String(drop)})
  assert.equal(lineup(0,5)[0].index,free)
  assert.match(app.drawer.innerHTML,/Joins from Week 5/)
  assert.match(app.drawer.innerHTML,/data-action="manage"/)
  assert.equal(spotFor(free,4),null)
  assert.equal(spotFor(drop,4).owner,0)
  assert.equal(spotFor(drop,5),null)
})

const card=slots=>cityProfile({art:()=>'',badge:()=>'',teams:['Soren','Michael'],format:n=>n==null?'—':(n/100).toFixed(2),colors:[],
  options:()=>['rain','snow','temperature','flex'],lineupKeys:()=>['rain','rain','snow','flex'],stats:cityStats,spot:spotFor,status:()=>'Free agent',offer:()=>'',slots})

test('profile keeps score math and marks projections as historical, never as forecasts',()=>{
  const view={index:0,pos:1,back:'Team'}
  const played=card().html({...view,week:4}), stats=cityStats(0,1)
  assert.match(played,/Buffalo, NY/)
  assert.ok(played.includes((stats.weeks[3].score/100).toFixed(2)))
  assert.ok(played.includes(explain('Buffalo','snow',4)))
  assert.equal(played.match(/class="log-week/g).length,7)
  assert.match(played,/Week 4 <small>01-24 · Final/)
  const upcoming=card().html({...view,week:5})
  assert.match(upcoming,/Upcoming/)
  assert.doesNotMatch(upcoming,/Snowfall points/)
  assert.match(upcoming,/Historical projection/)
  assert.match(upcoming,/not a weather forecast/)
  assert.ok(upcoming.includes((stats.weeks[4].projected/100).toFixed(2)))
})

test('watch and forecast slots are empty until a feature fills them',()=>{
  const view={index:0,pos:0,week:5,back:'Map'}
  const empty=card().html(view)
  assert.match(empty,/data-slot="watch"><\/div>/)
  assert.match(empty,/data-slot="forecast"><\/div>/)
  const filled=card({watch:i=>`<button data-watch="${i}">Star</button>`,forecast:(i,week)=>`F${i}:${week}`}).html(view)
  assert.match(filled,/data-slot="watch"><button data-watch="0">/)
  assert.match(filled,/data-slot="forecast">F0:5</)
})

test('split snow slots open profiles at the matching belt',()=>{
  try{
    configure('snowSlots','split')
    const app=browser('Matchups'), p=lineup(0,4)[2]
    app.click({profile:String(p.index),pos:String(p.pos)})
    assert.match(app.drawer.innerHTML,/value="snowBelt" selected/)
    assert.match(app.drawer.innerHTML,/Soren · Snow belt/)
  }finally{configure('reset')}
})

test('server and static demo ship every module the page imports',async()=>{
  const {readFileSync}=await import('node:fs')
  const root=new URL('..',import.meta.url)
  const server=readFileSync(new URL('server.js',root),'utf8')
  for(const file of ['drawer.js','profile.js','demo.js','style.css']){
    assert.ok(server.includes(`'/${file}'`))
    assert.equal(readFileSync(new URL('docs/'+file,root),'utf8'),readFileSync(new URL('public/'+file,root),'utf8'),file+' needs node build-demo.js')
  }
})
