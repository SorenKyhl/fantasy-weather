import test from 'node:test'
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'

// Loads the whole league in a fresh process as if it were another day: modules
// read the date once, when first imported.
function season(now,replayWeek){
  const env={...process.env}
  delete env.REPLAY_WEEK
  if(replayWeek) env.REPLAY_WEEK=replayWeek
  const code=`
    Date.now=()=>Date.parse(${JSON.stringify(now)})
    const {games,total,standings,showDemo}=await import('./public/demo.js')
    const {current,dates,inProgress}=await import('./public/scoring/replay.js')
    const pages={}
    for(const page of ['Matchups','Team','Cities','League','Activity','News']){
      const main={}
      showDemo(main,{art:()=>'',icon:()=>'',colors:Array(8).fill('#000')},page)?.()
      pages[page]=main.innerHTML??''
    }
    const weeks=dates.map((date,i)=>{
      const opponent=games(i+1).find(pair=>pair.includes(0))[1]
      return {date,number:i+1,opponent,score:[total(0,i+1),total(opponent,i+1)]}
    })
    console.log(JSON.stringify({current,inProgress,weeks,pages,played:standings().map(t=>t.w+t.l+t.t)}))`
  return JSON.parse(execFileSync(process.execPath,['--input-type=module','-e',code],
    {cwd:new URL('..',import.meta.url),env,maxBuffer:1e8}))
}

test('a week keeps its number, opponent and score as the season goes on',()=>{
  const loads=['2026-12-22T18:00Z','2026-12-29T18:00Z','2027-02-10T18:00Z'].map(now=>season(now))
  assert.deepEqual(loads.map(s=>s.current),[4,5,7])
  const first=loads[0].weeks.slice(0,3)
  assert.deepEqual(first.map(w=>w.date),['2026-11-30','2026-12-07','2026-12-14'])
  assert.ok(first.every(w=>w.score.every(Number.isFinite)))
  for(const load of loads) assert.deepEqual(load.weeks.slice(0,3),first)
})

test('the week turns over on Monday at noon Central',()=>{
  assert.equal(season('2026-12-28T17:59Z').current,4)
  assert.equal(season('2026-12-28T18:00Z').current,5)
})

test('before the season every week is upcoming',()=>{
  const s=season('2026-11-15T18:00Z')
  assert.equal(s.current,0)
  assert.equal(s.inProgress,false)
  assert.deepEqual(s.played,Array(8).fill(0))
  assert.match(s.pages.Matchups,/UPCOMING/)
  assert.match(s.pages.News,/Season starts Nov 30/)
  for(const html of Object.values(s.pages)) assert.doesNotMatch(html,/undefined|NaN|● LIVE/)
})

test('after the last week the season stays on it, final',()=>{
  const s=season('2027-02-10T18:00Z')
  assert.equal(s.current,7)
  assert.equal(s.inProgress,false)
  assert.match(s.pages.Matchups,/value="7" selected/)
  assert.match(s.pages.Matchups,/FINAL/)
  assert.doesNotMatch(s.pages.Team,/Edit Week|data-swap/)
  assert.doesNotMatch(s.pages.News,/Week 8/)
  assert.doesNotMatch(s.pages.Cities,/data-action="offer"/)
  for(const html of Object.values(s.pages)) assert.doesNotMatch(html,/undefined|NaN|● LIVE|Week 8/)
})

test('a replay date inside the season keeps the season numbering',()=>{
  const s=season('2026-12-29T18:00Z','2026-12-16')
  assert.equal(s.current,3)
  assert.equal(s.weeks[2].date,'2026-12-14')
})

test('a replay date outside the season is shown as week 4',()=>{
  for(const date of ['2022-01-24','2027-03-01']){
    const s=season('2026-12-22T18:00Z',date)
    assert.equal(s.current,4)
    assert.equal(s.weeks[3].date,date)
  }
})
