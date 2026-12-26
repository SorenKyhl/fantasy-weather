import test from 'node:test'
import assert from 'node:assert/strict'
// Pin the replay so the checks don't depend on today's place in the season.
process.env.REPLAY_WEEK ??= '2022-01-24'
const {games,lineup,total,showDemo}=await import('../public/demo.js')
const {history,dates,rules,configure,current}=await import('../public/scoring/replay.js')
import {loadHistory,mergeLive,createScorer} from '../public/scoring/index.js'
import {scoringFeed,feedView,dayName} from '../public/scoring-feed.js'

function starters(pair,w){
  return pair.flatMap(id=>lineup(id,w).slice(0,-1).map(({city,key},slot)=>({id,slot,key,city:city.name})))
}

test('starter changes reconcile in cents for every played matchup under both rule sets',()=>{
  try{
    for(const split of [false,true]){
      if(split){
        configure('snowSlots','split')
        configure('rain','percentile')
        configure('dryWeeks','penalty')
      }
      for(let w=1;w<=current;w++) for(const pair of games(w)){
        const groups=scoringFeed(history,rules(),dates[w-1],starters(pair,w))
        const sum=new Map()
        for(const group of groups){
          for(const {id,delta} of group.events) sum.set(id,(sum.get(id)??0)+delta)
          for(const id of pair) assert.equal(sum.get(id)??0,group.totals.get(id)??0)
        }
        for(const id of pair) assert.equal(groups.at(-1)?.totals.get(id)??null,total(id,w))
      }
    }
  }finally{configure('reset')}
})

test('daily flex changes winner and drops as the running mean moves toward normal, then incomplete scores are removed',async()=>{
  const archive=await loadHistory(undefined,{live:false})
  const city='Seattle',id=createScorer(archive).station(city).id
  const dates=['2099-01-05','2099-01-06','2099-01-07','2099-01-12']
  const data=mergeLive(archive,{dates,stations:{[id]:{
    [dates[2]]:{precip:20},
    [dates[1]]:{high:30,low:10},
    [dates[0]]:{high:90,low:80},
    [dates[3]]:{precip:1}
  }}})
  const groups=scoringFeed(data,{},dates[0],[{id:1,city,key:'flex',slot:6},{id:2,city,key:'rain',slot:0}])
  const [first,second,third,close]=groups
  assert.deepEqual(groups.slice(0,3).map(g=>g.date),dates.slice(0,3))
  assert.equal(first.events.length,1)
  assert.equal(first.events[0].winner,'temperature')
  assert.ok(second.events[0].delta<0)
  assert.equal(third.events[0].winner,'rain')
  assert.equal(third.events[0].delta,20000-second.events[0].score)
  assert.equal(close.kind,'settlement')
  assert.equal(close.date,null)
  assert.equal(close.totals.size,0)
  assert.ok(close.events.every(e=>e.score===null && e.delta===-20000))
})

test('weekly archives have a single summary without daily events',()=>{
  const groups=scoringFeed(history,rules(),'2021-02-15',[{id:0,city:'Seattle',key:'rain',slot:0}])
  assert.deepEqual(groups.map(g=>g.kind),['weekly'])
  assert.equal(groups[0].events[0].date,null)
})

test('Matchups switches pairing and week, opens score math and returns to the lineup',()=>{
  const dialog={showModal(){this.open=true}}
  const main={querySelector:()=>dialog}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Matchups')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  click({matchup:'feed'})
  const pair=games(current)[1]
  click({focus:String(pair[0])})
  const groups=scoringFeed(history,rules(),dates[current-1],starters(pair,current))
  if(groups.length){
    const event=groups[0].events[0]
    assert.ok(main.innerHTML.includes(event.city))
    assert.ok(!main.innerHTML.split('class="score-feed"')[1].includes('>Bench'))
    click({change:'0:0'})
    assert.ok(dialog.open && dialog.innerHTML.includes(event.how))
    if(event.date) assert.ok(dialog.innerHTML.includes('Through '+dayName(event.date,'short')))
  }
  click({week:'1'})
  assert.match(main.innerHTML,/Upcoming matchup/)
  assert.doesNotMatch(main.innerHTML,/data-change=/)
  click({matchup:'lineup'})
  assert.match(main.innerHTML,/class="duel"/)
  leave()
})

test('each dated contribution matches replaying only reports available through that day',async()=>{
  const archive=await loadHistory(undefined,{live:false})
  const scorer=createScorer(archive)
  const cities=['Seattle','Buffalo']
  const players=cities.flatMap((city,id)=>['rain','snow','temperature','flex'].map((key,slot)=>({city,id,key,slot})))
  const dates=['2099-01-05','2099-01-06','2099-01-07']
  const rows=[
    [{precip:0,snow:0,high:55,low:35},{precip:0.12,high:45,low:30},{precip:1.8,high:39,low:27}],
    [null,{snow:3.1,high:28,low:15},{snow:0,precip:0.25,high:31,low:18}]
  ]
  function through(n){
    const stations=Object.fromEntries(cities.map((city,i)=>[scorer.station(city).id,
      Object.fromEntries(dates.slice(0,n).flatMap((date,j)=>rows[i][j]?[[date,rows[i][j]]]:[]))]))
    return mergeLive(archive,{dates:dates.slice(0,n),stations})
  }
  const config={methods:{rain:'percentile'},dryWeeks:'penalty'}
  const groups=scoringFeed(through(3),config,dates[0],players)
  assert.deepEqual(groups.map(group=>group.date),dates)
  assert.ok(groups[0].events.some(event=>event.delta<0))
  assert.equal(groups[0].totals.has(1),false)
  const running=new Map()
  for(const [i,group] of groups.entries()){
    const expected=createScorer(through(i+1),config)
    for(const event of group.events){
      const key=event.city+event.key
      running.set(key,(running.get(key)??0)+event.delta)
      assert.equal(event.how,expected.explain(event.city,event.winner??event.key,dates[0]))
    }
    for(const {city,key} of players){
      const {points}=expected.score(city,key,dates[0])
      assert.equal(running.get(city+key)??null,points==null?null:Math.round(points*100))
    }
  }
})

test('daily rows show flex switches and signed changes, and name starters without usable readings',async()=>{
  const archive=await loadHistory(undefined,{live:false})
  const id=createScorer(archive).station('Seattle').id
  const dates=['2099-01-05','2099-01-06','2099-01-07']
  const history=mergeLive(archive,{dates,issued:{[id]:{[dates[2]]:'209901080130'}},stations:{[id]:{
    [dates[0]]:{high:90,low:80},[dates[1]]:{precip:null},[dates[2]]:{precip:20,high:30,low:10}
  }}})
  const players=[{id:0,city:'Seattle',key:'flex',slot:0},{id:0,city:'Seattle',key:'rain',slot:1}]
  const groups=scoringFeed(history,{},dates[0],players)
  assert.deepEqual(groups.map(g=>g.missing),[['Seattle'],['Seattle','Seattle'],[]])
  assert.equal(groups[1].events.length,0)
  assert.equal(groups[2].events[0].switched,'temperature')
  assert.match(groups[2].events[0].source,/datetime="2099-01-08T01:30:00.000Z"/)
  const html=feedView(groups,{pair:[0,1],teams:['A <b>','B'],badge:()=>'',labels:['Flex','Rain'],format:v=>v==null?'—':(v/100).toFixed(2)})
  assert.match(html,/Temperature → Rain/)
  assert.match(html,/No starter points changed/)
  assert.match(html,/Missing reports · Seattle</)
  assert.ok(html.includes('A &lt;b&gt;'))
})
