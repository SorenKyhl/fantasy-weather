import test from 'node:test'
import assert from 'node:assert/strict'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {lineupAlerts,alertsPanel}=await import('../public/lineup-alerts.js')
const {showDemo,lineup,total,standings}=await import('../public/demo.js')
const {configure}=await import('../public/scoring/replay.js')
const format=n=>(n/100).toFixed(2)

// Slots: Rain, Snow, Bench. points[city][key] is one projection or one per week (5–6).
function league(roster,points,{banned={},week=5}={}){
  const keys=['rain','snow','flex'], labels=['Rain','Snow','Bench']
  const performance=(city,w,pos)=>{
    const p=points[city][keys[pos]]
    return {projected:banned[city]===keys[pos]?null:Array.isArray(p)?p[w-5]:p??null}
  }
  const eligible=(name,key)=>banned[name]===key?{ok:false,reason:name+' is out'}:{ok:true}
  return {week,first:5,last:6,labels,performance,eligible,
    lineup:w=>{
      assert.ok(w>=5,'locked weeks are never read')
      return roster.map((city,pos)=>({index:city,city:{name:city},key:keys[pos],pos,projected:performance(city,w,pos).projected}))
    }}
}
const alerts=(...args)=>lineupAlerts(league(...args))

test('the best eligible bench upgrade is suggested, using slot projections',()=>{
  const points={A:{rain:500,snow:0,flex:500},B:{rain:0,snow:300,flex:300},C:{rain:900,snow:800,flex:9000}}
  const [alert,...rest]=alerts(['A','B','C'],points)
  assert.equal(rest.length,0)
  assert.equal(alert.kind,'upgrade')
  assert.deepEqual([alert.label,alert.city,alert.swap.city,alert.swap.gain,alert.swap.span],['Snow','B','C',500,1000])
  // Barred from the better slot, the bench city is compared at the one it can fill.
  assert.equal(alerts(['A','B','C'],points,{banned:{C:'snow'}})[0].label,'Rain')
  assert.deepEqual(alerts(['A','B','C'],{...points,C:{rain:500,snow:300,flex:9000}}),[])
  for(const week of [4,7,NaN]) assert.deepEqual(alerts(['A','B','C'],points,{week}),[])
})

test('a gain this week is dropped when the same swap costs more in later weeks',()=>{
  const points={A:{rain:[500,900]},B:{rain:0,snow:300},C:{rain:[900,100],snow:0}}
  assert.deepEqual(alerts(['A','B','C'],points),[])
  assert.equal(alerts(['A','B','C'],{...points,C:{rain:[900,600],snow:0}})[0].swap.span,100)
})

test('missing projections are never treated as an upgrade',()=>{
  const base={A:{rain:500,snow:0},B:{rain:0,snow:300}}
  assert.deepEqual(alerts(['A','B','C'],{...base,C:{}}),[])
  assert.deepEqual(alerts(['A','B','C'],{...base,C:{rain:[900,null],snow:0}}),[])
  // A gap in another week leaves the total incomplete, so there is nothing fair to compare.
  assert.deepEqual(alerts(['A','B','C'],{...base,A:{rain:[500,null],snow:0},C:{rain:900,snow:0}}),[])
})

test('starters who are ineligible or unprojected come first, with a valid fix or none',()=>{
  const points={A:{rain:500,snow:100},B:{rain:0,snow:300},C:{rain:900,snow:800}}
  const out=alerts(['A','B','C'],points,{banned:{B:'snow'}})
  assert.deepEqual(out.map(a=>[a.kind,a.city,a.reason,a.swap.city,a.swap.gain]),[['eligibility','B','B is out','C',800]])
  const missing=alerts(['A','B','C'],{...points,B:{}})
  assert.deepEqual(missing.map(a=>[a.kind,a.city,a.swap.city]),[['projection','B','C']])
  assert.doesNotMatch(alertsPanel(missing,{first:5,last:6,format}),/\+\d/)
  const zero=alerts(['A','B','C'],{A:{rain:500},B:{},C:{snow:0}})
  assert.equal(zero[0].swap.city,'C')
  const stuck=alerts(['A','B','C'],{A:{rain:500,snow:0},B:{rain:0},C:{}},{banned:{B:'snow'}})
  assert.equal(stuck[0].swap,null)
  assert.match(alertsPanel(stuck,{first:5,last:6,format}),/data-page="Cities"/)
  // The bench can't help, but trading two starters can.
  assert.equal(alerts(['A','B','C'],{A:{rain:0,snow:700},B:{rain:600,snow:0},C:{rain:0,snow:0}},{banned:{A:'rain'}})[0].swap.city,'B')
})

test('filling a missing projection is never suggested when it lowers the total',()=>{
  // B has no projection at Snow. Moving A there fills the gap but loses A's 5 points at Rain.
  const points={A:{rain:500,snow:0},B:{rain:0},C:{}}
  assert.equal(alerts(['A','B','C'],points)[0].swap,null)
  // Breaking even this week is not enough if later weeks lose points.
  assert.equal(alerts(['A','B','C'],{...points,A:{rain:[500,500],snow:[500,0]}})[0].swap,null)
  assert.equal(alerts(['A','B','C'],{...points,A:{rain:500,snow:500}})[0].swap.city,'A')
})

test('starters trade places only when the bench offers nothing better',()=>{
  const points={A:{rain:100,snow:700},B:{rain:600,snow:100},C:{rain:50,snow:50}}
  const [trade]=alerts(['A','B','C'],points)
  assert.deepEqual([trade.kind,trade.swap.city,trade.swap.gain],['position','B',1100])
  assert.deepEqual(alerts(['A','B','C'],{...points,A:{rain:100,snow:-500}}),[])
})

function team(){
  const dialog={showModal(){this.shown=true},close(){},focus(){}}, selectors=[]
  const main={querySelector:s=>{selectors.push(s);return dialog}}
  const leave=showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Team')
  return {main,dialog,leave,selectors,click:dataset=>main.onclick({target:{closest:()=>({dataset})}})}
}

test('a rule change that makes starters ineligible raises alerts with an allowed fix',()=>{
  const {main,click,leave}=team()
  const before=lineup(0,5).map(p=>p.index)
  try{
    click({week:'1'})
    click({swap:'2',with:'3'})
    configure('snowSlots','split')
    click({page:'Team'})
    assert.match(main.innerHTML,/Washington can’t score at Snow belt/)
    assert.match(main.innerHTML,/Buffalo can’t score at Sun belt/)
    assert.match(main.innerHTML,/data-swap="2" data-review="3"/)
    // One trade between the two slots fixes both.
    click({swap:'2',with:'3'})
    assert.doesNotMatch(main.innerHTML,/can’t score at/)
    assert.deepEqual(lineup(0,5).map(p=>p.index),before)
  }finally{configure('reset');leave()}
})

test('split snow removes the wrong-belt bench move and uses the selected week for review',t=>{
  configure('snowSlots','split')
  t.after(()=>configure('reset'))
  const {main,dialog,leave,click}=team()
  t.after(leave)
  click({week:'1'})
  assert.doesNotMatch(main.innerHTML,/data-review="7"/)
  click({week:'1'})
  assert.match(main.innerHTML,/data-swap="5" data-review="7"/)
  const before=lineup(0,6)
  click({swap:'5',review:'7'})
  assert.match(dialog.innerHTML,/W6 projection .*\(\+6.26\)/)
  assert.deepEqual(lineup(0,6),before)
})

test('Team alerts open the suggested swap; only choosing there changes unlocked weeks',()=>{
  const {main,dialog,click,leave,selectors}=team()
  const history=standings(), played=lineup(0,4), before=lineup(0,5), was=total(0,5,'projected')
  assert.doesNotMatch(main.innerHTML,/class="lineup-alerts"/)
  assert.match(main.innerHTML,/Chicago projects 10\.00 more than Washington at Snowfall 2/)
  click({notice:'open',id:'lineup:5:0'})
  assert.match(main.innerHTML,/value="5" selected/)
  assert.match(main.innerHTML,/Start Chicago over Washington/)
  assert.match(main.innerHTML,/\+10\.00 projected in Week 5<\/b> · \+51\.83 across Weeks 5–7/)
  assert.match(main.innerHTML,/data-swap="3" data-review="7"/)
  click({swap:'3',review:'7'})
  assert.ok(dialog.shown)
  const [first,...others]=dialog.innerHTML.split('class="drop"').slice(1)
  assert.match(first,/data-with="7".*Confirm swap .*Chicago/)
  assert.equal(others.length,0)
  assert.equal(main.innerHTML.match(/data-id="lineup:5:0"/g).length,1)
  assert.deepEqual(lineup(0,5),before)
  click({swap:'3',with:'7'})
  assert.equal(total(0,5,'projected')-was,1000)
  assert.ok(selectors.includes('.team-row [data-swap="3"]'))
  assert.doesNotMatch(main.innerHTML,/Start Chicago/)
  assert.deepEqual(lineup(0,4),played)
  assert.deepEqual(standings(),history)

  // Taking every suggestion, whichever week shows it, reaches a lineup with none left.
  let steps=0
  for(let quiet=0;quiet<3;){
    const week=Number(main.innerHTML.match(/value="(\d)" selected/)[1])
    const found=main.innerHTML.match(/data-swap="(\d)" data-review="(\d)"/)
    if(found){
      quiet=0
      assert.ok(++steps<30)
      const old=total(0,week,'projected')
      click({swap:found[1],with:found[2]})
      assert.ok(total(0,week,'projected')>old)
    }else{
      quiet++
      click({week:week===7?'-2':'1'})
    }
  }
  assert.doesNotMatch(main.innerHTML,/class="lineup-alerts"/)
  leave()
})
