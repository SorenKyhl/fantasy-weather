// Map tab: every city on a US map, with the week's points or weather laid over it.
// Scales and label placement are pure functions so tests can check them.
import {land,places} from './us-map.js'

const BLUES=['#1b2b45','#0f4a96','#2370cd','#519ced','#b6d5f8']
const MINTS=['#1b2f3d','#17584f','#1f8d78','#54efcb','#c9fbef']
const ORANGES=['#322b38','#753a23','#c4561f','#f28a50','#fcd3b8']
const LOW_HIGH=['#f7aaa9','#eb6263','#9c3a3b','#3d4556','#1f5aa8','#338ced','#a5ccf8']
const COLD_WARM=[...LOW_HIGH].reverse()

const signed=(v,digits)=>(+v.toFixed(digits)>0?'+':'')+v.toFixed(digits).replace(/^-(0\.?0*)$/,'$1').replace('-','−')
const plain=(v,digits)=>v.toFixed(digits).replace(/^-(0\.?0*)$/,'$1').replace('-','−')
// digits: [on the map, in tables]. floor: the smallest range a scale may span.
export const LAYERS={
  teams:{label:'Teams'},
  points:{label:'Points',unit:'pts',digits:[1,2],floor:10,ramp:MINTS,about:'Points in the slot each team starts the city. Bench cities and free agents show their flex value.'},
  rain:{label:'Rain',unit:'in',digits:[2,2],floor:.5,ramp:BLUES,shade:true,about:'Total precipitation for the week, including melted snow.'},
  snow:{label:'Snow',unit:'in',digits:[1,1],floor:2,ramp:BLUES,shade:true,about:'Total new snow for the week.'},
  temp:{label:'Temperature',unit:'°F',mark:'°',digits:[0,1],floor:10,center:32,shade:true,about:'Average temperature for the week.'},
  swing:{label:'Temp vs normal',unit:'°F',mark:'°',digits:[0,1],floor:5,ramp:ORANGES,shade:true,about:'Distance from the city\'s normal in either direction, which is what the temperature slots score.'}
}
const MODES={projected:'Projected',actual:'Actual',difference:'Difference'}
// Boxes on the 975 x 610 map: x, y, width, height.
const ZOOMS={us:['Whole US',0,5,975,600],northeast:['Northeast',690,30,265,285],lakes:['Great Lakes',525,95,315,225],south:['South',590,280,265,315],
  plains:['Plains',425,90,205,445],west:['West',10,25,375,450],islands:['Alaska & Hawaii',60,480,250,110]}

export function valueOf(entry,layer,mode){
  const r=entry[layer]
  if(!r) return null
  if(mode!=='difference') return r[mode]??null
  return r.actual==null||r.projected==null?null:r.actual-r.projected
}
export function formatValue(entry,layer,mode,detail=false){
  const v=valueOf(entry,layer,mode)
  if(v==null) return '—'
  const {digits,mark='',unit}=LAYERS[layer], places=digits[+detail]
  // Observed swings keep their direction: warmer or colder than normal.
  const direction=layer==='swing'&&mode==='actual'?entry.swing.signed:null
  if(!detail&&!mark&&mode!=='difference'&&v===0) return '0'
  const text=direction!=null?signed(direction,places):mode==='difference'?signed(v,places):plain(v,places)
  return text+(mark||(detail?' '+unit:''))
}

const rgb=hex=>[1,3,5].map(i=>parseInt(hex.slice(i,i+2),16))
// A color scale for one layer. Projected and actual share a scale so they can be compared.
// The top few percent share the end color, so one extreme city doesn't flatten the rest.
export function scaleFor(entries,layer,mode){
  const L=LAYERS[layer], diverging=mode==='difference'||L.center!=null
  const center=mode==='difference'?0:L.center??0
  const values=entries.flatMap(e=>(mode==='difference'?[mode]:['projected','actual']).map(m=>valueOf(e,layer,m))).filter(v=>v!=null)
  const sizes=values.map(v=>diverging?Math.abs(v-center):v).sort((a,b)=>a-b)
  const range=Math.max(L.floor,sizes[Math.floor((sizes.length-1)*.97)]??0)
  const lo=diverging?center-range:0, hi=center+range
  const stops=!diverging?L.ramp:L.mark&&layer==='temp'?COLD_WARM:LOW_HIGH
  const parts=stops.map(rgb)
  const mix=v=>{
    const at=Math.max(0,Math.min(1,(v-lo)/(hi-lo)))*(parts.length-1), i=Math.min(parts.length-2,Math.floor(at))
    return parts[i].map((c,k)=>Math.round(c+(parts[i+1][k]-c)*(at-i)))
  }
  return {lo,hi,center,diverging,stops,mix,color:v=>`rgb(${mix(v)})`,
    over:values.some(v=>v>hi),under:diverging&&values.some(v=>v<lo)}
}

// Try each side of a dot in turn and drop labels that would cover something.
export function placeLabels(dots,{r,size,width,height}){
  const taken=dots.map(d=>[d.x-r,d.y-r,d.x+r,d.y+r]), out=[]
  for(const d of dots){
    if(!d.text) continue
    const w=d.text.length*size*.58+2, gap=r+3
    const spots=[[d.x+gap,d.y,'start'],[d.x-gap,d.y,'end'],[d.x,d.y-gap-size/2,'middle'],[d.x,d.y+gap+size/2,'middle']]
    for(const [x,y,anchor] of spots){
      const left=anchor==='start'?x:anchor==='end'?x-w:x-w/2
      const box=[left,y-size/2,left+w,y+size/2]
      if(box[0]<0||box[1]<0||box[2]>width||box[3]>height) continue
      if(taken.some(t=>box[0]<t[2]&&box[2]>t[0]&&box[1]<t[3]&&box[3]>t[1])) continue
      taken.push(box);out.push({...d,x,y:y+size*.36,anchor});break
    }
  }
  return out
}

const landOf=state=>state==='AK'||state==='HI'?state:'main'

export function weatherMap({teams,colors,cities,status}){
  const state={layer:'teams',mode:'actual',zoom:'us',focus:new Set(),city:null}
  let root=null, week=1, entries=[], dots=[], observer=null, width=0
  const info=()=>status(week)
  const mode=()=>info().upcoming?'projected':state.mode
  const tag=owner=>owner<0?'':teams[owner].slice(0,2)
  const color=owner=>owner<0?'#9caec7':colors[owner]
  const teamName=e=>e.owner<0?'Free agent':teams[e.owner]+' · '+e.slot
  const shown=e=>!state.focus.size||state.focus.has(e.owner)
  const button=(kind,value,label,pressed,attrs='')=>`<button data-${kind}="${value}" aria-pressed="${pressed}" ${attrs}>${label}</button>`

  function controls(){
    return `<div class="map-controls">
      <div class="segments" role="group" aria-label="Overlay">${Object.entries(LAYERS).map(([k,l])=>button('layer',k,l.label,state.layer===k)).join('')}</div>
      ${state.layer==='teams'?'':`<div class="segments" role="group" aria-label="Show">${Object.entries(MODES).map(([k,l])=>button('mode',k,l,mode()===k,k!=='projected'&&info().upcoming?'disabled':'')).join('')}</div>`}
      <select name="zoom" aria-label="Zoom">${Object.entries(ZOOMS).map(([k,[l]])=>`<option value="${k}" ${state.zoom===k?'selected':''}>${l}</option>`).join('')}</select></div>`
  }
  function chips(){
    const total=id=>{
      const own=entries.filter(e=>e.owner===id&&e.slot!=='Bench').map(e=>valueOf(e,'points',mode())).filter(v=>v!=null)
      if(!own.length) return '—'
      const sum=own.reduce((a,b)=>a+b,0)
      return mode()==='difference'?signed(sum,1):plain(sum,1)
    }
    return `<div class="map-teams" role="group" aria-label="Highlight teams">${teams.map((name,id)=>button('team',id,`<i style="--c:${color(id)}">${tag(id)}</i>${name}<b>${total(id)}</b>`,state.focus.has(id))).join('')}${button('team',-1,`<i style="--c:${color(-1)}"></i>Free agents`,state.focus.has(-1))}</div>`
  }
  function caption(){
    const L=LAYERS[state.layer]
    const notes=[]
    if(state.layer==='teams') notes.push('Each dot is a city, marked with its team\'s color and first two letters. Pick teams above to highlight them, or an overlay to see the week\'s numbers.')
    else{
      notes.push(L.about)
      if(mode()==='projected') notes.push('Projections average the same week in the three prior years.')
      if(mode()==='difference') notes.push('Difference is actual minus projected.')
      if(info().live&&mode()!=='projected') notes.push(mode()==='difference'?'This week is still being played, so it compares the days so far with a full week\'s projection.':'This week is still being played, so it covers only the days so far.')
      if(L.shade) notes.push('Shading between cities is an estimate and fades where no city is near.')
    }
    return `<p>${notes.join(' ')}</p>`
  }
  function legend(){
    if(state.layer==='teams') return ''
    const L=LAYERS[state.layer], s=scaleFor(entries,state.layer,mode()), diff=mode()==='difference'
    const end=v=>(diff?signed(v,L.digits[0]):plain(v,L.digits[0]))+(L.mark??'')
    const words=diff?(state.layer==='temp'?['Colder','Warmer']:['Below projection','Above projection']):['','']
    return `<div class="key"><b>${diff?L.label+' difference':MODES[mode()]+' '+L.label.toLowerCase()} (${L.unit})</b><span>${words[0]} ${end(s.lo)}${s.under?' or less':''}<i style="background:linear-gradient(90deg,${s.stops})"></i>${end(s.hi)}${s.over?' or more':''} ${words[1]}</span>${s.diverging&&!diff?'<span>Gray = freezing (32°)</span>':''}<span><i class="nodata"></i>No data</span></div>`
  }

  // Fit the chosen box to the card, keeping the map's proportions.
  function frame(){
    const W=Math.max(260,Math.floor(root.querySelector('.map-canvas').clientWidth))
    const [,x,y,w,h]=ZOOMS[state.zoom]
    const H=Math.round(Math.min(W*h/w,W<600?440:640)), k=Math.min(W/w,H/h)
    return {W,H,k,tx:(W-w*k)/2-x*k,ty:(H-h*k)/2-y*k}
  }
  function paint(f){
    const canvas=root.querySelector('canvas'), ratio=window.devicePixelRatio||1
    canvas.width=f.W*ratio;canvas.height=f.H*ratio
    canvas.style.height=f.H+'px'
    const ctx=canvas.getContext('2d')
    ctx.setTransform(f.k*ratio,0,0,f.k*ratio,f.tx*ratio,f.ty*ratio)
    const L=LAYERS[state.layer], scale=L.shade&&scaleFor(entries,state.layer,mode())
    for(const [name,path] of Object.entries(land)){
      const shape=new Path2D(path)
      ctx.fillStyle='#22314a'
      ctx.fill(shape)
      if(!scale) continue
      const near=entries.filter(e=>landOf(e.city.state)===name).map(e=>[...places[e.city.name],valueOf(e,state.layer,mode())]).filter(p=>p[2]!=null)
      if(!near.length) continue
      ctx.save();ctx.clip(shape);ctx.drawImage(shading(near,scale),0,0,975,610);ctx.restore()
    }
    ctx.strokeStyle='#4a5d7d'
    ctx.lineWidth=.8/f.k
    ctx.lineJoin='round'
    for(const path of Object.values(land)) ctx.stroke(new Path2D(path))
  }
  // Inverse-distance blend of the cities on one landmass, five map units per pixel.
  function shading(near,scale){
    const tile=document.createElement('canvas')
    tile.width=195;tile.height=122
    const ctx=tile.getContext('2d'), image=ctx.createImageData(195,122)
    for(let j=0;j<122;j++) for(let i=0;i<195;i++){
      let sum=0, weights=0, closest=Infinity
      for(const [x,y,v] of near){
        const d=(x-i*5-2.5)**2+(y-j*5-2.5)**2+1, weight=d**-1.5
        sum+=v*weight;weights+=weight;closest=Math.min(closest,d)
      }
      const alpha=Math.max(0,Math.min(1,1.3-Math.sqrt(closest)/150))
      image.data.set([...scale.mix(sum/weights),alpha*165],(j*195+i)*4)
    }
    ctx.putImageData(image,0,0)
    return tile
  }
  function draw(){
    const f=frame(), small=f.W<600, r=small&&state.zoom==='us'?5:small?8:9
    const plainMap=state.layer==='teams', scale=plainMap?null:scaleFor(entries,state.layer,mode())
    paint(f)
    dots=entries.map(e=>{
      const [x,y]=places[e.city.name], v=plainMap?null:valueOf(e,state.layer,mode())
      const value=plainMap||v==null?'':formatValue(e,state.layer,mode())
      return {e,v,x:x*f.k+f.tx,y:y*f.k+f.ty,text:!shown(e)?'':plainMap?e.city.name:state.zoom==='us'?value:e.city.name+(value?' '+value:'')}
    }).filter(d=>d.x>-r&&d.y>-r&&d.x<f.W+r&&d.y<f.H+r)
    // Highlighted teams first, then the biggest numbers, get first claim on label space.
    dots.sort((a,b)=>shown(b.e)-shown(a.e)||Math.abs(b.v??0)-Math.abs(a.v??0))
    const size=small?10:11, labels=placeLabels(dots,{r,size,width:f.W,height:f.H})
    const svg=root.querySelector('.map-canvas svg')
    svg.setAttribute('viewBox',`0 0 ${f.W} ${f.H}`)
    svg.style.height=f.H+'px'
    // Draw the most important dots last so they sit on top.
    svg.innerHTML=[...dots].reverse().map(({e,x,y,v})=>{
      const fill=plainMap?(e.owner<0?'#22314a':color(e.owner)):v==null?'#172338':scale.color(v)
      return `<g data-dot="${e.index}" class="${shown(e)?'':'faded'}${state.city===e.index?' chosen-city':''}" tabindex="${shown(e)?0:-1}" role="button" aria-label="${describe(e).join(', ')}">
        <circle class="edge" cx="${x}" cy="${y}" r="${r+2}"/><circle cx="${x}" cy="${y}" r="${r-.75}" fill="${fill}" stroke="${color(e.owner)}" stroke-width="${small?2:2.5}" ${v==null&&!plainMap?'stroke-dasharray="2 2"':''}/>
        ${plainMap&&r>6?`<text class="initials" x="${x}" y="${y+3}">${tag(e.owner)}</text>`:''}</g>`
    }).join('')+labels.map(l=>`<text class="dot-label" x="${l.x}" y="${l.y}" style="font-size:${size}px" text-anchor="${l.anchor}">${l.text}</text>`).join('')
  }

  function describe(e){
    const layer=state.layer==='teams'?'points':state.layer
    const line=m=>`${MODES[m]} ${formatValue(e,layer,m,true)}`
    return [`${e.city.name}, ${e.city.state}`,teamName(e),...(info().upcoming?[line('projected')]:Object.keys(MODES).map(line))]
  }
  function details(){
    const box=root.querySelector('.map-detail'), e=entries.find(e=>e.index===state.city)
    box.hidden=!e
    if(!e) return
    const modes=info().upcoming?['projected']:Object.keys(MODES)
    box.innerHTML=`<header><i style="--c:${color(e.owner)}">${tag(e.owner)}</i><h3>${e.city.name}, ${e.city.state}<small>${teamName(e)}</small></h3><button data-profile="${e.index}" data-pos="${e.pos}">Open city</button></header>
      <table><tr><th></th>${modes.map(m=>`<th>${MODES[m]}</th>`).join('')}</tr>${Object.entries(LAYERS).slice(1).map(([k,l])=>`<tr><td>${l.label}</td>${modes.map(m=>`<td>${formatValue(e,k,m,true)}</td>`).join('')}</tr>`).join('')}</table>`
  }
  function table(){
    const layer=state.layer==='teams'?'points':state.layer, modes=info().upcoming?['projected']:Object.keys(MODES)
    const by=state.layer==='teams'&&!info().upcoming?'actual':mode()
    const list=entries.filter(shown).sort((a,b)=>(valueOf(b,layer,by)??-Infinity)-(valueOf(a,layer,by)??-Infinity)||a.index-b.index)
    return `<details ${root.querySelector('details')?.open?'open':''}><summary>Show ${LAYERS[layer].label.toLowerCase()} as a table</summary><div class="scroll"><table><tr><th>City</th><th>Team</th>${modes.map(m=>`<th>${MODES[m]}</th>`).join('')}</tr>${list.map(e=>`<tr><td><button data-profile="${e.index}" data-pos="${e.pos}">${e.city.name}, ${e.city.state}</button></td><td>${teamName(e)}</td>${modes.map(m=>`<td>${formatValue(e,layer,m,true)}</td>`).join('')}</tr>`).join('')}</table></div></details>`
  }
  function render(){
    const held=root.contains(document.activeElement)?document.activeElement:null
    const kind=['layer','mode','team','dot'].find(k=>held?.dataset[k]!==undefined)
    const again=kind?`[data-${kind}="${held.dataset[kind]}"]`:held?.name?`[name=${held.name}]`:null
    const scrolled=root.querySelector('.map-teams')?.scrollLeft??0
    root.innerHTML=`${controls()}${chips()}<section class="data-card">${legend()}<div class="map-canvas"><canvas aria-hidden="true"></canvas><svg role="group" aria-label="Map of the United States with ${entries.length} cities"></svg></div>
      <div class="map-detail" hidden></div>${caption()}${table()}</section><div class="data-tip" hidden></div>`
    draw()
    details()
    root.querySelector('.map-teams').scrollLeft=scrolled
    if(again) root.querySelector(again)?.focus({preventScroll:true})
  }

  // Dots can sit close together, so the nearest one within reach wins.
  function nearest(event){
    const box=root.querySelector('.map-canvas svg').getBoundingClientRect()
    const x=event.clientX-box.left, y=event.clientY-box.top
    let best=null, reach=24
    for(const d of dots){
      const distance=Math.hypot(d.x-x,d.y-y)
      if(shown(d.e)&&distance<reach){best=d;reach=distance}
    }
    return best
  }
  function tip(dot){
    const box=root.querySelector('.data-tip')
    root.querySelector('.hover')?.classList.remove('hover')
    box.hidden=!dot
    if(!dot) return
    root.querySelector(`[data-dot="${dot.e.index}"]`).classList.add('hover')
    box.replaceChildren(...describe(dot.e).map((t,i)=>Object.assign(document.createElement(i?'div':'b'),{textContent:t})))
    const map=root.querySelector('.map-canvas svg').getBoundingClientRect()
    const x=map.left+dot.x, y=map.top+dot.y
    box.style.left=Math.max(8,x+box.offsetWidth+24>innerWidth?x-box.offsetWidth-16:x+16)+'px'
    box.style.top=Math.max(8,Math.min(innerHeight-box.offsetHeight-8,y+14))+'px'
  }
  function select(index){
    state.city=state.city===index?null:index
    root.querySelector('.chosen-city')?.classList.remove('chosen-city')
    if(state.city!=null) root.querySelector(`[data-dot="${index}"]`)?.classList.add('chosen-city')
    details()
  }
  function click(event){
    const data=event.target.closest('button')?.dataset
    // City links belong to the page around the map.
    if(data?.profile!==undefined) return
    event.stopPropagation()
    if(!data){
      const dot=event.target.closest('.map-canvas')&&nearest(event)
      if(dot) select(dot.e.index)
      return
    }
    if(data.layer) state.layer=data.layer
    else if(data.mode) state.mode=data.mode
    else if(data.team!==undefined){
      const id=Number(data.team)
      if(!state.focus.delete(id)) state.focus.add(id)
    }
    render()
  }
  return {mount(el,currentWeek){
    observer?.disconnect()
    root=el;week=currentWeek;entries=cities(week)
    root.addEventListener('click',click)
    root.addEventListener('change',event=>{event.stopPropagation();state.zoom=event.target.value;render()})
    root.addEventListener('pointermove',event=>{if(event.pointerType!=='touch') tip(event.target.closest('.map-canvas')?nearest(event):null)})
    root.addEventListener('pointerleave',()=>tip(null))
    root.addEventListener('focusin',event=>{const g=event.target.closest('[data-dot]');if(g?.matches(':focus-visible')) tip(dots.find(d=>d.e.index===+g.dataset.dot))})
    root.addEventListener('focusout',()=>tip(null))
    root.addEventListener('keydown',event=>{
      const g=event.target.closest('[data-dot]')
      if(g&&['Enter',' '].includes(event.key)){event.preventDefault();select(+g.dataset.dot)}
    })
    render()
    width=root.clientWidth
    observer=new ResizeObserver(()=>{if(root.isConnected&&root.clientWidth!==width){width=root.clientWidth;draw()}})
    observer.observe(root)
  }}
}
