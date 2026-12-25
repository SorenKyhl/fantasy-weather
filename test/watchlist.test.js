import test from 'node:test'
import assert from 'node:assert/strict'

process.env.REPLAY_WEEK='2022-01-24'
const {watchlist}=await import('../public/watchlist.js')
const {showDemo,lineup}=await import('../public/demo.js')

function memoryStorage(data={}){
  return {data,getItem:key=>data[key]??null,setItem(key,value){data[key]=value}}
}

// Just enough of a window for navigation, storage and focus.
function open(localStorage=memoryStorage()){
  const focused=[]
  const main={
    querySelectorAll:()=>[...main.innerHTML.matchAll(/data-watch="(\d+)"/g)].map(m=>star(m[1])),
    querySelector(selector){
      const attribute=selector.match(/^\[(.+)\]$/)?.[1]
      if(selector==='#pool') return pool
      return attribute && main.innerHTML.includes(attribute)?{focus:()=>focused.push(attribute)}:null
    }
  }
  const pool={}
  const stars=new Map()
  function star(id){
    if(!stars.has(id)) stars.set(id,{dataset:{watch:id},closest(){return this}})
    return stars.get(id)
  }
  const history={state:null,pushState(state){this.state=state},replaceState(state){this.state=state}}
  const win={localStorage,history,location:{hash:'#cities'},addEventListener(){},removeEventListener(){},scrollTo(){}}
  main.ownerDocument={defaultView:win,addEventListener(){},removeEventListener(){}}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Cities')
  const click=dataset=>main.onclick({target:dataset.watch?star(dataset.watch):{closest:()=>({dataset})}})
  const shown=()=>[...main.innerHTML.split('id="pool"')[1].matchAll(/data-profile="(\d+)"/g)].map(m=>+m[1])
  const search=value=>{main.oninput({target:{type:'search',value}});return pool.innerHTML}
  return {main,click,shown,search,focused,history}
}

test('each league keeps its own list and ignores damaged or unknown entries',()=>{
  const storage=memoryStorage()
  const list=league=>watchlist(league,['Buffalo','Miami'],()=>storage)
  assert.equal(list('a').toggle('Buffalo'),true)
  list('b').toggle('Miami')
  assert.deepEqual([...list('a').names()],['Buffalo'])
  assert.deepEqual([...list('b').names()],['Miami'])
  list('a').toggle('Buffalo')
  list('a').toggle('Atlantis')
  assert.equal(list('a').names().size,0)
  for(const bad of ['{','null','{"a":1}','["Atlantis",7]']){
    storage.data['watchlist:a']=bad
    assert.equal(list('a').names().size,0)
  }
})

test('blocked storage keeps stars for the visit and says so',()=>{
  const {main,click}=open({getItem(){throw Error()},setItem(){throw Error()}})
  click({watch:'0'})
  assert.match(main.innerHTML,/data-watch="0" aria-pressed="true"/)
  assert.match(main.innerHTML,/role="status">This browser can’t save your watchlist/)
})

test('stars in rows and profiles share one list that survives a reload',()=>{
  const storage=memoryStorage()
  const {main,click}=open(storage)
  assert.equal(main.innerHTML.match(/data-watch=/g).length,72)
  click({watch:'0'})
  click({profile:'0',pos:'0'})
  assert.match(main.innerHTML,/data-watch="0" aria-pressed="true" aria-label="Watch Buffalo, NY"/)
  click({profile:'33',pos:'0'})
  click({watch:'33'})
  assert.match(main.innerHTML,/class="bio"/)
  const reloaded=open(storage)
  assert.match(reloaded.main.innerHTML,/Watchlist \(2\)/)
  reloaded.click({action:'watching'})
  assert.deepEqual(reloaded.shown().sort((a,b)=>a-b),[0,33])
})

test('the filter combines with tabs, position and search, and offers the right acquisition',()=>{
  const {main,click,shown,search,history}=open()
  // Buffalo is rostered, Philadelphia is on waivers, Louisville is a free agent.
  for(const watch of ['0','33','70']) click({watch})
  click({action:'watching'})
  assert.equal(history.state.city.watching,true)
  assert.equal(shown().length,3)
  assert.match(main.innerHTML,/data-id="33">Claim</)
  assert.match(main.innerHTML,/data-id="70">\+ Add</)
  assert.doesNotMatch(main.innerHTML,/data-action="offer" data-id="0"/)
  click({action:'tab',tab:'Available'})
  assert.deepEqual(shown().sort((a,b)=>a-b),[33,70])
  main.onchange({target:{type:'select-one',name:'position',value:'1',closest:()=>null}})
  assert.equal(shown().length,2)
  click({action:'tab',tab:'Waivers'})
  assert.deepEqual(shown(),[33])
  assert.match(search('phil'),/data-profile="33"/)
  assert.match(search('denver'),/Show all watched cities/)
  click({action:'watched'})
  assert.equal(shown().length,3)
  // A claim leaves the city on the watchlist, marked as pending.
  click({action:'offer',id:'33'})
  click({action:'drop',id:String(lineup(0,5)[0].index)})
  assert.deepEqual(shown(),[33])
  assert.match(main.innerHTML,/>Pending</)
  click({action:'queue'})
  assert.match(main.innerHTML,/data-action="watching" aria-pressed="false"/)
})

test('unstarring moves focus to a neighbor and an empty list explains itself',()=>{
  const {main,click,shown,focused}=open()
  click({watch:'0'})
  assert.equal(focused.at(-1),'data-watch="0"')
  click({watch:'2'})
  click({action:'watching'})
  const [first,second]=shown()
  click({watch:String(first)})
  assert.equal(focused.at(-1),`data-watch="${second}"`)
  click({watch:String(second)})
  assert.equal(focused.at(-1),'data-action="watching"')
  assert.match(main.innerHTML,/Your watchlist is empty/)
  click({action:'browse'})
  assert.equal(shown().length,72)
})

test('the static demo and the server both ship the watchlist module',async()=>{
  const {readFileSync}=await import('node:fs')
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.equal(read('docs/watchlist.js'),read('public/watchlist.js'))
  assert.match(read('server.js'),/'\/watchlist\.js','text\/javascript'/)
})
