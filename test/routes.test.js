import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {routes,isDemoHash} from '../public/routes.js'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo}=await import('../public/demo.js')
const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')

test('every route loads the simulated league on its own page',()=>{
  try{
    for(const [hash,page] of Object.entries(routes)){
      assert.ok(isDemoHash(hash),hash)
      globalThis.location={hash}
      // Stop at the first render, before the Map and other views need a real DOM.
      let html
      const main={set innerHTML(value){html=value;throw Error('rendered')}}
      assert.throws(()=>showDemo(main,{art:()=>'',icon:()=>'',colors:[]}),/rendered/,hash)
      assert.match(html,new RegExp('<h1[^>]*>'+page+'</h1>'),hash)
    }
  } finally {delete globalThis.location}
})

test('invite links and unknown hashes still go to the shared league',()=>{
  assert.ok(isDemoHash(''))
  for(const hash of ['#0123456789abcdef0123456789abcdef','#nope','#Sources','#sources/x','#constructor','#__proto__']){
    assert.ok(!isDemoHash(hash),hash)
  }
})

test('the server and the static demo both ship the route list',()=>{
  assert.match(read('public/app.js'),/isDemoHash\(location\.hash\)/)
  assert.match(read('server.js'),/'\/routes\.js'/)
  assert.equal(read('docs/routes.js'),read('public/routes.js'))
})
