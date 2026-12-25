import test from 'node:test'
import assert from 'node:assert/strict'

process.env.REPLAY_WEEK='2022-01-24'
const {showDemo,lineup,standings,total,mapCities}=await import('../public/demo.js')
const {configure}=await import('../public/scoring/replay.js')

function team(){
  const dialog={showModal(){},close(){},focus(){}}
  // The city profile opens in its own dialog beside the page.
  const profile={}
  const ownerDocument={querySelector:()=>null,addEventListener(){},createElement:()=>profile,body:{append(){}}}
  const main={ownerDocument,querySelector:()=>dialog}
  showDemo(main,{art:()=>'',icon:()=>'',colors:[]},'Team')
  const click=dataset=>main.onclick({target:{closest:()=>({dataset})}})
  return {main,click,dialog,profile}
}

test('Team locks played weeks and shares upcoming swaps with matchups, map and acquisitions',()=>{
  const {main,click,dialog,profile}=team()
  const history=standings(), played=lineup(0,4), before=lineup(0,5)
  assert.match(main.innerHTML,/Lineup locked/)
  assert.doesNotMatch(main.innerHTML,/data-swap=/)
  click({swap:'0',with:'7'})
  assert.deepEqual(lineup(0,5),before)
  click({week:'1'})
  click({swap:'0'})
  assert.match(dialog.innerHTML,/Bench · Chicago/)
  const swapPreview=dialog.innerHTML.split('Bench · Chicago')[1]
  assert.match(swapPreview,/Chicago → Rainfall 1/)
  assert.deepEqual(lineup(0,5),before)
  click({swap:'0',with:'7'})
  const after=lineup(0,5)
  assert.equal(after[0].index,before[7].index)
  assert.equal(after[7].index,before[0].index)
  assert.equal(after[0].key,'rain')
  assert.equal(mapCities(7)[after[0].index].slot,'Rainfall 1')
  const projection=after.slice(0,-1).reduce((sum,p)=>sum+p.projected,0)
  assert.equal(total(0,5,'projected'),projection)
  assert.ok(swapPreview.includes('W5 projection '+(projection/100).toFixed(2)))
  assert.ok(main.innerHTML.includes((projection/100).toFixed(2)))
  click({profile:String(after[0].index),pos:'0'})
  assert.match(profile.innerHTML,/‹ Team/)
  click({action:'leave-profile'})
  assert.equal(profile.innerHTML,'')
  assert.match(main.innerHTML,/selected>Week 5/)
  click({action:'queue'})
  assert.match(main.innerHTML,/My claims/)
  click({action:'offer',id:'33'})
  const claimPreview=main.innerHTML.split('class="move-preview"')[1]
  assert.match(claimPreview,/Philadelphia → Rainfall 1/)
  click({action:'drop',id:String(after[0].index)})
  click({action:'process'})
  click({page:'Team'})
  assert.equal(lineup(0,5)[0].index,33)
  assert.ok(claimPreview.includes('W5 projection '+(total(0,5,'projected')/100).toFixed(2)))
  assert.match(main.innerHTML,/data-profile="33"/)
  assert.deepEqual(lineup(0,4),played)
  assert.deepEqual(standings(),history)
})

test('split snow swaps enforce eligibility in both directions',()=>{
  try{
    configure('snowSlots','split')
    const {click,dialog}=team()
    click({week:'1'})
    const before=lineup(0,5)
    click({swap:'2'})
    assert.match(dialog.innerHTML,/data-with="3" disabled/)
    click({swap:'2',with:'3'})
    assert.deepEqual(lineup(0,5),before)
  }finally{configure('reset')}
})

test('acquisitions respect snow eligibility and recheck claims after rule changes',()=>{
  const {main,click}=team()
  const before=lineup(0,5)
  const drop=String(before[2].index)
  try{
    configure('snowSlots','split')
    click({page:'Cities'})
    click({action:'offer',id:'65'})
    assert.ok(main.innerHTML.includes('data-id="'+drop+'" disabled'))
    click({action:'drop',id:drop})
    assert.deepEqual(lineup(0,5).map(p=>p.index),before.map(p=>p.index))
    click({action:'close'})
    configure('snowSlots','single')
    click({action:'offer',id:'39'})
    click({action:'drop',id:drop})
    assert.match(main.innerHTML,/Claim queued/)
    configure('snowSlots','split')
    click({action:'process'})
    assert.match(main.innerHTML,/Ineligible after lineup changes/)
    assert.equal(lineup(0,5)[2].index,before[2].index)
  }finally{configure('reset')}
})
