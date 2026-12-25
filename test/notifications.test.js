import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {games,lineup,showDemo,total}=await import('../public/demo.js')
const {transactionLog}=await import('../public/activity.js')
const {managerEvents,notificationCenter}=await import('../public/notifications.js')

const league={me:0,teams:['Me','B','C','D','E','F','G','H'],games,total,lineup,labels:()=>['Rainfall 1'],eligible:()=>({ok:true}),
  format:n=>(n/100).toFixed(2),current:4,settled:4,inProgress:false,weeks:7}
function browser(store=new Map()){
  const win=new EventTarget()
  win.localStorage={getItem:k=>store.get(k)??null,setItem:(k,v)=>store.set(k,v)}
  win.send=detail=>win.dispatchEvent(Object.assign(new Event('fw:league-event'),{detail}))
  return win
}
const center=(win,options={})=>notificationCenter({main:{},win,me:0,weeks:7,season:'2022-01-03',
  routes:{'#matchups':'Matchups','#team':'Team'},events:()=>managerEvents(league),...options})

test('events follow the league: scored results, live week and the next lineup',()=>{
  const events=managerEvents(league)
  assert.deepEqual(events.map(e=>e.id),['lineup:5:0','result:4:0','result:3:0','result:2:0','result:1:0'])
  for(const {week,text} of events.slice(1)){
    const mine=total(0,week), theirs=total(games(week)[0][1],week)
    assert.ok(text.startsWith(mine>theirs?'You beat':mine<theirs?'You lost to':'You tied'))
    assert.ok(text.endsWith(`${(mine/100).toFixed(2)} to ${(theirs/100).toFixed(2)}`))
  }
  const live=managerEvents({...league,settled:3,inProgress:true}).map(e=>e.id)
  assert.ok(live.includes('matchup:4:0') && !live.includes('result:4:0'))
  assert.ok(!managerEvents({...league,total:()=>null}).some(e=>e.type==='result'))
  const blocked=managerEvents({...league,eligible:city=>city==='Seattle'?{ok:false,reason:'Too dry'}:{ok:true}})
  assert.equal(blocked[0].text,"Seattle can't score at Rainfall 1: Too dry")
})

test('read state persists per season and merges with other tabs',()=>{
  const store=new Map(), first=center(browser(store)), second=center(browser(store))
  assert.equal(first.unread().length,5)
  assert.deepEqual(first.act({notice:'open',id:'result:2:0'}),{page:'Matchups',week:2})
  second.act({notice:'read',id:'result:3:0'})
  const later=center(browser(store))
  assert.deepEqual(later.unread().map(e=>e.id),['lineup:5:0','result:4:0','result:1:0'])
  assert.match(later.html(),/aria-label="Notifications, 3 unread"/)
  later.act({notice:'all'})
  assert.match(center(browser(store)).html(),/aria-label="Notifications, none unread"/)
  assert.equal(center(browser(store),{me:1}).unread().length,5)
  assert.equal(center(browser(store),{season:'2021-01-04'}).unread().length,5)
})

test('blocked or damaged storage still tracks reads for the visit',()=>{
  const blocked=browser()
  Object.defineProperty(blocked,'localStorage',{get(){throw Error('denied')}})
  const list=center(blocked)
  list.act({notice:'all'})
  assert.equal(list.unread().length,0)
  const damaged=browser(new Map([['fantasy-weather:summit:notifications:v1:2022-01-03:0','{oops']]))
  assert.equal(center(damaged).unread().length,5)
})

test('league events are consumed once, for this manager only, as escaped text',()=>{
  const win=browser(), list=center(win)
  const event={id:'transaction:a',type:'transaction',week:5,teamId:0,text:'<img src=x> added',href:'#team'}
  win.send(event)
  win.send(event)
  win.send({...event,id:'transaction:b',teamId:3})
  win.send({...event,id:'result:3:0'})
  win.send({teamId:0})
  win.send(null)
  win.send({...event,id:'blank',text:' '})
  assert.equal(list.items().length,6)
  assert.equal(list.items()[0].id,'transaction:a')
  assert.doesNotMatch(list.html(),/<img/)
  assert.deepEqual(list.act({notice:'open',id:'transaction:a'}),{page:'Team',week:5})
  win.send({...event,id:'transaction:c',week:99,href:'javascript:alert(1)'})
  assert.deepEqual(list.act({notice:'open',id:'transaction:c'}),{page:'Team',week:null})
  list.stop()
  win.send({...event,id:'transaction:d'})
  assert.equal(list.items().length,7)
})

test('moves posted to the activity feed reach the bell; private claims do not',()=>{
  let log
  const win=browser(), before=globalThis.window
  const list=center(win,{routes:{'#activity':'Activity'},textFor:id=>log.events().find(e=>e.id===id)?.text})
  globalThis.window=win
  try{
    const teams=['Me','B']
    log=transactionLog({teams,cityName:i=>'City '+i})
    log.post('add',{add:1,drop:2,week:5})
    log.post('claim-lost',{add:3,drop:2,week:5,reason:'Taken'})
    log.post('add',{add:4,drop:5,week:5,teamId:1})
    assert.equal(list.items().length,6)
    assert.equal(list.items()[0].text,'Me added City 1')
    teams[0]='<Storm>'
    assert.match(list.html(),/&lt;Storm/)
    assert.equal(list.items()[0].text,'<Storm> added City 1')
    assert.match(list.html(),/Free agent · Week 5/)
    assert.deepEqual(list.act({notice:'open',id:log.events()[2].id}),{page:'Activity',week:5})
  }finally{
    list.stop()
    if(before===undefined) delete globalThis.window
    else globalThis.window=before
  }
})

test('the bell appears on every page and drills into the matchup and lineup',()=>{
  const main={}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  for(const page of ['Team','Cities','League','Activity','Scoring','Matchups']){
    click({page})
    assert.equal(main.innerHTML.match(/class="notice-bell"/g).length,1,page)
  }
  click({focus:'1'})
  click({notice:'open',id:'result:2:0'})
  assert.match(main.innerHTML,/<h1 tabindex="-1">Matchups/)
  assert.match(main.innerHTML,/Week 2 matchups/)
  assert.match(main.innerHTML,/aria-pressed="true" data-focus="0"/)
  assert.match(main.innerHTML,/Notifications, 4 unread/)
  click({notice:'open',id:'lineup:5:0'})
  assert.match(main.innerHTML,/<h1 tabindex="-1">Team/)
  assert.match(main.innerHTML,/value="5" selected/)
  leave()
})

test('the server and static build both ship every module the demo imports',()=>{
  const source=readFileSync('public/demo.js','utf8'), server=readFileSync('server.js','utf8')
  for(const [,file] of source.matchAll(/from '\.\/([\w-]+\.js)'/g)){
    assert.ok(server.includes(`'/${file}'`),file)
    assert.equal(readFileSync('docs/'+file,'utf8'),readFileSync('public/'+file,'utf8'))
  }
})
