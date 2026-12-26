import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {createServer} from 'node:net'

const icons={'favicon.ico':'image/x-icon','favicon.svg':'image/svg+xml; charset=utf-8','apple-touch-icon.png':'image/png'}
const file=path=>readFileSync(new URL('../'+path,import.meta.url))

test('both pages link the icons relatively, so they work under /fantasy-weather/',()=>{
  for(const page of ['public/index.html','docs/index.html']){
    const html=file(page).toString()
    for(const name of Object.keys(icons)) assert.ok(html.includes('href="'+name+'"'),page+' '+name)
    assert.match(html,/<meta name="theme-color" content="#131f33">/)
  }
  for(const name of Object.keys(icons)) assert.deepEqual(file('docs/'+name),file('public/'+name),name)
})

test('the Home Screen icon is an opaque 180px PNG',()=>{
  const png=file('public/apple-touch-icon.png')
  assert.deepEqual([png.readUInt32BE(16),png.readUInt32BE(20)],[180,180])
  assert.equal(png[25],2) // RGB, no alpha channel
  assert.equal(png.includes('tRNS'),false)
})

test('the server sends each icon unchanged with its type',async t=>{
  const probe=createServer().listen(0,'127.0.0.1')
  await once(probe,'listening')
  const {port}=probe.address()
  probe.close()
  const server=spawn(process.execPath,['server.js'],{cwd:new URL('..',import.meta.url),env:{...process.env,PORT:String(port),HOST:'127.0.0.1',DB_PATH:':memory:'}})
  t.after(()=>server.kill())
  await once(server.stdout,'data')
  for(const [name,type] of Object.entries(icons)){
    const res=await fetch(`http://127.0.0.1:${port}/${name}`)
    assert.equal(res.status,200,name)
    assert.equal(res.headers.get('content-type'),type)
    assert.deepEqual(Buffer.from(await res.arrayBuffer()),file('public/'+name))
  }
})
