import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {existsSync,mkdtempSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {chatFeed,leagueChat} from '../public/chat.js'

async function start(t,dir=mkdtempSync(join(tmpdir(),'fw-chat-'))) {
  const child=spawn(process.execPath,['server.js'],{cwd:new URL('..',import.meta.url),
    env:{...process.env,HOST:'127.0.0.1',PORT:'0',DB_PATH:join(dir,'league.sqlite')},stdio:['ignore','pipe','inherit']})
  const stop=async()=>{
    if (child.exitCode!==null || child.signalCode) return
    child.kill()
    await once(child,'exit')
  }
  t.after(async()=>{await stop();rmSync(dir,{recursive:true,force:true})})
  const [line]=await Promise.race([once(child.stdout,'data'),once(child,'exit').then(()=>{throw Error('Server exited early')})])
  const base=String(line).trim().split(' ').at(-1)
  const request=(path,options)=>fetch(base+path,options)
  const api=async(key,path='',body)=>{
    const r=await request('/api/rooms'+path,{method:body?'POST':'GET',
      headers:{...(key&&{Authorization:'Bearer '+key.repeat(64)}),'Content-Type':'application/json'},body:body&&JSON.stringify(body)})
    const text=await r.text()
    return {status:r.status,...(text&&JSON.parse(text))}
  }
  const create=(key,team,options)=>api(key,'',{type:'create',name:'League',team,size:2,solo:false,...options})
  const feed=(room,key,me,extra)=>chatFeed({id:room.id,me,token:key.repeat(64),request,local:memory(),...extra})
  return {api,create,feed,request,stop,dir}
}
function memory(store=new Map()) {
  return {get:k=>store.get(k)??null,set:(k,v)=>store.set(k,v)}
}
const post=(text,n=1)=>({type:'message',text,nonce:n.toString(16).padStart(32,'0')})

test('two managers chat through lobby, draft and post-draft without changing the draft revision',async t=>{
  const {api,create,feed}=await start(t)
  const room=await create('a','Alpha'), path='/'+room.id
  const a=feed(room,'a',0), b=feed(room,'b',1)
  await a.send('In the lobby')
  assert.equal((await api('b',path,{type:'join',team:'Beta'})).me,1)
  await b.poll()
  assert.deepEqual(b.messages.map(m=>[m.team,m.seat,m.text]),[['Alpha',0,'In the lobby']])
  assert.ok(Math.abs(Date.now()-b.messages[0].at)<60000)
  assert.equal(b.unread(),1)
  b.markRead()
  assert.equal(b.unread(),0)

  // Chat posted between reading the room and picking must not make the pick stale.
  let game=await api('a',path,{type:'start',revision:1})
  await Promise.all([a.send('Good luck'),b.send('You too')])
  assert.equal((await api('a',path)).revision,game.revision)
  while (!game.complete) {
    const city=game.cities.find(c=>!game.picks.some(p=>p.city===c.name)).name
    game=await api('ab'[game.turn],path,{type:'draft',city,revision:game.revision})
    assert.equal(game.status,200)
  }
  await b.send('Good draft')
  await a.poll()
  assert.equal(a.messages.length,4)
  assert.equal(a.messages.at(-1).text,'Good draft')
  assert.equal(a.unread(),2)
  assert.equal((await api('a',path)).messages,undefined)
})

test('only joined managers of a room can read or post its chat',async t=>{
  const {api,create,request}=await start(t)
  const one=await create('a','Alpha'), two=await create('c','Gamma'), solo=await create('a','Solo',{solo:true})
  const chat=room=>'/'+room.id+'/chat'
  assert.equal((await api('a',chat(one),post('For room one'))).status,200)
  assert.equal((await api('c',chat(two),post('For room two'))).status,200)
  assert.deepEqual((await api('a',chat(one))).messages.map(m=>m.text),['For room one'])
  assert.deepEqual((await api('c',chat(two))).messages.map(m=>[m.id,m.text]),[[1,'For room two']])
  for (const [key,room] of [['c',one],['a',two],['b',one],['a',solo]]) {
    const read=await api(key,chat(room))
    assert.deepEqual(read,{status:403})
    assert.equal((await api(key,chat(room),post('Intruder'))).status,403)
  }
  assert.equal((await api(null,chat(one))).status,401)
  assert.equal((await api('a','/'+'0'.repeat(32)+'/chat')).status,404)
  assert.equal((await request('/api/rooms'+chat(one)+'?after=x',{headers:{Authorization:'Bearer '+'a'.repeat(64)}})).status,404)
  assert.equal((await api('a',chat(one))).messages.length,1)
})

test('messages are validated, stored as plain text and posted once per send',async t=>{
  const {api,create,feed,request}=await start(t)
  const room=await create('a','Alpha'), path='/'+room.id+'/chat'
  for (const text of ['','  \n ','\u200b',null,7,'x'.repeat(501)]) assert.equal((await api('a',path,post(text))).status,400)
  assert.equal((await api('a',path,{type:'message',text:'No ID'})).status,400)
  assert.equal((await api('a',path,{...post('Hi'),type:'draft'})).status,400)
  assert.equal((await api('a',path,post('x'.repeat(5000)))).status,413)
  const text='<img src=x onerror=alert(1)> & "quotes"\nline two 🌧️'
  // Seat and time come from the server, whatever the client claims.
  const sent=await api('a',path,{...post(' \0'+text+' '),seat:1,at:1,team:'Fake'})
  assert.equal(sent.messages[0].text,text)
  assert.equal(sent.messages[0].team,'Alpha')
  assert.ok(sent.messages[0].at>1)
  assert.equal((await api('a',path,post('x'.repeat(500),2))).messages.length,2)

  // The server saved it but the response was lost: sending again must not repeat it.
  let lose=true
  const flaky=feed(room,'a',0,{request:async(...args)=>{
    const r=await request(...args)
    if (lose) {lose=false;throw TypeError('network')}
    return r
  }})
  await assert.rejects(flaky.send('Only once'))
  await flaky.send('Only once')
  assert.equal(flaky.messages.filter(m=>m.text==='Only once').length,1)
  await flaky.send('Only once')
  assert.equal(flaky.messages.filter(m=>m.text==='Only once').length,2)
})

test('history survives a restart and keeps only the latest 200 messages per room',async t=>{
  const first=await start(t)
  const room=await first.create('a','Alpha'), other=await first.create('c','Gamma')
  await first.api('c','/'+other.id+'/chat',post('Still here'))
  for (let i=1;i<=205;i++) await first.api('a','/'+room.id+'/chat?after='+(i-1),post('Message '+i,i))
  await first.stop()
  const {api,feed}=await start(t,first.dir)
  const {messages}=await api('a','/'+room.id+'/chat')
  assert.equal(messages.length,200)
  assert.deepEqual([messages[0].id,messages.at(-1).text],[6,'Message 205'])
  assert.equal((await api('a','/'+room.id+'/chat',post('Next',206))).messages.at(-1).id,206)
  assert.equal((await api('c','/'+other.id+'/chat')).messages[0].text,'Still here')
  const a=feed(room,'a',0)
  await a.poll()
  await a.send('One more')
  assert.equal(a.messages.length,200)
})

test('read state is saved per room, and overlapping responses add each message once',async()=>{
  const store=new Map(), all=[1,2,3].map(id=>({id,seat:1,team:'Beta',text:'m'+id,at:id}))
  const request=async()=>({ok:true,json:async()=>({messages:all})})
  const open=id=>chatFeed({id,me:0,token:'',request,local:memory(store)})
  const feed=open('one')
  await Promise.all([feed.poll(),feed.poll()])
  assert.equal(feed.messages.length,3)
  feed.markRead()
  const again=open('one'), other=open('two')
  await again.poll()
  await other.poll()
  assert.equal(again.unread(),0)
  assert.equal(other.unread(),3)
})

// Just enough of a page to run the panel.
function page() {
  class Node {
    constructor(tag){Object.assign(this,{tag,children:[],attributes:{},hidden:false,className:'',id:'',value:'',type:'',role:null,dir:'',
      ariaHidden:null,rows:0,maxLength:0,placeholder:'',enterKeyHint:'',tabIndex:-1,dateTime:'',readOnly:false,text:'',
      scrollTop:0,scrollHeight:0,clientHeight:0,style:{setProperty(){}},classList:{toggle(){}}})}
    append(...nodes){for (const n of nodes) if (n instanceof Node) {n.parent=this;this.children.push(n)} else this.text+=n}
    remove(){this.parent.children.splice(this.parent.children.indexOf(this),1)}
    setAttribute(k,v){this.attributes[k]=v}
    get textContent(){return this.text+this.children.map(c=>c.textContent).join('')}
    set textContent(v){this.text=String(v);this.children=[]}
    focus(){document.activeElement=this}
    requestSubmit(){return this.onsubmit({preventDefault(){}})}
    find(test){return test(this)?this:this.children.reduce((hit,c)=>hit??c.find(test),undefined)}
  }
  return {hidden:false,createElement:tag=>new Node(tag),head:new Node('head'),body:new Node('body'),documentElement:new Node('html')}
}
test('the panel keeps unsent text, shows messages as text and leaves the draft page alone',async t=>{
  const area=()=>{const m=memory();return {getItem:m.get,setItem:m.set}}
  let messages=[{id:1,seat:1,team:'<b>Beta',text:'<img src=x>',at:1e12}], failing=false, calls=[]
  const stubs={document:page(),localStorage:area(),sessionStorage:area(),matchMedia:()=>({matches:true}),
    fetch:async(url,{body})=>{
      calls.push(url)
      if (failing) throw TypeError('network')
      if (body) messages=[...messages,{id:messages.length+1,seat:0,team:'Alpha',text:JSON.parse(body).text,at:1e12}]
      return {ok:true,json:async()=>({messages})}
    }}
  const before=Object.keys(stubs).map(k=>[k,Object.getOwnPropertyDescriptor(globalThis,k)])
  for (const [k,value] of Object.entries(stubs)) Object.defineProperty(globalThis,k,{value,configurable:true,writable:true})
  const show=leagueChat({icon:()=>'<svg></svg>',colors:['#fff','#000']})
  t.after(()=>{
    show({me:-1})
    for (const [k,d] of before) d?Object.defineProperty(globalThis,k,d):delete globalThis[k]
  })
  const settle=()=>new Promise(done=>setTimeout(done,5))
  const {body}=stubs.document, part=name=>body.find(n=>n.className===name||n.tag===name)

  show({id:'solo',me:0,solo:true})
  show({id:'invite',me:-1})
  assert.equal(body.children.length,0)
  assert.equal(calls.length,0)

  show({id:'one',me:0})
  await settle()
  const toggle=part('chat-toggle'), input=part('textarea'), root=part('chat')
  assert.equal(toggle.attributes['aria-label'],'League chat, 1 unread')
  assert.equal(part('chat-body').hidden,true)
  const [message]=part('ol').children
  assert.match(message.textContent,/<b>Beta.*<img src=x>/)
  assert.equal(message.find(n=>n.tag==='time').dateTime,new Date(1e12).toISOString())
  toggle.onclick()
  assert.equal(toggle.attributes['aria-expanded'],'true')
  assert.equal(toggle.attributes['aria-label'],'League chat')
  assert.equal(document.activeElement,input)

  input.value='Unsent thought'
  input.oninput()
  show({id:'one',me:0})
  assert.equal(part('chat'),root,'a draft update keeps the same panel')
  failing=true
  await part('form').requestSubmit()
  assert.equal(input.value,'Unsent thought')
  assert.match(part('chat-note').textContent,/Could not reach league chat\. Your message was not cleared\./)
  failing=false
  await part('form').requestSubmit()
  assert.equal(input.value,'')
  assert.equal(part('chat-note').textContent,'')
  assert.equal(part('ol').children.length,2)

  input.value='Sending now'
  const sending=part('form').requestSubmit()
  input.value='Next thought'
  input.oninput()
  await sending
  assert.equal(input.value,'Next thought')
  assert.match(part('ol').children.at(-1).textContent,/Sending now/)

  input.value='For room one'
  input.oninput()
  show({id:'two',me:0})
  await settle()
  assert.equal(body.children.length,1)
  assert.equal(part('textarea').value,'')
  show({id:'one',me:0})
  assert.equal(part('textarea').value,'For room one')
})

test('the server ships the chat files and the static demo has no chat',async t=>{
  const {request}=await start(t)
  for (const [file,type] of [['/chat.js','text/javascript'],['/chat.css','text/css']]) {
    const r=await request(file)
    assert.equal(r.status,200)
    assert.ok(r.headers.get('content-type').startsWith(type))
  }
  assert.match(await (await request('/chat.js')).text(),/chat\.css/)
  assert.doesNotMatch(readFileSync('docs/index.html','utf8'),/chat/)
  assert.equal(existsSync('docs/chat.js'),false)
})
