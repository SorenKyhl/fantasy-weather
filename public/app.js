const $ = s=>document.querySelector(s)
const esc = s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;')
const main=$('main'), dialog=$('dialog')
let g, busy=false, tab='Cities', query='', region='', timer
const colors=['#50edc6','#69afff','#ffae69','#c798ff','#fd80aa','#f5d66b','#87dbff','#b6eb70']
const symbols=[
'M14 1 3 14h7l-2 9 13-14h-8z',
'M12 1v22M2 6l20 12M2 18 22 6M8 4l4 4 4-4M8 20l4-4 4 4',
'M12 2C9 7 4 12 4 15a8 8 0 0016 0c0-3-5-8-8-13Z',
'M2 8h12a3 3 0 10-3-3M2 12h17a3 3 0 11-3 3M3 16h6a3 3 0 11-3 3']
function icon(i) {
  return `<svg viewBox="0 0 24 24" width="23" height="23" fill="${i%2?'none':'currentColor'}" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><path d="${symbols[i%4]}"/></svg>`
}
function art(type) {
  const [sky,mid,base]=({sea:['#84dfff','#198cab','#105077'],peak:['#feb478','#8664a4','#363874'],forest:['#a3e5d6','#409c96','#134758'],snow:['#96cfff','#518aca','#253e74'],sun:['#ffd681','#de744a','#843f55']})[type]
  return `<svg class="art" viewBox="0 0 64 42"><rect width="64" height="42" fill="${sky}"/><circle cx="45" cy="13" r="8" fill="#fff6ce"/><path fill="${mid}" d="M0 25 14 12 25 22 39 8 64 29V42H0Z"/>${
  type==='sea'?'<path fill="#21acca" d="M0 19H64V42H0Z"/><path stroke="white" d="M35 22h19m-15 4h11m-7 4h12"/>':
  type==='sun'?'<path fill="#c66039" d="M0 25H17V14H26V25H64V38H0Z"/>':
  '<path fill="#f4ffff" d="M30 17 39 8 51 18 41 15 38 18 36 15Z"/>'}
  <path fill="${base}" d="M0 22Q16 22 32 34L64 26V42H0Z"/>${type==='forest'||type==='snow'?'<path fill="#123451" d="M4 32 11 9 18 32M14 35 22 16 29 35M51 36 57 17 63 36"/>':''}</svg>`
}
function notify(msg) {
  const el=$('#notice')
  el.textContent=msg
  el.showPopover()
  clearTimeout(timer)
  timer=setTimeout(()=>el.hidePopover(),3500)
}
let leaveDemo
const saved=()=>JSON.parse(localStorage.rooms||'{}')
function visit(id) {
  location.hash=id
  location.reload()
}
async function sync(action) {
  if (busy) {
    if (action) notify('Update in progress. Please try again.')
    return
  }
  busy=true
  try {
    const id=action?.type==='create'?'':location.hash.slice(1)
    const token=localStorage['key:'+id] || Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,'0')).join('')
    const response=await fetch('/api/rooms'+(id?'/'+id:''),{
      method:action?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},
      body:action && JSON.stringify({...action,revision:g?.revision})})
    if (response.status===409) throw Error('The league just changed. Check the update and try again.')
    if (response.status===404) throw Error('League not found. Check the invite link.')
    const next=await response.json()
    if (!response.ok) throw Error(next.error)
    if (next.me>=0) {
      localStorage['key:'+next.id]=token
      localStorage.last=next.id
      localStorage.rooms=JSON.stringify({...saved(),[next.id]:next.name})
    }
    if (!id) history.replaceState(null,'','#'+next.id)
    if (next.id!==g?.id || next.revision!==g?.revision || next.me!==g?.me) {
      if (!action && g?.me<0 && !next.full) return
      const news=action?'':tradeNews(g,next)
      if (next.id!==g?.id) {tab='Cities';query=region=''}
      g=next
      if (action?.type==='create') dialog.close()
      const searching = document.activeElement?.type==='search'
      const position = searching && document.activeElement.selectionStart
      leaveDemo?.()
      leaveDemo=undefined
      main.onclick=draftClick
      main.onchange=draftChange
      render()
      if (searching && $('.filters input')) {
        $('.filters input').focus()
        $('.filters input').setSelectionRange(position,position)
      }
      if (news) notify(news)
    }
    return true
  } catch(e) {
    notify(e.message)
    if (!g) main.textContent=e.message
  } finally {busy=false}
}
$('#create').onclick=()=>dialog.showModal()
$('#cancel').onclick=()=>dialog.close()
$('dialog form').onsubmit=e=>{
  e.preventDefault()
  const f=Object.fromEntries(new FormData(e.target))
  sync({...f,size:Number(f.size),solo:f.mode==='solo',type:'create'})
}
$('#rooms').onchange=e=>visit(e.target.value)
window.onhashchange=()=>{if(!leaveDemo || !history.state?.demo) location.reload()}

function team(i) {
  return `<article style="--c:${colors[i]}" class="${i===g.turn?'active':''}"><span class="avatar">${icon(i)}</span><div><b>${esc(g.teams[i]||'Open seat')}</b><small>${i===g.turn?'On the clock':i===g.me?'You':g.solo?'Bot':g.teams[i]?'Ready':'Waiting'}</small></div></article>`
}
import {badgeFor} from './cities.js'
import {incoming,tradeNews,tradePanel} from './trades.js'
const trades=tradePanel({art,notify,refresh:()=>sync(),async send(action) {
  const revision=g.revision
  while (busy) await new Promise(resolve=>setTimeout(resolve,50))
  if (revision!==g.revision) {notify('The league changed. Review the update and try again.');return false}
  return sync(action)
}})
function roster(i) {
  return `<section><h3>${i===g.me?'My roster':esc(g.teams[i])}<small>${g.lineups[i].length} / ${g.slots.length}</small></h3>${g.slots.map((slot,j)=>{
    const city=g.lineups[i][j]
    const [label,color]=badgeFor(slot)
    return `<div class="slot"><em style="--c:${colors[color]}">${label}</em>${city?'<b>'+city+'</b>':'<span>'+slot+'</span>'}
    ${city && i===g.me && g.lineups[i].length>1?`<select aria-label="Swap ${city} with" data-from="${j}"><option value="">Swap</option>${g.lineups[i].map((_,k)=>j===k?'':`<option value="${k}">${g.slots[k]}</option>`).join('')}</select>`:''}</div>`
  }).join('')}</section>`
}
function rows() {
  const cities=g.cities.filter(c=>!g.picks.some(p=>p.city===c.name) && (!region||c.region===region) && (c.name+' '+c.state).toLowerCase().includes(query.toLowerCase()))
  $('#rows').innerHTML=cities.map(c=>`<div class="city">${art(c.art)}<b>${c.name} <small>${c.state}</small></b><span>${c.region}</span><button data-city="${c.name}" ${g.turn===g.me?'':'disabled'}>Draft</button></div>`).join('')||'<p>No cities match your filters.</p>'
}
function render() {
  $('#rooms').innerHTML='<option value="demo">Summit League · Demo</option>'+Object.entries(saved()).map(([id,name])=>`<option value="${id}" ${id===g.id?'selected':''}>${esc(name)}</option>`).join('')+(g.me<0?'<option selected disabled>Invitation</option>':'')
  if (g.me<0) {
    main.innerHTML=`<section class="join"><small>LEAGUE INVITATION</small><h1>${esc(g.name)}</h1>${g.full?'This league is full.':`<form><label>Your team<input required maxlength="32" placeholder="Team name"></label><p>Your seat is saved in this browser only.</p><button>Join league</button></form>`}</section>`
    if (!g.full) $('main form').onsubmit=e=>{e.preventDefault();sync({type:'join',team:$('main input').value})}
    return
  }
  const round=Math.min(g.slots.length,Math.floor(g.picks.length/g.size)+1)
  const status=g.complete?'Draft complete':!g.started?g.teams.length+' of '+g.size+' joined':g.turn===g.me?'Your pick':esc(g.teams[g.turn])+' is picking'
  const offers=incoming(g).length, refocus=trades.keepFocus()
  main.innerHTML=`
  <div class="title"><div><small>${g.solo?'PRACTICE':'PRIVATE LEAGUE'} &nbsp; / &nbsp; ${g.size} TEAMS &nbsp; / &nbsp; SNAKE</small><h1>${g.started?'Draft room':esc(g.name)}</h1></div>
  <div class="status"><b>● &nbsp;${status}</b>${!g.started?`<button id="invite">Copy invite link</button>${g.me===0?`<button id="start" ${g.teams.length===g.size?'':'disabled'}>Start draft</button>`:''}`:g.complete?'':`<span>Round ${round} &nbsp;·&nbsp; Pick ${g.picks.length+1}</span>`}${offers&&tab!=='Trades'?`<button data-tab="Trades">Review ${offers} trade offer${offers>1?'s':''}</button>`:''}</div></div>
  <div class="strip">${Array.from({length:g.size},(_,i)=>team(i)).join('')}</div>
  ${!g.started?'<p>Share the link privately. The host starts when all seats are filled. Draft order follows join order.</p>':''}
  <div class="grid"><section><div class="tabs">${['Cities','Draft log','Teams',...(g.solo?[]:['Trades'])].map(t=>`<button data-tab="${t}" aria-pressed="${tab===t}" class="${tab===t?'selected':''}">${t}${t==='Trades'&&offers?` (${offers})`:''}</button>`).join('')}</div>
  ${tab==='Cities'?`<div class="filters"><input type="search" placeholder="Search cities" aria-label="Search cities" value="${esc(query)}"><select id="region" aria-label="Region"><option value="">All regions</option>${[...new Set(g.cities.map(c=>c.region))].sort().map(r=>`<option ${r===region?'selected':''}>${r}</option>`).join('')}</select></div><div class="head"><span>CITY</span><span>REGION</span><span>${g.cities.length-g.picks.length} LEFT</span></div><div id="rows"></div>`:
  tab==='Trades'?'<div id="trades"></div>':
  tab==='Teams'?g.teams.map((_,i)=>roster(i)).join(''):
  g.picks.map((p,i)=>`<div class="slot">#${i+1} <b>${p.city}</b> ${esc(g.teams[p.team])}</div>`).reverse().join('')||'<p>No picks yet.</p>'}</section>
  <aside>${roster(g.me)}<section><h3>Draft details</h3><p>${g.slots.length} rounds, reversing order each round. Draft any city into the next open slot, then swap positions on your roster.</p><p>${g.solo?'Practice against bots or create a league to invite friends.':'Picks update automatically. Return using this browser to keep your seat.'}</p></section></aside></div>`
  if (tab==='Trades') trades.mount($('#trades'),g)
  refocus()
  if (tab==='Cities') {
    rows()
    $('.filters input').oninput=e=>{query=e.target.value;rows()}
    $('#region').onchange=e=>{region=e.target.value;rows()}
  }
}
function draftChange(e){
  if (e.target.hasAttribute('data-from') && e.target.value) sync({type:'swap',from:+e.target.dataset.from,to:+e.target.value})
}
async function draftClick(e){
  const {city,tab:t}=e.target.dataset
  if (t) {
    tab=t
    render()
    $('.tabs .selected').focus({preventScroll:true})
  }
  if (city) sync({type:'draft',city})
  if (e.target.id==='start') sync({type:'start'})
  if (e.target.id==='invite') {
    try {await navigator.clipboard.writeText(location.href);notify('Invite link copied')}
    catch {prompt('Copy this invite link',location.href)}
  }
}

if (['','#demo','#cities','#players','#data','#forecast','#map','#news','#team','#league','#standings','#activity','#scoring'].includes(location.hash)) {
  $('#rooms').innerHTML='<option value="demo">Summit League · Demo</option>'+Object.entries(saved()).map(([id,name])=>`<option value="${id}">${esc(name)}</option>`).join('')
  const {showDemo}=await import('./demo.js')
  leaveDemo=showDemo(main,{art,icon,colors})
} else {
  await sync()
}
setInterval(()=>{if(g&&!g.solo&&!document.hidden) sync()},2000)
