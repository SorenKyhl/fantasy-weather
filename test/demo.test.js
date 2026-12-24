import test from 'node:test'
import assert from 'node:assert/strict'
import {games,lineup,total,standings} from '../public/demo.js'

test('all eight demo teams meet each other exactly once',()=>{
  const pairs=new Set()
  for(let w=1;w<=7;w++){
    assert.equal(new Set(games(w).flat()).size,8)
    for(const pair of games(w)) pairs.add(pair.sort().join('-'))
  }
  assert.equal(pairs.size,28)
})

test('demo records cover completed weeks and totals exclude reserves',()=>{
  const cities=new Set()
  for(const {id,w,l,t,points} of standings()){
    assert.equal(w+l+t,3)
    assert.equal(points,total(id,1)+total(id,2)+total(id,3))
    const roster=lineup(id,4)
    roster.forEach(p=>cities.add(p.city.name))
    for(const field of ['score','projected']){
      assert.equal(total(id,4,field),roster[0][field]+roster[1][field]+roster[2][field])
    }
  }
  assert.equal(cities.size,32)
})

test('city logs agree with matchup points and projections at each position',async()=>{
  const {playerStats}=await import('../public/demo.js')
  for(let id=0;id<8;id++) {
    for(const p of lineup(id,4)){
      const log=playerStats(p.index,p.pos)
      assert.equal(log.proj,p.projected)
      assert.equal(playerStats(p.index,p.pos,4).points,p.score)
      assert.equal(log.points,log.weeks.slice(0,4).reduce((sum,w)=>sum+w.score,0))
    }
  }
})
