import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,games,standings,total}=await import('../public/demo.js')
const teams=['Soren','Michael','Nick','Brent','Rohit','Jack','Jordan','Patrick']
const points=n=>(n/100).toFixed(2)

function open(page='League'){
  const main={}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},page)
  return {main,click:dataset=>main.onclick({target:{closest:()=>({dataset})}})}
}
// The dataset of the button whose markup contains the given text.
function button(html,text){
  const markup=html.match(/<button[\s\S]*?<\/button>/g).find(b=>b.includes(text))
  assert.ok(markup,'No button with '+text)
  return Object.fromEntries([...markup.split('>')[0].matchAll(/data-(\w+)="([^"]*)"/g)].map(m=>[m[1],m[2]]))
}
const section=(html,name)=>html.split(`<section class="${name}`)[1].split('</section>')[0]

test('League home shows my standing and the current matchup from league data',()=>{
  const {main}=open(), html=main.innerHTML, table=standings()
  const rank=table.findIndex(t=>t.id===0), me=table[rank]
  assert.match(html,/<h1 tabindex="-1">Summit League<\/h1>/)
  const summary=section(html,'home-summary')
  assert.ok(summary.includes('#'+(rank+1)+' <small>of 8'))
  assert.ok(summary.includes(me.w+'–'+me.l))
  assert.ok(summary.includes(points(me.points)))
  const opponent=games(4).find(g=>g.includes(0)).find(id=>id!==0)
  const matchup=section(html,'home-matchup')
  assert.match(matchup,/Week 4 matchup <small>Final/)
  assert.ok(matchup.includes(teams[opponent]))
  const margin=total(0,4)-total(opponent,4)
  for(const id of [0,opponent]) assert.ok(matchup.includes(points(total(id,4))))
  assert.ok(matchup.includes((margin>0?'Won':'Lost')+' by '+points(Math.abs(margin))))
})

test('compact standings list the leaders and always include my team',()=>{
  const html=section(open().main.innerHTML,'rank home-standings')
  const expected=standings().map((t,i)=>[t.id,i]).filter(([id,i])=>i<4||id===0).map(([id])=>String(id))
  assert.deepEqual([...html.matchAll(/data-focus="(\d)"/g)].map(m=>m[1]),expected)
})

test('schedule browsing leaves the current matchup alone and drilldowns open the right week',()=>{
  const {main,click}=open()
  const current=section(main.innerHTML,'home-matchup')
  click({week:'1'})
  const html=main.innerHTML, schedule=section(html,'schedule')
  assert.equal(section(html,'home-matchup'),current)
  assert.match(schedule,/Week 5 matchups/)
  assert.match(schedule,/Projected points/)
  for(const id of games(5).flat()) assert.ok(schedule.includes(points(total(id,5,'projected'))))
  assert.equal(schedule.match(/class="game"/g).length,4)

  const [a,b]=games(5)[1]
  click(button(schedule,teams[a]))
  assert.match(main.innerHTML,/value="5" selected/)
  assert.ok(section(main.innerHTML,'board').includes(teams[b]))

  click({page:'League'})
  click(button(section(main.innerHTML,'home-matchup'),'View matchup'))
  assert.match(main.innerHTML,/<h1 tabindex="-1">Matchups/)
  assert.match(main.innerHTML,/value="4" selected/)
  assert.ok(section(main.innerHTML,'board').includes('Soren'))

  click({week:'2'})
  click({page:'League'})
  const leader=standings()[0]
  click(button(section(main.innerHTML,'rank home-standings'),leader.name))
  assert.match(main.innerHTML,/value="4" selected/)
  assert.ok(section(main.innerHTML,'board').includes(leader.name))
})

test('League group lands on Home and keeps Standings and Scoring one step away',()=>{
  const {main,click}=open()
  const group=main.innerHTML.split('id="nav-League"')[1].split('</div>')[0]
  const pages=[...group.matchAll(/data-page="(\w+)"/g)].map(m=>m[1])
  assert.equal(pages[0],'League')
  assert.ok(pages.includes('Standings') && pages.includes('Scoring'))
  assert.match(group,/data-page="League" aria-current="page">Home</)
  assert.match(main.innerHTML,/League, current page Home/)
  assert.equal(main.innerHTML.match(/aria-current="page"/g).length,1)
  for(const [text,page] of [['Full standings','Standings'],['Scoring ›','Scoring'],['My team','Team']]){
    click({page:'League'})
    const body=main.innerHTML.split('</nav>')[1]
    click(button(body,text))
    assert.ok(main.innerHTML.includes(`<h1 tabindex="-1">${page}</h1>`))
  }
})

test('#league opens in the server app and the static demo',async()=>{
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.match(read('public/app.js'),/'#league'/)
  assert.match(read('server.js'),/'\/league-home\.js'/)
  assert.equal(read('docs/league-home.js'),read('public/league-home.js'))
  globalThis.location={hash:'#league',search:''}
  try{
    const main={}
    showDemo(main,{art:()=>'',icon:()=>'',colors:[]})
    assert.match(main.innerHTML,/league-home/)
  }finally{delete globalThis.location}
})
