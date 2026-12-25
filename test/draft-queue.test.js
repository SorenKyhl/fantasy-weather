import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {createServer} from 'node:net'
import {mkdtempSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {create,move,view} from '../league.js'
import {draftQueue,queueKey} from '../public/draft-queue.js'

const ROOM='a'.repeat(32)
function league(solo=false){
  const g=create({name:'League',team:'A',size:2,solo},'a')
  if(!solo){
    move(g,{type:'join',team:'B'},'b')
    move(g,{type:'start'},'a')
  }
  return g
}
const seen=(g,key,id=ROOM)=>({...view(g,key),id,revision:g.picks.length})
function browser(store=new Map()){
  const win=new EventTarget()
  // Real storage only holds strings, and is also readable by property.
  win.localStorage=new Proxy({getItem:k=>store.get(k)??null,setItem:(k,v)=>{store.set(k,String(v))}},{
    get:(o,k)=>o[k]??store.get(k),set:(o,k,v)=>(store.set(k,String(v)),true)})
  win.store=store
  return win
}
const add=(queue,...names)=>names.forEach(name=>queue.act('toggle',name))

test('cities are queued, reordered and removed, with moves stopping at each end',()=>{
  const queue=draftQueue({win:browser(),game:()=>seen(league(),'a')})
  add(queue,'Denver','Miami','Buffalo')
  queue.act('up','Buffalo')
  assert.deepEqual(queue.list(),['Denver','Buffalo','Miami'])
  queue.act('up','Denver')
  queue.act('down','Miami')
  assert.deepEqual(queue.list(),['Denver','Buffalo','Miami'])
  queue.act('down','Denver')
  queue.act('remove','Miami')
  add(queue,'Buffalo')
  assert.deepEqual(queue.list(),['Denver'])
  queue.act('up','Phoenix')
  add(queue,'Atlantis')
  assert.deepEqual(queue.list(),['Denver'])
})

test('each room and seat keeps its own saved queue',()=>{
  const win=browser(), g=league()
  const at=(key,id)=>{
    const queue=draftQueue({win,game:()=>seen(g,key,id)})
    queue.prune()
    return queue
  }
  add(at('a'),'Denver','Miami')
  add(at('b'),'Phoenix')
  assert.deepEqual(at('a').list(),['Denver','Miami'])
  assert.deepEqual(at('b').list(),['Phoenix'])
  assert.deepEqual(at('a','b'.repeat(32)).list(),[])
  const visitor=at('stranger')
  add(visitor,'Denver')
  assert.deepEqual(visitor.list(),[])
  assert.deepEqual([...win.store.keys()],[queueKey(ROOM,0),queueKey(ROOM,1)])
})

test('sync drops picked cities, keeps the order and names only rival picks',()=>{
  const win=browser(), g=league()
  const queue=draftQueue({win,game:()=>seen(g,'a')})
  add(queue,'Denver','Miami','Buffalo','Phoenix')
  move(g,{type:'draft',city:'Miami'},'a')
  assert.equal(queue.prune(),'')
  assert.deepEqual(queue.list(),['Denver','Buffalo','Phoenix'])
  move(g,{type:'draft',city:'Denver'},'b')
  assert.equal(queue.prune(),'Denver was drafted by B and left your queue.')
  assert.equal(queue.prune(),'')
  assert.deepEqual(JSON.parse(win.store.get(queueKey(ROOM,0))),['Buffalo','Phoenix'])
})

test('damaged, blocked and concurrently edited storage stay usable',()=>{
  const g=league()
  for(const bad of ['{oops','{"a":1}','["Atlantis",7,null]']){
    const queue=draftQueue({win:browser(new Map([[queueKey(ROOM,0),bad]])),game:()=>seen(g,'a')})
    queue.prune()
    assert.deepEqual(queue.list(),[],bad)
  }
  const denied=new EventTarget()
  Object.defineProperty(denied,'localStorage',{get(){throw Error('denied')}})
  let room=ROOM
  const queue=draftQueue({win:denied,game:()=>seen(g,'a',room)})
  add(queue,'Denver','Miami')
  queue.prune()
  assert.deepEqual(queue.list(),['Denver','Miami'])
  room='c'.repeat(32)
  queue.prune()
  assert.deepEqual(queue.list(),[])
  const win=browser(), one=draftQueue({win,game:()=>seen(g,'a')}), two=draftQueue({win,game:()=>seen(g,'a')})
  add(one,'Denver')
  add(two,'Miami')
  win.dispatchEvent(Object.assign(new Event('storage'),{key:queueKey(ROOM,0)}))
  assert.deepEqual(one.list(),['Denver','Miami'])
})

test('controls are labelled, end moves are disabled and Draft waits for the turn',()=>{
  const g=league(), mine=draftQueue({win:browser(),game:()=>seen(g,'a')}), theirs=draftQueue({win:browser(),game:()=>seen(g,'b')})
  for(const queue of [mine,theirs]) add(queue,'Denver','Miami')
  assert.match(mine.panel(),/aria-label="Move Denver up" disabled/)
  assert.match(mine.panel(),/aria-label="Move Miami down" disabled/)
  assert.match(mine.panel(),/aria-label="Draft Denver" >/)
  assert.match(theirs.panel(),/aria-label="Draft Denver" disabled/)
  assert.match(mine.toggle('Denver'),/aria-pressed="true"/)
  assert.match(mine.toggle('Phoenix'),/aria-pressed="false"/)
})

test('focus follows a moved city and changes are announced',()=>{
  const g=league()
  let html='', active=null
  const status={}, heading={focus(){active='heading'}}
  const root={set innerHTML(value){html=value}}
  const buttons=()=>[...html.matchAll(/<button([^>]*)>/g)].map(([,a])=>({
    disabled:/ disabled/.test(a),dataset:{queue:a.match(/data-queue="(\w+)"/)?.[1],city:a.match(/data-city="([^"]+)"/)[1]},
    closest:selector=>selector==='#queue',focus(){active=this}}))
  const doc={get activeElement(){return active},
    querySelector:s=>({'#queue':root,'#queue-status':status,'#queue h3':heading})[s]??null,
    querySelectorAll:s=>s==='#queue button'?buttons():[]}
  const queue=draftQueue({win:browser(),doc,game:()=>seen(g,'a')})
  add(queue,'Denver','Miami','Buffalo')
  queue.act('up','Buffalo')
  assert.deepEqual(active.dataset,{queue:'up',city:'Buffalo'})
  assert.equal(status.textContent,'Buffalo moved to 2 of 3')
  queue.act('up','Buffalo')
  assert.deepEqual(active.dataset,{queue:'down',city:'Buffalo'})
  queue.act('remove','Buffalo')
  assert.deepEqual(active.dataset,{queue:'remove',city:'Denver'})
  // Drafting must not leave focus on the next city's Draft button.
  active=buttons().find(b=>!b.dataset.queue && b.dataset.city==='Denver')
  const restore=queue.hold()
  move(g,{type:'draft',city:'Denver'},'a')
  queue.prune()
  html=queue.panel()
  restore()
  assert.equal(active,'heading')
})

test('the room page wires the queue to the pool and only drafts on request',async()=>{
  const g=league(true), posts=[], store=new Map([['key:'+ROOM,'f'.repeat(64)]])
  const nodes=new Map(), win=browser(store)
  const node=()=>({innerHTML:'',textContent:'',showPopover(){},hidePopover(){},focus(){},setAttribute(){}})
  const globals={window:win,localStorage:win.localStorage,location:{hash:'#'+ROOM},history:{},
    document:{activeElement:null,hidden:false,querySelectorAll:()=>[],querySelector(s){
      if(!nodes.has(s)) nodes.set(s,node())
      return nodes.get(s)
    }},
    setInterval:()=>0,setTimeout:()=>0,
    fetch:async(url,{method,body})=>{
      if(method==='POST'){
        const action=JSON.parse(body)
        posts.push(action)
        move(g,action,'a')
      }
      return {ok:true,status:200,json:async()=>seen(g,'a')}
    }}
  const before=Object.fromEntries(Object.keys(globals).map(k=>[k,Object.getOwnPropertyDescriptor(globalThis,k)]))
  for(const [k,value] of Object.entries(globals)) Object.defineProperty(globalThis,k,{value,configurable:true,writable:true})
  const settle=()=>new Promise(done=>setImmediate(done))
  try{
    await import('../public/app.js')
    const main=nodes.get('main')
    const click=(dataset,detail=1)=>main.onclick({target:{dataset},detail})
    assert.match(nodes.get('#rows').innerHTML,/data-queue="toggle" data-city="Denver"/)
    click({queue:'toggle',city:'Denver'})
    click({queue:'toggle',city:'Miami'})
    click({queue:'up',city:'Miami'})
    click({tab:'Queue'})
    assert.match(main.innerHTML,/>Queue 2<\/button>/)
    assert.equal(main.innerHTML.match(/id="queue"/g).length,1)
    await settle()
    assert.deepEqual(posts,[])
    click({city:'Miami'},2)
    await settle()
    assert.deepEqual(posts,[])
    click({city:'Miami'})
    await settle()
    await settle()
    assert.deepEqual(posts.map(({type,city})=>[type,city]),[['draft','Miami']])
    assert.doesNotMatch(main.innerHTML.match(/<section id="queue".*?<\/section>/s)[0],/data-city="Miami"/)
    while(!view(g,'a').complete) move(g,{type:'draft',city:g.cities.find(c=>!g.picks.some(p=>p.city===c.name)).name},'a')
    // Any accepted action brings the finished room back.
    main.onchange({target:{value:'1',dataset:{from:'0'},hasAttribute:()=>true}})
    await settle()
    await settle()
    assert.match(main.innerHTML,/Draft complete/)
    assert.doesNotMatch(main.innerHTML,/id="queue"|data-tab="Queue"/)
  }finally{
    for(const [k,descriptor] of Object.entries(before)){
      if(descriptor) Object.defineProperty(globalThis,k,descriptor)
      else delete globalThis[k]
    }
  }
})

test('the server ships the queue and rejects stale, taken and out-of-turn picks',async()=>{
  const port=await new Promise(done=>{
    const probe=createServer().listen(0,'127.0.0.1',()=>{const {port}=probe.address();probe.close(()=>done(port))})
  })
  const dir=mkdtempSync(join(tmpdir(),'draft-queue-'))
  const server=spawn(process.execPath,['server.js'],{env:{...process.env,PORT:port,HOST:'127.0.0.1',DB_PATH:join(dir,'league.sqlite')}})
  try{
    await new Promise((done,fail)=>{server.stdout.once('data',done);server.once('exit',()=>fail(Error('server stopped')))})
    const base='http://127.0.0.1:'+port
    for(const file of ['draft-queue.js','draft-queue.css']){
      const response=await fetch(base+'/'+file)
      assert.equal(response.status,200)
      assert.equal(await response.text(),readFileSync('public/'+file,'utf8'))
    }
    assert.match(await (await fetch(base)).text(),/href="\/draft-queue\.css"/)
    const call=async(seat,action,id='')=>{
      const response=await fetch(base+'/api/rooms'+(id&&'/'+id),{method:'POST',body:JSON.stringify(action),
        headers:{Authorization:'Bearer '+seat.repeat(64),'Content-Type':'application/json'}})
      const text=await response.text()
      return {status:response.status,body:text?JSON.parse(text):null}
    }
    const {body:{id}}=await call('a',{type:'create',name:'League',team:'A',size:2,solo:false})
    await call('b',{type:'join',team:'B'},id)
    await call('a',{type:'start',revision:1},id)
    const draft=(seat,city,revision)=>call(seat,{type:'draft',city,revision},id)
    assert.equal((await draft('b','Denver',2)).status,400)
    assert.equal((await draft('a','Denver',2)).status,200)
    assert.equal((await draft('b','Miami',2)).status,409)
    assert.equal((await draft('b','Denver',3)).status,400)
    const {status,body}=await draft('b','Miami',3)
    assert.equal(status,200)
    assert.deepEqual(body.picks.map(p=>p.city),['Denver','Miami'])
  }finally{
    server.kill()
    rmSync(dir,{recursive:true,force:true})
  }
})

test('practice sync persists the remaining order after both bot picks and waits for the manager',()=>{
  const g=league(true), win=browser()
  const queue=draftQueue({win,game:()=>seen(g,'a')})
  const names=g.cities.map(c=>c.name).reverse()
  add(queue,...names)
  move(g,{type:'draft',city:names[0]},'a')
  queue.prune()
  assert.equal(g.picks.length,3)
  assert.equal(view(g,'a').turn,0)
  const remaining=names.filter(name=>!g.picks.some(p=>p.city===name))
  assert.deepEqual(queue.list(),remaining)
  assert.deepEqual(JSON.parse(win.store.get(queueKey(ROOM,0))),remaining)
})
