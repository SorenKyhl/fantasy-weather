// Map tab: every city on a US map, with the week's points or weather laid over it.
// Scales and label placement are pure functions so tests can check them.
import {land,places} from './us-map.js'
import {esc,initials} from './identity.js'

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
  swing:{label:'Temp deviation',unit:'°F',mark:'°',digits:[0,1],floor:5,ramp:ORANGES,shade:true,about:'Distance from the city\'s normal in either direction, which is what the temperature slots score.'},
  temp:{label:'Temperature',unit:'°F',mark:'°',digits:[0,1],floor:10,center:32,shade:true,about:'Average temperature for the week.'}
}
const MODES={projected:'Projected',actual:'Actual',difference:'Difference'}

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
  if(!detail&&!mark&&mode!=='difference'&&v===0) return '0'
  const text=mode==='difference'?signed(v,places):plain(v,places)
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

// The view is the map point at the middle of the frame and a zoom, where 1 fits the whole US.
const LEFT=0, TOP=5, WIDE=975, TALL=600, MAX_ZOOM=10
export const WHOLE={x:LEFT+WIDE/2,y:TOP+TALL/2,z:1}
export const pixels=(view,{W,H})=>Math.min(W/WIDE,H/TALL)*view.z
// Keep the map in the frame. Zoomed in, a little slack lets coastal cities clear the edges.
export function clampView(view,size){
  const z=Math.max(1,Math.min(MAX_ZOOM,view.z)), k=pixels({z},size), extra=40*Math.min(1,z-1)
  const hold=(at,middle,extent,room)=>{
    const slack=Math.max(0,(extent*k-room)/2+extra)/k
    return Math.max(middle-slack,Math.min(middle+slack,at))
  }
  return {x:hold(view.x,WHOLE.x,WIDE,size.W),y:hold(view.y,WHOLE.y,TALL,size.H),z}
}
// Zoom while the map point under (px, py) stays put.
export function zoomAt(view,size,px,py,factor){
  const z=Math.max(1,Math.min(MAX_ZOOM,view.z*factor)), by=1/pixels(view,size)-1/pixels({z},size)
  return clampView({x:view.x+(px-size.W/2)*by,y:view.y+(py-size.H/2)*by,z},size)
}

const landOf=state=>state==='AK'||state==='HI'?state:'main'

export function weatherMap({teams,colors,cities,status}){
  const state={layer:'teams',mode:'actual',view:WHOLE,focus:new Set(),city:null}
  let root=null, week=1, entries=[], dots=[], observer=null, width=0, height=0, size=null, shapes=null, shades={}, moving=0, painting=0
  const info=()=>status(week)
  const mode=()=>info().upcoming?'projected':state.mode
  const tag=owner=>owner<0?'':esc(initials(teams[owner]))
  const color=owner=>owner<0?'#9caec7':colors[owner]
  // Plain text, for the tooltip. Escape it in HTML.
  const teamName=e=>e.owner<0?'Free agent':teams[e.owner]+' · '+e.slot
  const shown=e=>!state.focus.size||state.focus.has(e.owner)
  const button=(kind,value,label,pressed)=>`<button data-${kind}="${value}" aria-pressed="${pressed}">${label}</button>`

  const picker=(name,label,options)=>`<select name="${name}" aria-label="${label}">${options}</select>`
  function bar(){
    return `<div class="map-bar">${legend()}
      ${picker('layer','Metric',Object.entries(LAYERS).map(([k,l])=>`<option value="${k}" ${state.layer===k?'selected':''}>${l.label}</option>`).join(''))}
      ${picker('mode','Show',Object.entries(MODES).map(([k,l])=>`<option value="${k}" ${mode()===k?'selected':''} ${k!=='projected'&&info().upcoming?'disabled':''}>${l}</option>`).join(''))}
      <div>${[['out','−','Zoom out'],['in','+','Zoom in']].map(([k,sign,label])=>`<button data-step="${k}" aria-label="${label}">${sign}</button>`).join('')}</div></div>
      <button class="map-reset" data-step="reset" hidden>Whole US</button>`
  }
  function chips(){
    const total=id=>{
      const own=entries.filter(e=>e.owner===id&&e.slot!=='Bench').map(e=>valueOf(e,'points',mode())).filter(v=>v!=null)
      if(!own.length) return '—'
      const sum=own.reduce((a,b)=>a+b,0)
      return mode()==='difference'?signed(sum,1):plain(sum,1)
    }
    return `<div class="map-teams" role="group" aria-label="Highlight teams">${teams.map((name,id)=>button('team',id,`<i style="--c:${color(id)}">${tag(id)}</i><span>${esc(name)}</span><b>${total(id)}</b>`,state.focus.has(id))).join('')}${button('team',-1,`<i style="--c:${color(-1)}"></i>Free agents`,state.focus.has(-1))}</div>`
  }
  function caption(){
    const L=LAYERS[state.layer]
    const notes=[]
    if(state.layer==='teams') notes.push('Each dot is a city, marked with its team\'s color and first two letters. Pick teams above to highlight them, or a metric on the map to see the week\'s numbers. Pinch, double-tap or use + and − to zoom, then drag to move around. With a mouse wheel, hold Ctrl or ⌘ to zoom.')
    else{
      notes.push(L.about)
      if(mode()==='projected') notes.push('Projections average the same week in every earlier year on record.')
      if(mode()==='difference') notes.push('Difference is actual minus projected.')
      if(info().live&&mode()!=='projected') notes.push(mode()==='difference'?'This week is still being played, so it compares the days so far with a full week\'s projection.':'This week is still being played, so it covers only the days so far.')
      if(L.center!=null&&mode()!=='difference') notes.push('Gray is freezing, 32°.')
      if(L.shade) notes.push('Shading between cities is an estimate and fades where no city is near.')
    }
    return `<p>${notes.join(' ')}</p>`
  }
  function legend(){
    if(state.layer==='teams') return ''
    const L=LAYERS[state.layer], s=scaleFor(entries,state.layer,mode()), diff=mode()==='difference'
    const end=v=>(diff?signed(v,L.digits[0]):plain(v,L.digits[0]))+(L.mark??'')
    const words=diff?(L.center!=null?['Colder','Warmer']:['Below projection','Above projection']):['','']
    return `<div class="key"><b>${L.unit}</b><span><small>${words[0]}</small>${end(s.lo)}${s.under?' or less':''}<i style="background:linear-gradient(90deg,${s.stops})"></i>${end(s.hi)}${s.over?' or more':''}<small>${words[1]}</small></span><span><i class="nodata"></i>No data</span></div>`
  }

  // Reserve space below the map unless landscape controls fit beside it.
  function measure(){
    const box=root.querySelector('.map-canvas'), W=Math.max(260,Math.floor(box.clientWidth)), small=W<600
    const dock=root.closest('main')?.querySelector('.league-nav')
    const reserved=dock && getComputedStyle(dock).display==='grid'?dock.offsetHeight:0
    const screen=document.documentElement.clientHeight-reserved, room=screen-box.getBoundingClientRect().top-scrollY-10
    const bar=root.querySelector('.map-bar')
    const short={swing:'Deviation',temp:'Temp',projected:'Proj.',difference:'Diff.'}
    for(const option of bar.querySelectorAll('option')){
      const label=MODES[option.value]??LAYERS[option.value].label
      option.textContent=W<450?short[option.value]??label:label
      option.setAttribute('aria-label',label)
    }
    const strip=getComputedStyle(bar).getPropertyValue('--side-controls')?0:bar.offsetHeight+8
    // Phones get a frame taller than the map to explore, but never one that leaves no page to scroll by.
    const minimum=strip+Math.min(150,screen*.25)
    const full=Math.round(Math.max(minimum,Math.min(room,small?screen*.78:W*TALL/WIDE+strip)))
    size={W,H:full-strip,small,full}
    const canvas=root.querySelector('canvas'), svg=root.querySelector('.map-canvas svg'), ratio=devicePixelRatio||1
    canvas.width=W*ratio;canvas.height=size.full*ratio
    canvas.style.height=svg.style.height=size.full+'px'
    svg.setAttribute('viewBox',`0 0 ${W} ${size.full}`)
  }
  // The slow part of an overlay, done once per layer rather than on every frame of a drag.
  function shade(){
    shades={}
    if(!LAYERS[state.layer].shade) return
    const scale=scaleFor(entries,state.layer,mode())
    for(const name of Object.keys(land)){
      const near=entries.filter(e=>landOf(e.city.state)===name).map(e=>[...places[e.city.name],valueOf(e,state.layer,mode())]).filter(p=>p[2]!=null)
      if(near.length) shades[name]=shading(near,scale)
    }
  }
  function paint(k,tx,ty){
    const canvas=root.querySelector('canvas'), ratio=canvas.width/size.W, ctx=canvas.getContext('2d')
    shapes??=Object.entries(land).map(([name,path])=>[name,new Path2D(path)])
    ctx.setTransform(1,0,0,1,0,0)
    ctx.clearRect(0,0,canvas.width,canvas.height)
    ctx.setTransform(k*ratio,0,0,k*ratio,tx*ratio,ty*ratio)
    ctx.fillStyle='#22314a'
    ctx.strokeStyle='#4a5d7d'
    ctx.lineWidth=.8/k
    ctx.lineJoin='round'
    for(const [name,shape] of shapes){
      ctx.fill(shape)
      if(!shades[name]) continue
      ctx.save();ctx.clip(shape);ctx.drawImage(shades[name],0,0,975,610);ctx.restore()
    }
    for(const [,shape] of shapes) ctx.stroke(shape)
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
  // Build the dots once. Moving the map only repositions them, so a finger never loses the dot it started on.
  function build(){
    const plainMap=state.layer==='teams', scale=plainMap?null:scaleFor(entries,state.layer,mode())
    dots=entries.map(e=>({e,v:plainMap?null:valueOf(e,state.layer,mode())}))
    // Highlighted teams first, then the biggest numbers, get first claim on label space.
    dots.sort((a,b)=>shown(b.e)-shown(a.e)||Math.abs(b.v??0)-Math.abs(a.v??0))
    // Draw the most important dots last so they sit on top.
    root.querySelector('.map-canvas svg').innerHTML=[...dots].reverse().map(({e,v})=>{
      const fill=plainMap?(e.owner<0?'#22314a':color(e.owner)):v==null?'#172338':scale.color(v)
      return `<g data-dot="${e.index}" class="${shown(e)?'':'faded'}${state.city===e.index?' chosen-city':''}" tabindex="${shown(e)?0:-1}" role="button" aria-label="${esc(describe(e).join(', '))}">
        <circle class="edge"/><circle fill="${fill}" stroke="${color(e.owner)}" stroke-width="${size.small?2:2.5}" ${v==null&&!plainMap?'stroke-dasharray="2 2"':''}/>
        ${plainMap?`<text class="initials" y="3">${tag(e.owner)}</text>`:''}</g>`
    }).join('')+'<g class="labels"></g>'
    for(const d of dots) d.g=root.querySelector(`[data-dot="${d.e.index}"]`)
  }
  function draw(){
    cancelAnimationFrame(painting)
    painting=0
    state.view=clampView(state.view,size)
    const {view}=state, k=pixels(view,size), tx=size.W/2-view.x*k, ty=size.H/2-view.y*k
    const r=size.small?Math.min(9,5+(view.z-1)*2.5):9, plainMap=state.layer==='teams', named=view.z>=1.6
    paint(k,tx,ty)
    for(const d of dots){
      const [x,y]=places[d.e.city.name]
      d.x=x*k+tx;d.y=y*k+ty
      d.g.setAttribute('transform',`translate(${d.x.toFixed(1)} ${d.y.toFixed(1)})`)
      const [edge,dot,initials]=d.g.children
      edge.setAttribute('r',r+2);dot.setAttribute('r',r-.75)
      if(initials) initials.style.display=r>7?'':'none'
      const value=plainMap||d.v==null?'':formatValue(d.e,state.layer,mode())
      d.text=!shown(d.e)?'':plainMap?d.e.city.name:named?d.e.city.name+(value?' '+value:''):value
    }
    const seen=dots.filter(d=>d.x>-r&&d.y>-r&&d.x<size.W+r&&d.y<size.full+r)
    const font=size.small?10:11, labels=placeLabels(seen,{r,size:font,width:size.W,height:size.H})
    root.querySelector('.labels').innerHTML=labels.map(l=>`<text class="dot-label" x="${l.x}" y="${l.y}" style="font-size:${font}px" text-anchor="${l.anchor}">${l.text}</text>`).join('')
    // At full size a finger scrolls the page past the map. Zoomed in, it moves the map.
    const zoomed=view.z>1.001
    root.querySelector('.map-canvas').classList.toggle('zoomed',zoomed)
    root.querySelector('[data-step=out]').disabled=!zoomed
    root.querySelector('[data-step=in]').disabled=view.z>=MAX_ZOOM
    root.querySelector('.map-reset').hidden=!zoomed
  }
  function move(view){
    state.view=clampView(view,size)
    tip(null)
    painting||=requestAnimationFrame(()=>{if(root.isConnected) draw()})
  }
  function stop(){cancelAnimationFrame(moving)}
  function glide(to){
    stop()
    if(matchMedia('(prefers-reduced-motion: reduce)').matches) return move(to)
    const from=state.view, start=performance.now()
    const step=now=>{
      if(!root.isConnected) return
      const t=Math.max(0,Math.min(1,(now-start)/280)), p=1-(1-t)**3
      move({x:from.x+(to.x-from.x)*p,y:from.y+(to.y-from.y)*p,z:from.z*(to.z/from.z)**p})
      if(t<1) moving=requestAnimationFrame(step)
    }
    moving=requestAnimationFrame(step)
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
    box.innerHTML=`<header><i style="--c:${color(e.owner)}">${tag(e.owner)}</i><h3>${e.city.name}, ${e.city.state}<small>${esc(teamName(e))}</small></h3><button data-profile="${e.index}" data-pos="${e.pos}">Open city</button></header>
      <table><tr><th></th>${modes.map(m=>`<th>${MODES[m]}</th>`).join('')}</tr>${Object.entries(LAYERS).slice(1).map(([k,l])=>`<tr><td>${k==='swing'?'Temp deviation (absolute)':l.label}</td>${modes.map(m=>`<td>${formatValue(e,k,m,true)}</td>`).join('')}</tr>`).join('')}</table>`
  }
  function table(){
    const layer=state.layer==='teams'?'points':state.layer, modes=info().upcoming?['projected']:Object.keys(MODES)
    const by=state.layer==='teams'&&!info().upcoming?'actual':mode()
    const list=entries.filter(shown).sort((a,b)=>(valueOf(b,layer,by)??-Infinity)-(valueOf(a,layer,by)??-Infinity)||a.index-b.index)
    return `<details ${root.querySelector('details')?.open?'open':''}><summary>Show ${LAYERS[layer].label.toLowerCase()} as a table</summary><div class="scroll"><table><tr><th>City</th><th>Team</th>${modes.map(m=>`<th>${MODES[m]}</th>`).join('')}</tr>${list.map(e=>`<tr><td><button data-profile="${e.index}" data-pos="${e.pos}">${e.city.name}, ${e.city.state}</button></td><td>${esc(teamName(e))}</td>${modes.map(m=>`<td>${formatValue(e,layer,m,true)}</td>`).join('')}</tr>`).join('')}</table></div></details>`
  }
  function render(){
    const held=root.contains(document.activeElement)?document.activeElement:null
    const kind=['team','dot'].find(k=>held?.dataset[k]!==undefined)
    const again=kind?`[data-${kind}="${held.dataset[kind]}"]`:held?.name?`[name=${held.name}]`:null
    const scrolled=root.querySelector('.map-teams')?.scrollLeft??0
    // Hold the page's height while the map is swapped out, or the browser jumps to the top.
    root.style.minHeight=root.offsetHeight+'px'
    root.innerHTML=`${chips()}<section class="data-card"><div class="map-canvas"><canvas aria-hidden="true"></canvas><svg role="group" aria-label="Map of the United States with ${entries.length} cities"></svg>${bar()}</div>
      <div class="map-notes"><div class="map-detail" hidden></div>${caption()}${table()}</div></section><div class="data-tip" hidden></div>`
    measure()
    shade()
    build()
    draw()
    details()
    root.style.minHeight=''
    root.querySelector('.map-teams').scrollLeft=scrolled
    if(again) root.querySelector(again)?.focus({preventScroll:true})
  }

  // Dots can sit close together, so the nearest one within reach wins.
  const onMap=event=>event.target.closest('.map-canvas')&&!event.target.closest('.map-bar,.map-reset')
  function local(event){
    const box=root.querySelector('.map-canvas svg').getBoundingClientRect()
    return {x:event.clientX-box.left,y:event.clientY-box.top}
  }
  function nearest(event){
    const {x,y}=local(event)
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
    if(state.city!=null) root.querySelector('.map-detail').scrollIntoView({block:'nearest',behavior:'smooth'})
  }

  // One finger or the mouse drags, two fingers pinch.
  function gestures(){
    const held=new Map()
    let start=null, dragged=false, tapped=null, scale=1
    const middle=()=>{
      const [a,b=a]=[...held.values()]
      return {x:(a.x+b.x)/2,y:(a.y+b.y)/2,apart:Math.hypot(a.x-b.x,a.y-b.y)}
    }
    root.addEventListener('pointerdown',event=>{
      if(!held.size) dragged=false
      if(!onMap(event)||event.button||held.size===2) return
      stop()
      held.set(event.pointerId,local(event))
      if(held.size===1) start=local(event)
      else dragged=true
    })
    root.addEventListener('pointermove',event=>{
      if(!held.has(event.pointerId)) return
      if(event.pointerType==='mouse'&&!event.buttons) return held.delete(event.pointerId)
      const at=local(event)
      if(!dragged){
        if(Math.hypot(at.x-start.x,at.y-start.y)<6) return
        dragged=true
        // Keep following a mouse that leaves the map.
        if(event.pointerType==='mouse') root.querySelector('.map-canvas').setPointerCapture(event.pointerId)
      }
      const before=middle()
      held.set(event.pointerId,at)
      const after=middle(), k=pixels(state.view,size)
      if(held.size===1&&state.view.z<=1.001) return
      const view={...state.view,x:state.view.x-(after.x-before.x)/k,y:state.view.y-(after.y-before.y)/k}
      move(before.apart&&after.apart?zoomAt(view,size,after.x,after.y,after.apart/before.apart):view)
    })
    for(const type of ['pointerup','pointercancel']) root.addEventListener(type,event=>held.delete(event.pointerId))
    // Keep the browser from scrolling or zooming the page during a pinch on the map.
    root.addEventListener('touchmove',event=>{if(event.touches.length>1&&event.cancelable&&onMap(event)) event.preventDefault()},{passive:false})
    // Trackpad pinches arrive as Ctrl + wheel. A plain wheel still scrolls the page.
    root.addEventListener('wheel',event=>{
      if(!(event.ctrlKey||event.metaKey)||!onMap(event)) return
      event.preventDefault()
      stop()
      const {x,y}=local(event)
      move(zoomAt(state.view,size,x,y,Math.exp(-Math.max(-25,Math.min(25,event.deltaY))*.01)))
    },{passive:false})
    // Safari on a Mac reports trackpad pinches its own way.
    for(const type of ['gesturestart','gesturechange']) root.addEventListener(type,event=>{
      if(!onMap(event)) return
      event.preventDefault()
      if(type==='gesturestart') scale=1
      if(!held.size&&event.scale){
        const {x,y}=local(event)
        stop()
        move(zoomAt(state.view,size,x,y,event.scale/scale))
      }
      scale=event.scale
    })
    // A press that moved the map is not a tap. Two quick taps zoom in.
    return function tap(event){
      if(dragged) return
      const at=local(event), again=tapped&&event.timeStamp-tapped.time<300&&Math.hypot(at.x-tapped.x,at.y-tapped.y)<30
      if(again){
        // Undo what the first tap did to the selection.
        if(state.city!==tapped.city) select(tapped.city??state.city)
        tapped=null
        glide(zoomAt(state.view,size,at.x,at.y,2))
        return
      }
      tapped={...at,time:event.timeStamp,city:state.city}
      const dot=nearest(event)
      if(dot) select(dot.e.index)
    }
  }
  let tap=null
  function click(event){
    const data=event.target.closest('button')?.dataset
    // City links belong to the page around the map.
    if(data?.profile!==undefined) return
    event.stopPropagation()
    if(!data){
      if(onMap(event)) tap(event)
      return
    }
    if(data.step){
      glide(data.step==='reset'?WHOLE:zoomAt(state.view,size,size.W/2,size.H/2,data.step==='in'?1.8:1/1.8))
      return
    }
    if(data.team!==undefined){
      const id=Number(data.team)
      if(!state.focus.delete(id)) state.focus.add(id)
    }
    render()
  }
  return {mount(el,currentWeek){
    observer?.disconnect()
    stop()
    root=el;week=currentWeek;entries=cities(week)
    root.addEventListener('click',click)
    tap=gestures()
    root.addEventListener('change',event=>{event.stopPropagation();state[event.target.name]=event.target.value;render()})
    root.addEventListener('pointermove',event=>{if(event.pointerType!=='touch') tip(onMap(event)&&!event.buttons?nearest(event):null)})
    root.addEventListener('pointerleave',()=>tip(null))
    root.addEventListener('focusin',event=>{const g=event.target.closest('[data-dot]');
      if(!g?.matches(':focus-visible')) return
      const dot=dots.find(d=>d.e.index===+g.dataset.dot)
      // Tabbing to a city outside the frame brings it into view.
      if(dot.x<0||dot.y<0||dot.x>size.W||dot.y>size.H){
        const [x,y]=places[dot.e.city.name]
        stop();move({...state.view,x,y});draw()
      }
      tip(dot)
    })
    root.addEventListener('focusout',()=>tip(null))
    root.addEventListener('keydown',event=>{
      const g=event.target.closest('[data-dot]')
      if(g&&['Enter',' '].includes(event.key)){event.preventDefault();select(+g.dataset.dot)}
    })
    render()
    width=root.clientWidth
    height=document.documentElement.clientHeight
    observer=new ResizeObserver(()=>{
      if(!root.isConnected){observer.disconnect();return}
      if(root.clientWidth===width && height===document.documentElement.clientHeight) return
      width=root.clientWidth
      height=document.documentElement.clientHeight
      measure()
      build()
      draw()
    })
    observer.observe(root)
    observer.observe(document.documentElement)
  }}
}
