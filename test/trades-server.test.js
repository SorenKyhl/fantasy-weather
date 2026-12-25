import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {mkdtempSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'

// Drives the real server over HTTP, with one token per manager.
async function start(db) {
  const child=spawn(process.execPath,['server.js'],{cwd:new URL('..',import.meta.url),env:{...process.env,HOST:'127.0.0.1',PORT:0,DB_PATH:db},stdio:['ignore','pipe','inherit']})
  const [line]=await Promise.race([once(child.stdout,'data'),once(child,'exit').then(()=>{throw Error('Server exited.')})])
  return {url:String(line).trim().split(' ').at(-1),async stop(){
    if (child.exitCode!==null) return
    child.kill()
    await once(child,'exit')
  }}
}
const token=i=>String(i).repeat(64)
async function call(url,i,action,id='') {
  const response=await fetch(url+'/api/rooms'+(id&&'/'+id),{method:action?'POST':'GET',
    headers:{Authorization:'Bearer '+token(i),'Content-Type':'application/json'},body:action&&JSON.stringify(action)})
  const text=await response.text()
  return {status:response.status,body:text?JSON.parse(text):null}
}
async function drafted(url,size) {
  let {body:g}=await call(url,0,{type:'create',name:'Race',team:'T0',size,solo:false})
  const {id}=g
  for (let i=1;i<size;i++) await call(url,i,{type:'join',team:'T'+i},id)
  g=(await call(url,0,null,id)).body
  g=(await call(url,0,{type:'start',revision:g.revision},id)).body
  while (!g.complete) g=(await call(url,g.turn,{type:'draft',city:g.cities[g.picks.length].name,revision:g.revision},id)).body
  return g
}
function assertRosters(g) {
  assert.ok(g.lineups.every(l=>l.length===8))
  assert.deepEqual(g.lineups.flat().sort(),g.picks.map(p=>p.city).sort())
}

test('trades over HTTP',async t=>{
  const dir=mkdtempSync(join(tmpdir(),'fantasy-weather-')), db=join(dir,'league.sqlite')
  let server=await start(db)
  t.after(async()=>{
    await server.stop()
    rmSync(dir,{recursive:true,force:true})
  })
  const act=(i,g,action)=>call(server.url,i,{...action,revision:g.revision},g.id)
  const latest=async(i,g)=>(await call(server.url,i,null,g.id)).body

  await t.test('serves the Trades tab files',async()=>{
    for (const [path,type] of [['/trades.js','text/javascript'],['/trades.css','text/css']]) {
      const response=await fetch(server.url+path)
      assert.equal(response.status,200)
      assert.match(response.headers.get('content-type'),new RegExp(type))
      await response.text()
    }
  })

  await t.test('competing accepts for one city: exactly one wins',async()=>{
    let g=await drafted(server.url,4)
    const picks=g.picks, city=g.lineups[0][0]
    for (const to of [1,2,3]) {
      const r=await act(0,g,{type:'trade-propose',to,give:[city],receive:[g.lineups[to][0]]})
      assert.equal(r.status,200)
      g=r.body
    }
    const results=await Promise.all([1,2,3].map(i=>act(i,g,{type:'trade-accept',id:i})))
    assert.deepEqual(results.map(r=>r.status).sort(),[200,409,409])
    const winner=results.findIndex(r=>r.status===200)+1, loser=winner%3+1
    g=await latest(0,g)
    assert.ok(g.lineups[winner].includes(city))
    assert.deepEqual(g.trades.map(t=>t.status),[1,2,3].map(i=>i===winner?'accepted':'void'))
    assertRosters(g)
    assert.deepEqual(g.picks,picks)
    // Retrying with a fresh revision still can't take the traded city.
    const retry=await act(loser,g,{type:'trade-accept',id:loser})
    assert.equal(retry.status,400)
    assert.match(retry.body.error,/no longer open/)
    assert.deepEqual((await latest(0,g)).lineups,g.lineups)
  })

  await t.test('accept racing cancel, and a double accept, each settle once',async()=>{
    let g=await drafted(server.url,2)
    const terms=()=>({type:'trade-propose',to:1,give:[g.lineups[0][0]],receive:[g.lineups[1][0]]})
    g=(await act(0,g,terms())).body
    const before=g.lineups
    const race=await Promise.all([act(1,g,{type:'trade-accept',id:1}),act(0,g,{type:'trade-cancel',id:1})])
    assert.deepEqual(race.map(r=>r.status).sort(),[200,409])
    g=await latest(0,g)
    const accepted=race[0].status===200
    assert.equal(g.trades[0].status,accepted?'accepted':'canceled')
    assert.equal(g.lineups[0][0],before[accepted?1:0][0])

    g=(await act(0,g,terms())).body
    const wanted=g.lineups[1][0]
    const double=await Promise.all([1,1,1].map(i=>act(i,g,{type:'trade-accept',id:2})))
    assert.deepEqual(double.map(r=>r.status).sort(),[200,409,409])
    g=await latest(0,g)
    assert.equal(g.lineups[0][0],wanted)
    assertRosters(g)
  })

  await t.test('counter racing decline leaves one outcome',async()=>{
    let g=await drafted(server.url,2)
    const [a,b]=g.lineups
    g=(await act(0,g,{type:'trade-propose',to:1,give:[a[0]],receive:[b[0]]})).body
    const race=await Promise.all([act(1,g,{type:'trade-counter',id:1,give:[b[1]],receive:[a[0]]}),act(1,g,{type:'trade-decline',id:1})])
    assert.deepEqual(race.map(r=>r.status).sort(),[200,409])
    g=await latest(0,g)
    assert.deepEqual(g.trades.map(t=>t.status),race[0].status===200?['countered','pending']:['declined'])
  })

  await t.test('membership, privacy and history hold across a restart',async()=>{
    let g=await drafted(server.url,4)
    const [a,b]=g.lineups
    g=(await act(0,g,{type:'trade-propose',to:1,give:[a[0]],receive:[b[0]]})).body
    assert.deepEqual((await latest(2,g)).trades,[])
    assert.equal((await latest(9,g)).trades,undefined)
    for (const i of [2,9]) assert.equal((await act(i,g,{type:'trade-accept',id:1})).status,400)
    // Terms sent along with an accept are ignored: the stored offer decides.
    g=(await act(1,g,{type:'trade-accept',id:1,give:[a[1],a[2]],receive:[b[1]]})).body
    assert.deepEqual(g.lineups[0],a.with(0,b[0]))
    await server.stop()
    server=await start(db)
    const saved=await latest(2,g)
    assert.deepEqual(saved.lineups,g.lineups)
    assert.deepEqual(saved.picks,g.picks)
    assert.deepEqual(saved.trades,g.trades)
  })
})
