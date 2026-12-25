import test from 'node:test'
import assert from 'node:assert/strict'
import {create,move,view} from '../league.js'
import {incoming,tradeNews,tradePanel} from '../public/trades.js'

const keys='abcdefgh'
function league(size=2) {
  const g=create({name:'League',team:'A',size,solo:false},'a')
  for (const key of keys.slice(1,size)) move(g,{type:'join',team:key.toUpperCase()},key)
  move(g,{type:'start'},'a')
  while (view(g,'a').turn!==null) move(g,{type:'draft',city:g.cities[g.picks.length].name},keys[view(g,'a').turn])
  return g
}
const offer=(g,from,to,give,receive)=>{
  move(g,{type:'trade-propose',to,give,receive},keys[from])
  return g.trades.at(-1).id
}
const statuses=g=>g.trades.map(t=>t.status)
function assertRosters(g) {
  assert.ok(g.lineups.every(l=>l.length===8))
  assert.deepEqual(g.lineups.flat().sort(),g.picks.map(p=>p.city).sort())
}

test('an accepted trade swaps cities in place and keeps the draft log',()=>{
  const g=league(), picks=structuredClone(g.picks), [a,b]=structuredClone(g.lineups)
  const id=offer(g,0,1,[a[0],a[7]],[b[2],b[4]])
  assert.deepEqual(g.lineups,[a,b])
  move(g,{type:'trade-accept',id},'b')
  assert.deepEqual(g.lineups[0],a.with(0,b[2]).with(7,b[4]))
  assert.deepEqual(g.lineups[1],b.with(2,a[0]).with(4,a[7]))
  assert.deepEqual(g.picks,picks)
  assertRosters(g)
  const [t]=view(g,'a').trades
  assert.equal(t.status,'accepted')
  assert.ok(t.closedAt>=t.at)
  assert.throws(()=>move(g,{type:'trade-accept',id},'b'),/no longer open/)
})

test('trades need a finished draft and a shared league',()=>{
  const g=create({name:'L',team:'A',size:2,solo:false},'a')
  move(g,{type:'join',team:'B'},'b')
  assert.throws(()=>move(g,{type:'trade-propose',to:1,give:['Denver'],receive:['Miami']},'a'),/draft ends/)
  const solo=create({name:'L',team:'A',size:2,solo:true},'a')
  while (view(solo,'a').turn!==null) move(solo,{type:'draft',city:solo.cities.find(c=>!solo.picks.some(p=>p.city===c.name)).name},'a')
  assert.throws(()=>offer(solo,0,1,[solo.lineups[0][0]],[solo.lineups[1][0]]),/bots/)
})

test('invalid terms are rejected without recording an offer',()=>{
  const g=league(4), [a,b,c]=g.lineups
  for (const [to,give,receive] of [
    [0,[a[0]],[a[1]]],[9,[a[0]],[b[0]]],['1',[a[0]],[b[0]]],[-1,[a[0]],[b[0]]],[undefined,[a[0]],[b[0]]],
    [1,[],[]],[1,[a[0]],[]],[1,a[0],[b[0]]],[1,[a[0]],undefined],[1,[0],[b[0]]],
    [1,[a[0],a[1]],[b[0]]],[1,[a[0],a[0]],[b[0],b[1]]],
    [1,[b[0]],[b[1]]],[1,[a[0]],[c[0]]],[1,['Atlantis'],[b[0]]]
  ]) assert.throws(()=>offer(g,0,to,give,receive),undefined,JSON.stringify([to,give,receive]))
  assert.equal(g.trades.length,0)
  offer(g,0,1,[a[0],a[1]],[b[0],b[1]])
  assert.throws(()=>offer(g,0,1,[a[1],a[0]],[b[0],b[1]]),/already sent/)
  assert.throws(()=>move(g,{type:'trade-propose',to:1,give:[a[0]],receive:[b[0]]},'stranger'),/No seat/)
})

test('only the right manager can answer or cancel an offer',()=>{
  const g=league(4), id=offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])
  for (const type of ['trade-accept','trade-decline','trade-counter']) assert.throws(()=>move(g,{type,id},'a'),/other manager/)
  assert.throws(()=>move(g,{type:'trade-cancel',id},'b'),/sender/)
  for (const type of ['trade-accept','trade-decline','trade-counter','trade-cancel']) assert.throws(()=>move(g,{type,id},'c'),/not found/)
  assert.throws(()=>move(g,{type:'trade-accept',id:'1'},'b'),/not found/)
  move(g,{type:'trade-decline',id},'b')
  const again=offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])
  move(g,{type:'trade-cancel',id:again},'a')
  assert.deepEqual(statuses(g),['declined','canceled'])
  assert.throws(()=>move(g,{type:'trade-accept',id:again},'b'),/no longer open/)
  assertRosters(g)
})

test('a counter closes the original and reverses who answers',()=>{
  const g=league(), [a,b]=structuredClone(g.lineups), id=offer(g,0,1,[a[0]],[b[0]])
  assert.throws(()=>move(g,{type:'trade-counter',id,give:[b[0]],receive:[a[0]]},'b'),/Change at least/)
  assert.throws(()=>move(g,{type:'trade-counter',id,give:[b[0]],receive:[a[0],a[1]]},'b'),/same number/)
  assert.deepEqual(statuses(g),['pending'])
  move(g,{type:'trade-counter',id,give:[b[1]],receive:[a[0]]},'b')
  assert.deepEqual(statuses(g),['countered','pending'])
  const next=g.trades[1]
  assert.deepEqual([next.from,next.to,next.counterTo],[1,0,id])
  move(g,{type:'trade-accept',id:next.id},'a')
  assert.equal(g.lineups[0][0],b[1])
  assertRosters(g)
})

test('accepting one trade voids every open offer that relied on its cities',()=>{
  const g=league(4), [a,b,c]=structuredClone(g.lineups)
  const first=offer(g,0,1,[a[0]],[b[0]]), rival=offer(g,0,2,[a[0]],[c[0]]), other=offer(g,0,2,[a[3]],[c[3]])
  move(g,{type:'trade-accept',id:first},'b')
  assert.deepEqual(statuses(g),['accepted','void','pending'])
  assert.throws(()=>move(g,{type:'trade-accept',id:rival},'c'),/no longer open/)
  // Moving a city between lineup slots does not make an offer stale.
  move(g,{type:'swap',from:0,to:3},'a')
  move(g,{type:'trade-accept',id:other},'c')
  assert.equal(g.lineups[0][0],c[3])
  assertRosters(g)
})

test('an offer goes stale when rosters change outside a trade',()=>{
  const g=league(), id=offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])
  g.lineups[0][0]='San Francisco'
  assert.equal(view(g,'b').trades[0].status,'void')
  assert.throws(()=>move(g,{type:'trade-accept',id},'b'),/no longer open/)
})

test('open offers stay between two managers and completed trades are public',()=>{
  const g=league(4), id=offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])
  assert.equal(view(g,'a').trades.length,1)
  assert.equal(view(g,'b').trades.length,1)
  assert.deepEqual(view(g,'c').trades,[])
  assert.equal(view(g,'stranger').trades,undefined)
  move(g,{type:'trade-accept',id},'b')
  assert.equal(view(g,'c').trades.length,1)
})

test('rooms saved before trading, including four-round rooms, can trade',()=>{
  const g=create({name:'L',team:'A',size:2,solo:false},'a')
  delete g.slots
  move(g,{type:'join',team:'B'},'b')
  move(g,{type:'start'},'a')
  while (view(g,'a').turn!==null) move(g,{type:'draft',city:g.cities[g.picks.length].name},keys[view(g,'a').turn])
  assert.deepEqual(view(g,'a').trades,[])
  move(g,{type:'trade-accept',id:offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])},'b')
  assert.deepEqual(g.lineups.map(l=>l.length),[4,4])
})

// A stand-in for the browser: enough of an element for the panel to draw into.
function panel(g,key,send) {
  const nodes={}, notices=[], sent=[]
  const root={innerHTML:'',isConnected:true,contains:()=>false,querySelectorAll:()=>[],
    querySelector:s=>s==='#trade-heading'?null:nodes[s]??={focus(){}}}
  const state=()=>({...view(g,key),id:'room'})
  const trades=tradePanel({art:()=>'',notify:m=>notices.push(m),refresh:async()=>trades.mount(root,state()),
    send:async action=>{
      sent.push(action)
      if (send) return send(action)
      move(g,action,key)
      trades.mount(root,state())
      return true
    }})
  trades.mount(root,state())
  return {root,nodes,notices,sent,refresh:()=>trades.mount(root,state()),
    click:(act,id='')=>root.onclick({target:{closest:()=>({dataset:{act,id:String(id)}})}}),
    choose:id=>root.onchange({target:{id:'trade-partner',value:String(id),dataset:{}}}),
    pick:(side,value,checked=true)=>root.onchange({target:{id:'',dataset:{side},value,checked}})}
}

test('managers compose, review, counter and accept in the Trades tab',async()=>{
  const g=league(4), [a,b]=structuredClone(g.lineups)
  g.teams[1]='<b>"B"'
  const A=panel(g,'a'), B=panel(g,'b')
  assert.match(A.root.innerHTML,/No offers waiting/)
  A.click('propose')
  assert.match(A.root.innerHTML,/&lt;b&gt;&quot;B&quot;/)
  assert.doesNotMatch(A.root.innerHTML,/<b>"B"/)
  A.choose(1)
  A.pick('give',a[0])
  assert.match(A.nodes['.trade-balance'].textContent,/at least one city/)
  A.pick('give',a[1])
  A.pick('get',b[5])
  assert.equal(A.nodes['#trade-review'].disabled,true)
  A.pick('give',a[1],false)
  assert.equal(A.nodes['.trade-balance'].textContent,'Even trade: 1 city each.')
  assert.equal(A.nodes['#trade-review'].disabled,false)
  A.click('review')
  assert.match(A.root.innerHTML,/Takes Rainfall 1/)
  assert.equal(A.sent.length,0)
  await A.click('send')
  assert.deepEqual(A.sent,[{type:'trade-propose',to:1,give:[a[0]],receive:[b[5]]}])
  assert.match(A.root.innerHTML,/Cancel offer/)
  B.refresh()
  B.click('counter',1)
  assert.match(B.root.innerHTML,/Change at least one city/)
  B.pick('give',b[5],false)
  B.pick('give',b[6])
  B.click('review')
  await B.click('send')
  assert.deepEqual(statuses(g),['countered','pending'])
  A.refresh()
  A.click('accept',2)
  assert.match(A.root.innerHTML,/can’t be undone/)
  assert.equal(statuses(g)[1],'pending')
  await A.click('confirm')
  assert.equal(g.lineups[0][0],b[6])
  assert.match(A.root.innerHTML,/Accepted/)
  assert.deepEqual(A.notices,['Trade offer sent.','Trade complete. Rosters are updated.'])
})

test('a league update prunes traded cities and closes answered reviews',()=>{
  const g=league(4), [a,b,c]=structuredClone(g.lineups)
  const A=panel(g,'a'), B=panel(g,'b')
  const mine=offer(g,2,0,[c[0]],[a[0]]), theirs=offer(g,2,1,[c[1]],[b[1]])
  A.refresh()
  B.refresh()
  A.click('propose')
  A.choose(1)
  A.pick('give',a[2])
  A.pick('get',b[1])
  A.click('review')
  move(g,{type:'trade-accept',id:theirs},'b')
  A.refresh()
  assert.match(A.root.innerHTML,/Choose at least one city/)
  assert.match(A.notices[0],/changed teams/)
  A.click('accept',mine)
  move(g,{type:'trade-cancel',id:mine},'c')
  A.refresh()
  assert.match(A.root.innerHTML,/Propose trade/)
  assert.equal(A.notices[1],'That offer is no longer open.')
})

test('a rejected action keeps the draft offer and ignores double clicks',async()=>{
  const g=league(), A=panel(g,'a',async()=>undefined)
  A.click('propose')
  A.pick('give',g.lineups[0][0])
  A.pick('get',g.lineups[1][0])
  A.click('review')
  const first=A.click('send')
  A.click('send')
  await first
  assert.equal(A.sent.length,1)
  assert.match(A.root.innerHTML,/Send offer/)
  assert.deepEqual(A.notices,[])
})

test('refreshes announce what other managers did',()=>{
  const g=league(), snap=key=>({...structuredClone(view(g,key)),id:'room'})
  let a=snap('a'), b=snap('b')
  const id=offer(g,0,1,[g.lineups[0][0]],[g.lineups[1][0]])
  assert.equal(tradeNews(b,snap('b')),'A sent you a trade offer.')
  assert.equal(tradeNews(a,snap('a')),'')
  assert.equal(tradeNews(undefined,b),'')
  assert.equal(incoming(snap('b')).length,1)
  a=snap('a')
  move(g,{type:'trade-accept',id},'b')
  assert.equal(tradeNews(a,snap('a')),'B accepted your trade offer.')
  assert.equal(incoming(snap('b')).length,0)
})

test('returning a city to its original owner never revives a stale offer',()=>{
  const g=league(4), original=structuredClone(g.lineups)
  const [a,b,c]=g.lineups
  const id=offer(g,0,1,[a[0]],[b[0]])
  for (let i=0;i<2;i++)
    move(g,{type:'trade-accept',id:offer(g,0,2,[a[0]],[c[0]])},'c')
  assert.deepEqual(g.lineups,original)
  assert.equal(g.trades[0].status,'void')
  assert.throws(()=>move(g,{type:'trade-accept',id},'b'),/no longer open/)
})

test('duplicate ownership blocks acceptance without changing either team or offer',()=>{
  const g=league(4), [a,b,c]=g.lineups
  const id=offer(g,0,1,[a[0]],[b[0]])
  c[2]=a[0]
  const before=structuredClone(g)
  assert.throws(()=>move(g,{type:'trade-accept',id},'b'),/rosters/)
  assert.deepEqual(g,before)
})
