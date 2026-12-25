import test from 'node:test'
import assert from 'node:assert/strict'
import {create,move,view} from '../league.js'
import {draftBoard,draftRounds,turnMessage,pickList} from '../public/draft-board.js'
import {draftRoom} from '../public/draft-room.js'
import {mkdtempSync,symlinkSync,rmSync,readFileSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'

const helpers={colors:Array(8).fill('#fff'),esc:s=>s.replaceAll('<','&lt;'),art:()=>'',icon:()=>''}
for(const size of [2,4,6,8]) test('board follows shared room turns for '+size+' managers',()=>{
  const game=create({size,name:'League',team:'<A>'},0)
  for(let i=1;i<size;i++) move(game,{type:'join',team:'Team '+i},i)
  move(game,{type:'start'},0)
  let previousNext
  for(let n=0;n<game.slots.length*size;n++){
    const g=view(game,size-1)
    const cells=draftRounds(g).flat()
    const current=cells.filter(c=>c.current)
    assert.deepEqual(current.map(c=>c.team),[g.turn])
    assert.equal(current[0].index,n)
    if(n) assert.equal(previousNext,g.turn)
    previousNext=cells.find(c=>c.next)?.team
    assert.equal(cells.filter(c=>c.mine).length,g.slots.length)
    for(const c of cells) if(c.pick) assert.equal(c.pick.team,c.team)
    move(game,{type:'draft',city:g.cities[n].name},g.turn)
  }
  assert.equal(previousNext,undefined)
  const html=draftBoard(view(game,0),helpers)
  assert.match(html,/Final draft board/)
  assert.doesNotMatch(html,/On the clock|Up next|<A>/)
  assert.match(html,/&lt;A> \(you\)/)
  assert.match(html,/#1 · NY<\/small><b>Buffalo/)
  assert.equal(html.match(/<td /g).length,size*game.slots.length)
  move(game,{type:'swap',from:0,to:1},0)
  assert.equal(draftBoard(view(game,0),helpers),html)
})

test('practice picks, personal history and full log use the same room actions',async()=>{
  const game=create({size:4,solo:true,name:'League',team:'A'},0)
  delete game.slots
  const elements={'#rows':{},'.filters input':{},'#region':{}}
  const main={ownerDocument:{},querySelector:s=>elements[s]}
  const render=draftRoom(main,{...helpers,sync(action){
    move(game,action,0)
    render(view(game,0))
  }})
  render(view(game,0))
  const click=dataset=>main.onclick({target:{dataset}})
  assert.match(main.innerHTML,/On the clock/)
  await click({city:'Buffalo'})
  assert.doesNotMatch(elements['#rows'].innerHTML,/data-city="Buffalo"/)
  await click({tab:'My picks'})
  const history=()=>main.innerHTML.split('</button></div>\n    ').at(-1).split('</section>')[0]
  assert.match(history(),/R1 · #1.*?<b>Buffalo/s)
  assert.doesNotMatch(history(),/R1 · #2/)
  await click({tab:'Draft log'})
  assert.match(history(),/R1 · #2/)
  assert.equal(game.picks.length,7)
  assert.equal(main.innerHTML.match(/scope="row"/g).length,4)
})

test('static build ships relative practice assets and playable bot rules',async t=>{
  const cwd=mkdtempSync(join(tmpdir(),'draft-demo-'))
  t.after(()=>rmSync(cwd,{recursive:true,force:true}))
  for(const name of ['public','league.js']) symlinkSync(resolve(name),join(cwd,name))
  execFileSync(process.execPath,[resolve('build-demo.js')],{cwd})
  const path=file=>join(cwd,'docs',file)
  assert.match(readFileSync(path('index.html'),'utf8'),/href=".\/practice.html"/)
  const page=readFileSync(path('practice.html'),'utf8')
  assert.match(page,/href=".\/draft.css"/)
  new Function(page.split('<script type="module">')[1].split('</script>')[0].replace(/^import .*$/gm,''))
  const {practice}=await import(path('practice.js'))
  const rules=await import(path('draft-engine.js'))
  const form={elements:{team:{value:'Local'},size:{value:'6'}}}
  const main={ownerDocument:{},querySelector:s=>s==='form'?form:s==='.snake-scroll'?null:{}}
  practice(main,helpers,rules)
  form.onsubmit({preventDefault(){}})
  await main.onclick({target:{dataset:{city:'Denver'}}})
  assert.match(main.innerHTML,/Pick 12/)
})

test('personal picks show both sides of the snake and announce the latest selection',()=>{
  const game=create({size:2,name:'League',team:'West'},0)
  move(game,{type:'join',team:'<East>'},1)
  move(game,{type:'start'},0)
  assert.match(draftBoard(view(game,1),helpers),/Your turn in <b>1 pick</)
  move(game,{type:'draft',city:'Buffalo'},0)
  const g=view(game,1)
  assert.equal(turnMessage(g),'West drafted Buffalo. Your pick.')
  const list=pickList(g,true,helpers)
  assert.match(list,/R1 · #2.*?Your pick.*?R2 · #3.*?Up next/s)
  assert.doesNotMatch(list,/Buffalo/)
  move(game,{type:'draft',city:'Denver'},1)
  const history=pickList(view(game,0),false,helpers)
  assert.match(history,/Denver.*?&lt;East>.*?Buffalo/s)
  assert.doesNotMatch(history,/<East>/)
  assert.equal(turnMessage(view(game,0)),'<East> drafted Denver. <East> is on the clock.')
})

test('the board follows new picks in rooms that change in place, but not roster swaps',()=>{
  const game=create({size:4,name:'Practice',team:'Me',solo:true},'local')
  const cell={offsetLeft:0,offsetTop:170,offsetWidth:120,offsetHeight:59}
  const board={clientWidth:290,clientHeight:216,scrollLeft:0,scrollTop:0,
    querySelector:()=>cell,scrollTo(x,y){this.scrollLeft=x;this.scrollTop=y}}
  const main={ownerDocument:{},querySelector:s=>s==='.snake-scroll'?main.innerHTML?board:null:{}}
  const render=draftRoom(main,{...helpers,sync(){},notify(){}})
  render(view(game,'local'))
  const followed=board.scrollTop
  assert.notEqual(followed,0)
  board.scrollTop=7
  move(game,{type:'draft',city:'Buffalo'},'local')
  render(view(game,'local'))
  assert.equal(board.scrollTop,followed)
  move(game,{type:'draft',city:game.cities.find(c=>!game.picks.some(p=>p.city===c.name)).name},'local')
  render(view(game,'local'))
  board.scrollTop=7
  move(game,{type:'swap',from:0,to:1},'local')
  render(view(game,'local'))
  assert.equal(board.scrollTop,7)
})
