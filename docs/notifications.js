import {esc} from './identity.js'

// Notifications for one manager. Items come from the demo league's own results and
// lineups, plus any 'fw:league-event' the page announces while it is open.
//
// Event shape, shared with the activity feed: {id,type,week,teamId,text,href}.
// IDs are stable, e.g. result:<week>:<teamId>, so read state survives reloads.
const kinds={result:'Result',matchup:'Live',lineup:'Lineup',eligibility:'Action needed',
  add:'Free agent',waiver:'Waiver claim',swap:'Lineup change'}

// What the league itself can tell this manager, newest week first.
export function managerEvents({alerts,me,teams,games,total,lineup,labels,eligible,format,current,settled,inProgress,weeks}){
  const events=[]
  const rival=week=>games(week).find(pair=>pair.includes(me)).find(id=>id!==me)
  const add=(type,week,text,href,id=`${type}:${week}:${me}`)=>events.push({id,type,week,teamId:me,text,href})
  const next=current+1
  if(next<=weeks){
    lineup(me,next).slice(0,-1).forEach((p,i)=>{
      const {ok,reason}=eligible(p.city.name,p.key)
      if(!ok) add('eligibility',next,`${p.city.name} can't score at ${labels()[i]}: ${reason}`,'#team',`eligibility:${next}:${me}:${p.index}:${p.key}`)
    })
    // Keep one stable reminder even as the best move changes.
    const report=alerts?.(next)??[]
    const missing=report.find(a=>a.kind==='projection')
    const upgrade=report.find(a=>a.kind==='upgrade')
    const hint=missing ? `${missing.city} has no projection at ${missing.label}`
      : upgrade ? `${upgrade.swap.city} projects ${format(upgrade.swap.gain)} more than ${upgrade.city} at ${upgrade.label}` : null
    add('lineup',next,hint ?? `Set your Week ${next} lineup against ${teams[rival(next)]}`,'#team')
  }
  if(inProgress) add('matchup',current,`Your Week ${current} matchup against ${teams[rival(current)]} is live`,'#demo')
  for(let week=settled;week>0;week--){
    const other=rival(week), mine=total(me,week), theirs=total(other,week)
    if(!Number.isFinite(mine) || !Number.isFinite(theirs)) continue
    const outcome=mine>theirs?'You beat':mine<theirs?'You lost to':'You tied'
    add('result',week,`${outcome} ${teams[other]}, ${format(mine)} to ${format(theirs)}`,'#demo')
  }
  return events
}

// `textFor` gives a received event's current wording, so renaming a team updates it.
// `season` separates read state between replays: week 3 of another season is a different result.
export function notificationCenter({main,win,me,weeks,season,routes,events,textFor=()=>null}){
  const key='fantasy-weather:summit:notifications:v1:'+season+':'+me
  const received=new Map()
  function saved(){
    try{
      const ids=JSON.parse(win.localStorage.getItem(key))
      return Array.isArray(ids)?ids:[]
    }catch{return []}
  }
  let read=new Set(saved())
  function mark(ids){
    // Another tab may have marked others since this one loaded.
    read=new Set([...read,...saved(),...ids])
    try{win.localStorage.setItem(key,JSON.stringify([...read]))}catch{}
  }
  function items(){
    const own=events(), known=new Set(own.map(e=>e.id))
    return [...[...received.values()].reverse().filter(e=>!known.has(e.id)).map(e=>({...e,text:textFor(e.id)??e.text})),...own]
  }
  const unread=(list=items())=>list.filter(e=>!read.has(e.id))
  const label=count=>'Notifications, '+(count?count+' unread':'none unread')

  function body(list,count){
    return `<div class="notice-head"><h2 id="notice-title">Notifications</h2>
        ${count?'<button class="secondary" data-notice="all">Mark all read</button>':''}
        <button class="secondary" autofocus data-close="true" aria-label="Close notifications">✕</button></div>
      <ul role="list">${list.map(e=>{
        const fresh=!read.has(e.id), id=esc(e.id)
        const context=[Object.hasOwn(kinds,e.type)?kinds[e.type]:'Update',e.week&&'Week '+e.week].filter(Boolean).join(' · ')
        return `<li ${fresh?'class="unread"':''}><button data-notice="open" data-id="${id}"><span>${fresh?'<b>New</b> ':''}${context}</span>${esc(e.text)}</button>
          ${fresh?`<button data-notice="read" data-id="${id}" aria-label="Mark read: ${esc(e.text)}">Mark read</button>`:''}</li>`
      }).join('')||'<li>No notifications yet.</li>'}</ul>`
  }
  function html(){
    const list=items(), count=unread(list).length
    return `<div class="notices">
      <button class="notice-bell" data-notice="show" aria-haspopup="dialog" aria-label="${label(count)}">
        <svg aria-hidden="true" width="21" height="21" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 17h14l-2-3V9A5 5 0 0 0 7 9v5zM10 20.5h4"/></svg>
        <span class="notice-count" aria-hidden="true" ${count?'':'hidden'}>${count}</span>
      </button>
      <span class="notice-status" role="status"></span>
      <dialog class="notice-dialog" aria-labelledby="notice-title"><div class="notice-body">${body(list,count)}</div><span class="notice-status" role="status"></span></dialog></div>`
  }
  // Update in place so an open list stays open and keyboard focus isn't lost.
  function refresh(message){
    const root=main.querySelector?.('.notices')
    if(!root) return
    const list=items(), count=unread(list).length, badge=root.querySelector('.notice-count')
    root.querySelector('.notice-bell').setAttribute('aria-label',label(count))
    badge.textContent=count
    badge.hidden=!count
    const dialog=root.querySelector('dialog'), focused=main.ownerDocument.activeElement
    const {notice,id}=dialog.contains(focused)?focused.dataset:{}
    const inside=dialog.contains(focused), top=dialog.scrollTop
    dialog.querySelector('.notice-body').innerHTML=body(list,count)
    dialog.scrollTop=top
    if(inside){
      const buttons=[...dialog.querySelectorAll('button')]
      const target=buttons.find(b=>b.dataset.notice===notice&&b.dataset.id===id&&notice)
        ??buttons.find(b=>id&&b.dataset.id===id)??dialog.querySelector('[data-close]')
      target.focus({preventScroll:true})
    }
    // While the list is open, screen readers only hear what is inside it.
    if(message) (dialog.open?dialog:root).querySelector('.notice-status').textContent=message
  }
  // Handles a click in the list. Returns {page,week} when it should open a page.
  function act({notice,id}){
    if(notice==='show'){
      refresh()
      main.querySelector('.notice-dialog').showModal()
    }else if(notice==='all'){
      mark(unread().map(e=>e.id))
      refresh('All notifications read')
    }else{
      const event=items().find(e=>e.id===id)
      if(!event) return
      mark([id])
      if(notice==='read') return refresh('Marked read. '+unread().length+' unread.')
      main.querySelector?.('.notice-dialog')?.close()
      // Only this app's own pages: an unknown link opens the manager's team.
      const hash=String(event.href).split('?')[0]
      return {page:Object.hasOwn(routes,hash)?routes[hash]:'Team',week:event.week}
    }
  }
  function receive({detail:e}){
    if(!e || typeof e.id!=='string' || !e.id.trim() || typeof e.text!=='string' || !e.text.trim() || typeof e.type!=='string' || e.teamId!==me) return
    const week=Number.isInteger(e.week)&&e.week>=1&&e.week<=weeks?e.week:null
    const isNew=!items().some(item=>item.id===e.id)
    received.set(e.id,{...e,week,href:typeof e.href==='string'?e.href:'#team'})
    // The click that caused the event may still redraw the page; announce after it.
    queueMicrotask(()=>refresh(isNew&&!read.has(e.id)?'New notification: '+e.text:''))
  }
  function sync(e){
    if(e.key!==null && e.key!==key) return
    read=new Set(saved())
    refresh()
  }
  win?.addEventListener('fw:league-event',receive)
  win?.addEventListener('storage',sync)
  return {html,act,unread,items,stop(){
    win?.removeEventListener('fw:league-event',receive)
    win?.removeEventListener('storage',sync)
  }}
}
