import test from 'node:test'
import assert from 'node:assert/strict'
import {create,move,view} from '../league.js'

const make = (solo=false,size=2)=>create({name:'League',team:'A',size,solo},'a')
const join = {type:'join',team:'B'}
const start = {type:'start'}
const draft = city=>({type:'draft',city})

test('only host can start a full league and keys stay private',()=>{
  const g=make()
  assert.throws(()=>move(g,start,'a'))
  move(g,join,'b')
  assert.throws(()=>move(g,start,'b'))
  assert.throws(()=>move(g,join,'c'))
  assert.equal(view(g,'c').teams,undefined)
  assert.equal(view(g,'a').keys,undefined)
  move(g,start,'a')
  assert.throws(()=>move(g,draft('Denver'),'b'))
  move(g,draft('Denver'),'a')
  assert.throws(()=>move(g,draft('Denver'),'b'))
})

test('snake order, completion and roster isolation',()=>{
  const g=make()
  move(g,join,'b')
  move(g,start,'a')
  for (const [i,key] of [...'abbaabbaabbaabba'].entries()) move(g,draft(g.cities[i].name),key)
  assert.ok(view(g,'a').complete)
  assert.throws(()=>move(g,draft(g.cities[16].name),'a'))
  const before=[...g.lineups[1]]
  move(g,{type:'swap',from:0,to:1},'a')
  assert.deepEqual(g.lineups[1],before)
  assert.equal(g.lineups[0][0],g.cities[3].name)
})

test('practice bots complete every league without duplicates',()=>{
  for (const size of [2,4,6,8]) {
    const g=make(true,size)
    for(let i=0;i<8;i++) move(g,draft(g.cities.find(c=>!g.picks.some(p=>p.city===c.name)).name),'a')
    assert.equal(new Set(g.picks.map(p=>p.city)).size,size*8)
    assert.ok(view(g,'a').complete)
  }
})

test('existing four-round rooms keep their original format',()=>{
  const g=make(true)
  delete g.slots
  for(let i=0;i<4;i++) move(g,draft(g.cities.find(c=>!g.picks.some(p=>p.city===c.name)).name),'a')
  assert.equal(view(g,'a').slots.length,4)
  assert.equal(view(g,'a').complete,true)
})

test('a saved choice must still be available and explicitly drafted on the current turn',()=>{
  const g=make()
  move(g,join,'b')
  move(g,start,'a')
  const [first,second,third,fourth]=g.cities.map(c=>c.name)
  move(g,draft(first),'a')
  assert.throws(()=>move(g,draft(second),'a'),/unavailable/)
  move(g,draft(second),'b')
  move(g,draft(third),'b')
  assert.equal(view(g,'a').turn,0)
  assert.throws(()=>move(g,draft(second),'a'),/unavailable/)
  assert.deepEqual(g.lineups[0],[first])
  move(g,draft(fourth),'a')
  assert.deepEqual(g.lineups[0],[first,fourth])
})
