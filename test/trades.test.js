import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {mkdtempSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {create,move,view} from '../league.js'
import {tradeDesk} from '../public/trades.js'

function room(solo=false) {
  const g=create({name:'League',team:'A',size:4,solo},'a')
  if (!solo) {
    for (const key of 'bcd') move(g,{type:'join',team:key},key)
    move(g,{type:'start'},'a')
  }
  while (!view(g,'a').complete) {
    const city=g.cities.find(c=>!g.picks.some(p=>p.city===c.name)).name
    move(g,{type:'draft',city},g.keys[view(g,'a').turn])
  }
  return g
}
const action=(op,id=1)=>({type:'trade',op,id})
const proposal=(g,to=1)=>({type:'trade',op:'propose',to,give:[g.lineups[0][0]],get:[g.lineups[to][0]]})
function reject(g,a,key='a') {
  const before=structuredClone(g)
  assert.throws(()=>move(g,a,key))
  assert.deepEqual(g,before)
}

test('shared completed drafts only, with distinct managers and balanced, owned cities',()=>{
  const g=room(), p=proposal(g)
  reject(room(true),p)
  reject(g,p,'guest')
  reject(g,p,'c')
  for (const patch of [{to:0,get:p.give},{to:4},{to:'1'},{give:[]},{get:null},{give:'bad'},
    {give:p.get},{get:['unknown']},{give:g.lineups[0].slice(0,2)},
    {give:[...p.give,...p.give],get:g.lineups[1].slice(0,2)}]) reject(g,{...p,...patch})
  g.lineups[3][1]=g.lineups[0][1]
  reject(g,p)
  g.picks.pop()
  g.lineups[3].pop()
  reject(g,p)
})

test('only parties can act, counters reverse roles and preserve closed terms',()=>{
  const g=room(), p=proposal(g)
  move(g,p,'a')
  for (const op of ['accept','counter','decline','cancel']) reject(g,action(op),'c')
  reject(g,action('cancel'),'b')
  reject(g,action('accept'))
  reject(g,action('decline'))
  reject(g,action('accept',99),'b')
  const counter={...action('counter'),to:0,give:p.get,get:[g.lineups[0][1]]}
  reject(g,{...counter,get:[]},'b')
  reject(g,{...counter,to:2,get:[g.lineups[2][0]]},'b')
  move(g,counter,'b')
  assert.equal(g.trades[0].status,'countered')
  assert.equal(g.trades[1].counterOf,1)
  assert.equal(g.trades[1].from,1)
  reject(g,action('accept'),'b')
  reject(g,action('accept',2),'b')
  move(g,action('decline',2),'a')
  move(g,p,'a')
  move(g,action('cancel',3),'a')
  assert.deepEqual(g.trades.map(t=>t.status),['countered','declined','cancelled'])
  assert.equal(view(g,'guest').trades,undefined)
})

test('multi-city acceptance follows ownership after swaps and expires only conflicting offers',()=>{
  const g=room(), before=structuredClone(g)
  const give=g.lineups[0].slice(0,2), get=g.lineups[1].slice(0,2)
  move(g,{...proposal(g),give,get},'a')
  move(g,proposal(g,2),'a')
  move(g,{...proposal(g,3),give:[g.lineups[0][3]]},'a')
  move(g,{type:'swap',from:0,to:2},'a')
  move(g,action('accept'),'b')
  assert.deepEqual(g.trades.map(t=>t.status),['accepted','expired','pending'])
  assert.deepEqual(g.lineups[0].slice(0,3),[before.lineups[0][2],get[1],get[0]])
  assert.deepEqual(g.lineups[1].slice(0,2),give)
  assert.deepEqual(g.picks,before.picks)
  reject(g,action('accept',2),'c')
  reject(g,action('accept'),'b')
})

test('recipient can review and submit a reversed counter from the desk',()=>{
  const g=room()
  move(g,proposal(g),'a')
  const state=view(g,'b')
  let sent
  const desk=tradeDesk(String,()=>{},a=>sent=a)
  assert.equal(desk.label(state),'Trades (1)')
  assert.match(desk.html(state),/>Accept</)
  const previous=globalThis.document
  try {
    globalThis.document={querySelector:()=>null}
    desk.click(state,{trade:'counter',id:'1'})
    assert.match(desk.html(state),/You receive/)
    desk.click(state,{trade:'review'})
    assert.match(desk.html(state),/Send counter/)
    desk.click(state,{trade:'send'})
    move(g,sent,'b')
    assert.deepEqual(g.trades[1].give,g.trades[0].get)
  } finally {globalThis.document=previous}
})

test('HTTP clients race accept against cancel, then reload persisted history',async t=>{
  const dir=mkdtempSync(join(tmpdir(),'weather-trades-'))
  t.after(()=>rmSync(dir,{recursive:true,force:true}))
  let url, child
  async function start() {
    child=spawn(process.execPath,['server.js'],{env:{...process.env,HOST:'127.0.0.1',PORT:'0',DB_PATH:join(dir,'room.sqlite')}})
    const [line]=await once(child.stdout,'data')
    url=String(line).trim().split(' ').at(-1)+'/api/rooms'
  }
  async function stop() {
    const done=once(child,'exit')
    child.kill()
    await done
  }
  await start()
  t.after(stop)
  async function request(key,data) {
    return fetch(url,{method:data?'POST':'GET',headers:{Authorization:'Bearer '+key.repeat(64),'Content-Type':'application/json'},body:JSON.stringify(data)})
  }
  async function update(key,data) {
    const response=await request(key,data)
    assert.equal(response.status,200)
    return response.json()
  }
  let g=await update('a',{type:'create',name:'League',team:'A',size:2})
  const id=g.id
  url+='/'+id
  g=await update('b',{type:'join',team:'B'})
  g=await update('a',{type:'start',revision:g.revision})
  while (!g.complete) g=await update('ab'[g.turn],{type:'draft',city:g.cities[g.picks.length].name,revision:g.revision})
  const original=g
  g=await update('a',{...proposal(g),revision:g.revision})
  const race=await Promise.all([request('a',{...action('cancel'),revision:g.revision}),request('b',{...action('accept'),revision:g.revision})])
  assert.deepEqual(race.map(r=>r.status).sort(),[200,409])
  const winner=await race.find(r=>r.ok).json()
  assert.equal(winner.revision,g.revision+1)
  assert.equal(winner.trades[0].status,race[0].ok?'cancelled':'accepted')
  assert.equal((await request('b',{...action('accept'),revision:winner.revision})).status,400)
  // Two simultaneous acceptances requesting the same city cannot both succeed.
  const first=await update('a',{...proposal(winner),revision:winner.revision})
  const second=await update('a',{...proposal(first),give:[first.lineups[0][1]],revision:first.revision})
  const accepts=await Promise.all([2,3].map(id=>request('b',{...action('accept',id),revision:second.revision})))
  assert.deepEqual(accepts.map(r=>r.status).sort(),[200,409])
  const final=await accepts.find(r=>r.ok).json()
  assert.deepEqual(final.trades.slice(1).map(t=>t.status).sort(),['accepted','expired'])
  assert.equal(new Set(final.lineups.flat()).size,original.picks.length)
  await stop()
  await start()
  url+='/'+id
  const restored=await update('a')
  assert.deepEqual(restored.trades,final.trades)
  assert.deepEqual(restored.lineups,final.lineups)
  assert.deepEqual(restored.picks,original.picks)
})
