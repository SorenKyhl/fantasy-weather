// A manager's private draft queue. It lives in this browser, next to the seat it
// belongs to, and is never sent to the server. It only suggests: every pick is
// still an ordinary draft action that the manager selects and the server checks.
export const queueKey=(room,seat)=>`fantasy-weather:draft-queue:v1:${room}:${seat}`

// `game` returns the room as last synced.
export function draftQueue({win,doc,game,warn}){
  let cities=[], blocked=false
  const memory=new Map() // Without storage, queues still work for this visit.
  const key=()=>queueKey(game().id,game().me)
  function stored(){
    if(blocked) return memory.get(key())??[]
    try{
      const list=JSON.parse(win.localStorage.getItem(key()))
      return Array.isArray(list)?list:[]
    }catch{return []}
  }
  function load(){
    const g=game()
    if(!(g?.me>=0)) return cities=[]
    const open=new Set(g.cities.map(c=>c.name))
    for(const p of g.picks) open.delete(p.city)
    return cities=[...new Set(stored())].filter(name=>open.has(name))
  }
  function save(){
    memory.set(key(),cities)
    try{win.localStorage.setItem(key(),JSON.stringify(cities))}catch{
      if(!blocked) warn?.('Queue changes could not be saved. Keep this tab open.')
      blocked=true
    }
  }
  // Drops cities that were picked. Returns a message when rivals took any of them.
  function prune(){
    const g=game()
    if(!(g?.me>=0)) {cities=[];return ''}
    const before=stored()
    load()
    if(before.length!==cities.length) save()
    const lost=g.picks.filter(p=>p.team!==g.me && before.includes(p.city))
    if(!lost.length) return ''
    return lost.length===1?`${lost[0].city} was drafted by ${g.teams[lost[0].team]} and left your queue.`
      :`${lost.map(p=>p.city).join(', ')} were drafted and left your queue.`
  }

  const label=()=>'Queue'+(cities.length?' '+cities.length:'')
  function body(){
    const g=game(), last=cities.length-1
    return `<h3 tabindex="-1">My queue<small>${cities.length} ${cities.length===1?'CITY':'CITIES'}</small></h3>
      ${cities.length?`<ol class="queue-list" role="list">${cities.map((name,i)=>{
        const {state,region}=g.cities.find(c=>c.name===name)
        const button=(type,text,aria,off)=>`<button class="queue-tool" data-queue="${type}" data-city="${name}" aria-label="${aria}" ${off?'disabled':''}>${text}</button>`
        return `<li><span class="queue-rank">${i+1}</span><b>${name}<small>${state} · ${region}</small></b><div>
          ${button('up','↑',`Move ${name} up`,i===0)}${button('down','↓',`Move ${name} down`,i===last)}${button('remove','✕',`Remove ${name} from queue`)}
          <button data-city="${name}" aria-label="Draft ${name}" ${g.turn===g.me?'':'disabled'}>Draft</button></div></li>`
      }).join('')}</ol>`:'<p>Select + Queue beside a city to line up your next picks.</p>'}
      <p class="queue-note">Private to this seat in this browser. Select Draft on your turn to make a pick.</p>`
  }
  const panel=()=>`<section id="queue" aria-label="My draft queue">${body()}</section>`
  // The add/remove control for a city in the pool.
  function toggle(name){
    if(game().complete) return '<i></i>' // Keeps the row's columns in place.
    const queued=cities.includes(name)
    return `<button class="queue-tool" data-queue="toggle" data-city="${name}" aria-label="Queue ${name}" aria-pressed="${queued}">${queued?'✓ Queued':'+ Queue'}</button>`
  }

  // Update in place so the pool keeps its scroll position and filters.
  function refresh(){
    const root=doc?.querySelector('#queue')
    if(!root) return
    root.innerHTML=body()
    const tab=doc.querySelector('[data-tab=Queue]')
    if(tab) tab.textContent=label()
    for(const button of doc.querySelectorAll('[data-queue=toggle]')){
      const queued=cities.includes(button.dataset.city)
      button.setAttribute('aria-pressed',queued)
      button.textContent=queued?'✓ Queued':'+ Queue'
    }
  }
  function focus(inQueue,...choices){
    const buttons=[...doc.querySelectorAll((inQueue?'#queue':'#rows')+' button')].filter(b=>!b.disabled)
    const target=choices.map(([type,city])=>buttons.find(b=>b.dataset.queue===type && b.dataset.city===city)).find(Boolean)
    ;(target??(inQueue?doc.querySelector('#queue h3'):null)??doc.querySelector('.tabs .selected'))?.focus()
  }
  function act(type,name){
    const g=game()
    if(!(g?.me>=0) || g.complete) return
    load() // Another tab may have changed the order.
    const at=cities.indexOf(name)
    let message
    if(type==='toggle' && at<0){
      if(!g.cities.some(c=>c.name===name) || g.picks.some(p=>p.city===name)) return
      cities.push(name)
      message=`${name} added to your queue at ${cities.length}`
    }else if((type==='toggle' || type==='remove') && at>=0){
      cities.splice(at,1)
      message=`${name} removed from your queue`
    }else if((type==='up' || type==='down') && at>=0){
      const to=at+(type==='up'?-1:1)
      if(to>=0 && to<cities.length){
        cities.splice(at,1)
        cities.splice(to,0,name)
        message=`${name} moved to ${to+1} of ${cities.length}`
      }
    }
    if(message) save()
    if(!doc) return
    refresh()
    if(type!=='toggle') focus(true,[type,name],[type==='up'?'down':'up',name],['remove',cities[Math.min(at,cities.length-1)]])
    const status=doc.querySelector('#queue-status')
    if(status && message) status.textContent=message
  }
  // Call before the page is redrawn; the result puts keyboard focus back afterwards.
  function hold(){
    const active=doc?.activeElement, inQueue=!!active?.closest?.('#queue')
    if(active?.dataset?.tab) return ()=>doc.querySelector('.tabs .selected')?.focus({preventScroll:true})
    if(!inQueue && !active?.closest?.('#rows')) return ()=>{}
    const {queue,city}=active.dataset
    return ()=>focus(inQueue,[queue,city])
  }
  win?.addEventListener('storage',e=>{
    if(!(game()?.me>=0) || (e.key!==null && e.key!==key())) return
    const restore=hold()
    load()
    refresh()
    restore()
  })
  return {list:()=>[...cities],prune,act,panel,toggle,label,hold}
}
