import test from 'node:test'
import assert from 'node:assert/strict'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,lineup,standings}=await import('../public/demo.js')
const {moveStore}=await import('../public/moves.js')

function memory(start){
  const data=new Map(start)
  return {data,getItem:k=>data.get(k)??null,setItem:(k,v)=>data.set(k,String(v)),removeItem:k=>data.delete(k)}
}
const blocked={getItem(){throw Error('denied')},setItem(){throw Error('denied')},removeItem(){throw Error('denied')}}

const mondays=['2026-01-05','2026-01-12','2026-01-19','2026-01-26','2026-02-02','2026-02-09','2026-02-16','2026-02-23']
const original=[0,1,2,3]
const swapped=[3,1,2,0]
const empty={claims:[],dropped:[],priority:3,events:[]}
const later=(n,storage)=>{
  // The same browser, n weeks after the first visit.
  const book=moveStore({key:'k',dates:mondays.slice(0,7),current:4+n,original,rivals:new Set([8,9]),cities:12})
  book.open(storage)
  return book
}

test('saved lineups follow the calendar and a locked week keeps what it had',()=>{
  const storage=memory()
  assert.equal(later(0,storage).save({roster:swapped,...empty}),true)
  assert.deepEqual(Object.keys(JSON.parse(storage.data.get('k')).lineups),['2026-02-02'])
  // Before the move's Monday nothing changes; from then on it carries forward.
  for(const n of [0,1,2]){
    const book=later(n,storage)
    assert.deepEqual(book.on('2026-01-26'),original)
    for(const date of mondays.slice(4)) assert.deepEqual(book.on(date),swapped)
  }
  // A week later, Feb 2 is locked. A new move starts on Feb 9.
  const book=later(1,storage)
  book.save({roster:[0,1,2,4],...empty})
  assert.deepEqual(book.on('2026-02-02'),swapped)
  assert.deepEqual(book.on('2026-02-09'),[0,1,2,4])
  // Going back to the original from here still leaves the locked week alone.
  book.save({roster:original,...empty})
  assert.deepEqual(later(1,storage).on('2026-02-02'),swapped)
  assert.deepEqual(later(1,storage).on('2026-02-09'),original)
})

test('lineups are found by date when week numbers shift',()=>{
  const storage=memory()
  later(0,storage).save({roster:swapped,...empty})
  const shifted=moveStore({key:'k',dates:mondays.slice(1),current:3,original,rivals:new Set(),cities:12})
  shifted.open(storage)
  assert.deepEqual(shifted.on('2026-01-26'),original)
  assert.deepEqual(shifted.on('2026-02-02'),swapped)
})

test('a claim expires once its week has locked',()=>{
  const storage=memory()
  later(0,storage).save({roster:original,...empty,claims:[{add:5,drop:0,week:5,at:1}]})
  assert.deepEqual(later(0,storage).open(storage).claims,[{add:5,drop:0,week:5,at:1}])
  assert.deepEqual(later(1,storage).open(storage).claims,[])
})

test('bad saved data falls back to the original instead of breaking',()=>{
  const state=value=>{
    const storage=memory([['k',typeof value==='string'?value:JSON.stringify(value)]])
    const book=later(0,storage)
    return {book,saved:book.open(storage)}
  }
  for(const junk of ['{',"null",'[]','7','"x"',{version:2,lineups:{'2026-02-02':swapped}},{version:1,lineups:null,events:{},claims:'x',dropped:5}]){
    const {book,saved}=state(junk)
    assert.deepEqual(book.on('2026-02-02'),original,JSON.stringify(junk))
    assert.deepEqual(saved,empty)
  }
  const illegal={unknownCity:[0,1,2,99],duplicate:[0,1,2,2],rivalCity:[0,1,2,8],short:[0,1,2],notNumbers:[0,1,2,'3'],notAList:{0:0}}
  for(const [name,roster] of Object.entries(illegal)){
    assert.deepEqual(state({version:1,lineups:{'2026-02-02':roster}}).book.on('2026-02-02'),original,name)
  }
  // One bad entry doesn't cost the good ones.
  const {book}=state({version:1,lineups:{'2026-02-02':swapped,'2026-02-09':illegal.duplicate,'soon':original}})
  assert.deepEqual(book.on('2026-02-09'),swapped)
  const {saved}=state({version:1,priority:1,dropped:[5,5,99,8],
    claims:[null,{date:'2026-02-02',add:8,drop:0,at:1},{date:'2026-02-02',add:5,drop:7,at:1},{date:'2026-02-02',add:5,drop:0,at:1e99},{date:'2026-02-02',add:5,drop:0,at:1},{date:'2026-02-02',add:5,drop:1,at:1}],
    events:[null,{type:'nope',date:'2026-02-02',at:1},{type:'add',date:'2026-02-02',at:1,add:99,drop:0},{type:'swap',date:'2026-02-02',at:1},{type:'swap',date:'1999-01-04',at:1,swap:'x'}]})
  assert.deepEqual(saved,{events:[],claims:[{add:5,drop:0,week:5,at:1}],dropped:[5],priority:3})
})

test('blocked or missing storage keeps the moves for this visit only',()=>{
  for(const storage of [blocked,null]){
    const book=later(0,storage)
    assert.equal(book.kept,false)
    assert.equal(book.save({roster:swapped,...empty}),false)
    assert.deepEqual(book.on('2026-02-02'),swapped)
    assert.deepEqual(later(0,storage).on('2026-02-02'),original)
  }
})

function open(storage,page='Team'){
  const made=new Map()
  const stub=()=>({showModal(){},close(){},focus(){},textContent:''})
  const main={querySelector:s=>made.get(s)??made.set(s,stub()).get(s)}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[],storage},page)
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  return {main,click,leave,text:s=>main.querySelector(s).textContent}
}
const ids=week=>lineup(0,week).map(p=>p.index)

test('swaps, adds and claims survive a reload, and undo restores the original',()=>{
  const storage=memory()
  let page=open(storage)
  const original=ids(5), played=ids(4), table=standings()
  page.click({week:'1'})
  assert.doesNotMatch(page.main.innerHTML,/Undo all moves/)
  page.click({swap:'0',with:'7'})
  assert.match(page.text('.team-lock span'),/Saved in this browser|saved in this browser/)
  page.click({page:'Cities'})
  page.click({action:'offer',id:'39'})
  page.click({action:'drop',id:String(original[1])})
  page.click({action:'offer',id:'33'})
  page.click({action:'drop',id:String(original[2])})
  page.click({action:'offer',id:'65'})
  page.click({action:'drop',id:String(original[4])})
  assert.match(page.main.innerHTML,/Moves are saved in this browser/)
  const moved=ids(5)
  assert.notDeepEqual(moved,original)
  // Another visit with nothing saved, then the reload.
  open(memory()).leave()
  assert.deepEqual(ids(5),original)
  page=open(storage,'Activity')
  assert.deepEqual(ids(5),moved)
  assert.deepEqual(ids(7),moved)
  assert.deepEqual(ids(4),played)
  assert.deepEqual(standings(),table)
  assert.match(page.main.innerHTML,/Saved in this browser/)
  assert.match(page.main.innerHTML,/Soren moved .*Soren added |Soren added .*Soren moved /s)
  assert.doesNotMatch(page.main.innerHTML,/Resets on reload|until reload/)
  page.click({action:'queue'})
  assert.match(page.main.innerHTML,/My claims · 2/)
  page.click({page:'Team'})
  page.click({week:'1'})
  assert.match(page.main.innerHTML,/data-lineup="undo"/)
  page.click({lineup:'restore'})
  assert.deepEqual(ids(5),original)
  assert.doesNotMatch(page.main.innerHTML,/Undo all moves/)
  page=open(storage,'Activity')
  assert.deepEqual(ids(5),original)
  assert.doesNotMatch(page.main.innerHTML,/Soren (moved|added|claimed)|Pending claims/)
})

test('the page still works when storage is blocked',()=>{
  const page=open(blocked)
  const original=ids(5)
  page.click({week:'1'})
  page.click({swap:'0',with:'7'})
  assert.equal(ids(5)[0],original[7])
  assert.match(page.text('.team-lock span'),/until reload\. This browser blocked saving/)
})

test('a replayed week saves apart from the live league',()=>{
  const storage=memory()
  const page=open(storage)
  page.click({week:'1'})
  page.click({swap:'0',with:'7'})
  assert.deepEqual([...storage.data.keys()],['fantasy-weather:summit:moves:v1:replay:2022-01-24'])
})
