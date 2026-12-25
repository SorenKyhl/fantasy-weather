import test from 'node:test'
import assert from 'node:assert/strict'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {mapCities,total}=await import('../public/demo.js')
const {scaleFor,valueOf,formatValue,placeLabels,WHOLE,pixels,clampView,zoomAt}=await import('../public/map.js')
const {places}=await import('../public/us-map.js')

test('every city has a place on the map and one owner',()=>{
  const cities=mapCities(4)
  assert.equal(cities.length,72)
  for(const {city} of cities) assert.ok(places[city.name]?.every(Number.isFinite),city.name)
  for(let id=0;id<8;id++) assert.equal(cities.filter(c=>c.owner===id).length,8)
  assert.equal(cities.filter(c=>c.owner<0).length,8)
})

test('starter points on the map add up to the matchup score',()=>{
  for(const week of [2,4]) for(const field of ['actual','projected']) for(let id=0;id<8;id++){
    const sum=mapCities(week).filter(c=>c.owner===id&&c.slot!=='Bench').reduce((s,c)=>s+Math.round((c.points[field]??0)*100),0)
    assert.equal(sum,total(id,week,field==='actual'?'score':'projected')??0)
  }
})

test('weather shows for cities that cannot score it, and future weeks have no actuals',()=>{
  const tampa=mapCities(4).find(c=>c.city.name==='Tampa')
  assert.equal(tampa.snow.actual,0)
  const buffalo=mapCities(4)[0]
  assert.equal(buffalo.snow.actual,5.2)
  assert.ok(Math.abs(valueOf(buffalo,'snow','difference')-(5.2-buffalo.snow.projected))<1e-9)
  for(const c of mapCities(5)) for(const k of ['points','rain','snow','temp','swing']){
    assert.equal(c[k].actual,null)
    assert.equal(formatValue(c,k,'difference'),'—')
  }
})

test('projected and actual share a scale, and differences center on zero',()=>{
  const cities=mapCities(4)
  const a=scaleFor(cities,'rain','projected'), b=scaleFor(cities,'rain','actual')
  assert.deepEqual([a.lo,a.hi],[b.lo,b.hi])
  const d=scaleFor(cities,'points','difference')
  assert.equal(d.lo,-d.hi)
  assert.equal(scaleFor(cities,'temp','actual').color(32),scaleFor(cities,'points','difference').color(0))
})

test('labels never overlap each other or leave the map',()=>{
  const dots=Array.from({length:40},(_,i)=>({x:(i*37)%200,y:(i*53)%150,text:'12.34'}))
  const labels=placeLabels(dots,{r:5,size:10,width:200,height:150})
  assert.ok(labels.length>0&&labels.length<40)
  const boxes=labels.map(l=>{const w=5*10*.58+2,x=l.anchor==='start'?l.x:l.anchor==='end'?l.x-w:l.x-w/2;return [x,l.y-8.6,x+w,l.y+1.4]})
  boxes.forEach((a,i)=>boxes.slice(i+1).forEach(b=>assert.ok(!(a[0]<b[2]-1e-6&&a[2]>b[0]+1e-6&&a[1]<b[3]-1e-6&&a[3]>b[1]+1e-6))))
})

test('zooming keeps the point under the finger still and panning stays on the map',()=>{
  const size={W:360,H:288}, at=(v,px,py)=>[v.x+(px-180)/pixels(v,size),v.y+(py-144)/pixels(v,size)]
  const near=zoomAt(WHOLE,size,180,144,3), closer=zoomAt(near,size,250,90,1.5)
  at(near,250,90).forEach((n,i)=>assert.ok(Math.abs(n-at(closer,250,90)[i])<1e-9))
  assert.deepEqual(zoomAt(closer,size,20,20,.01),WHOLE)
  assert.deepEqual(clampView({x:-900,y:900,z:1},size),WHOLE)
  const corner=clampView({x:-900,y:900,z:4},size)
  assert.ok(at(corner,0,0)[0]>-40&&at(corner,360,288)[1]<650)
  assert.ok(zoomAt(WHOLE,size,0,0,1e6).z<=10)
})

test('temperature deviation compares magnitudes even on colder days',()=>{
  const entry={swing:{projected:12,actual:.8,signed:-.8}}
  const show=mode=>formatValue(entry,'swing',mode,true)
  assert.deepEqual(['projected','actual','difference'].map(show),['12.0°','0.8°','−11.2°'])
})
