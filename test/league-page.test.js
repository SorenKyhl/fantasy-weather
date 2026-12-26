import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,games,standings,total}=await import('../public/demo.js')
const {leaguePage}=await import('../public/league.js')
const teams=['Soren','Michael','Nick','Brent','Rohit','Jack','Jordan','Patrick']
const points=n=>(n/100).toFixed(2)

function open(page='League',main={}){
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},page)
  return {main,leave,click:dataset=>main.onclick({target:{closest:()=>({dataset})}})}
}
const cards=html=>html.match(/<button class="versus"[\s\S]*?<\/button>/g)
const rows=html=>html.match(/<button class="table-row[\s\S]*?<\/button>/g)

test('League shows matchups above the full standings',()=>{
  const html=open().main.innerHTML
  assert.match(html,/<h1 tabindex="-1">League<\/h1>/)
  assert.ok(html.indexOf('>Matchups</h2>')<html.indexOf('>Standings</h2>'))
  assert.equal(cards(html).length,4)
  assert.ok(cards(html)[0].includes('Soren'))
  const table=standings()
  rows(html).forEach((row,i)=>{
    const {id,name,w,l,points:pf,against}=table[i]
    for(const text of [name,w+'–'+l,points(pf),points(against)]) assert.ok(row.includes(text),text)
    assert.equal(row.includes('mine'),id===0)
  })
  assert.equal(rows(html).length,8)
  // Everything one team scores is scored against another.
  const sum=key=>table.reduce((n,row)=>n+row[key],0)
  assert.equal(sum('points'),sum('against'))
})

test('matchup cards show results, then odds and projections for upcoming weeks',()=>{
  const {main,click}=open()
  games(4).forEach(([a,b],i)=>{
    const card=cards(main.innerHTML)[i]
    for(const id of [a,b]) assert.ok(card.includes(points(total(id,4))))
    assert.ok(card.indexOf(total(a,4)>total(b,4)?'>Won<':'>Lost<')<card.indexOf('<em>VS'))
  })
  click({week:'1'})
  games(5).forEach(([a,b],i)=>{
    const card=cards(main.innerHTML)[i]
    for(const id of [a,b]) assert.ok(card.includes(points(total(id,5,'projected'))))
    const [x,y]=[...card.matchAll(/>(\d+)% win</g)].map(m=>+m[1])
    assert.equal(x+y,100)
    // The card and the matchup page must agree.
    click({focus:String(a)})
    assert.ok(main.innerHTML.includes(`<div class="odds"><b>${x}%</b>`))
    click({page:'League'})
  })
})

test('streaks count consecutive settled results',()=>{
  const scores=[null,[9,1],[1,9],[1,9]]
  const page=leaguePage({teams:['A','B'],games:()=>[[0,1]],total:(id,w)=>scores[w]?.[id]??null,odds:()=>null,
    format:n=>n??'—',badge:()=>'',record:()=>''})
  const html=page({table:[{id:1,name:'B'},{id:0,name:'A'}],settled:3,week:4,weekPicker:''})
  assert.match(rows(html)[0],/streak W">2W/)
  assert.match(rows(html)[1],/streak L">2L/)
  assert.doesNotMatch(cards(html)[0],/% win|NaN|null/)
})

test('matchups and standings rows open the browsed week',()=>{
  const {main,click}=open()
  click({week:'1'})
  const [a,b]=games(5)[1]
  assert.ok(cards(main.innerHTML)[1].includes(`data-focus="${a}"`))
  click({focus:String(a)})
  assert.match(main.innerHTML,/<h1 tabindex="-1">Matchups/)
  assert.match(main.innerHTML,/value="5" selected/)
  assert.ok(main.innerHTML.split('class="board"')[1].split('</section>')[0].includes(teams[b]))
})

test('League is one tab and Scoring opens from the header gear',()=>{
  const gear={attributes:{},setAttribute(k,v){this.attributes[k]=v},removeAttribute(k){delete this.attributes[k]},
    dataset:{page:'Scoring'},closest(){return this},hidden:true}
  const view={history:{replaceState(){},pushState(){}},location:{},scrollTo(){},addEventListener(){},removeEventListener(){},createElement:()=>({}),body:{append(){}}}
  const {main,leave}=open('League',{ownerDocument:{defaultView:view,querySelector:()=>gear,addEventListener(){},removeEventListener(){},createElement:()=>({}),body:{append(){}}},querySelector:()=>null})
  const nav=()=>main.innerHTML.split('<nav')[1].split('</nav>')[0]
  assert.match(nav(),/data-page="League" aria-current="page"/)
  assert.doesNotMatch(nav(),/Standings|Scoring|Home/)
  assert.equal(gear.hidden,false)
  gear.onclick({target:gear})
  assert.match(main.innerHTML,/<h1 tabindex="-1">Scoring/)
  assert.equal(gear.attributes['aria-current'],'page')
  leave()
  assert.equal(gear.hidden,true)
})

test('league links and the gear work in the server app and the static demo',()=>{
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.match(read('public/routes.js'),/'#league'/)
  assert.match(read('server.js'),/'\/league\.js'/)
  assert.equal(read('docs/league.js'),read('public/league.js'))
  for(const file of ['public/index.html','docs/index.html']) assert.match(read(file),/<button id="settings" data-page="Scoring" aria-label/)
  try{
    for(const hash of ['#league','#standings']){
      globalThis.location={hash}
      const main={}
      showDemo(main,{art:()=>'',icon:()=>'',colors:[]})
      assert.match(main.innerHTML,/class="league-page"/)
    }
  }finally{delete globalThis.location}
})
