const $ = s=>document.querySelector(s)
const esc = s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;')
const main=$('main'), dialog=$('dialog')
let g, busy=false, timer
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
import {draftRoom} from './draft-room.js'
const render=draftRoom(main,{art,icon,colors,esc,sync,notify})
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
    if (response.status===409) throw Error('League changed. Check the latest picks and try again.')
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
      g=next
      if (action?.type==='create') dialog.close()
      const searching = document.activeElement?.type==='search'
      const position = searching && document.activeElement.selectionStart
      leaveDemo?.()
      leaveDemo=undefined
      $('#rooms').innerHTML='<option value="demo">Summit League · Demo</option>'+Object.entries(saved()).map(([id,name])=>`<option value="${id}" ${id===g.id?'selected':''}>${esc(name)}</option>`).join('')+(g.me<0?'<option selected disabled>Invitation</option>':'')
      render(g)
      if (searching && $('.filters input')) {
        $('.filters input').focus()
        $('.filters input').setSelectionRange(position,position)
      }
    }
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

if (['','#demo','#cities','#players','#data','#forecast','#map','#news','#team','#league','#standings','#activity','#scoring'].includes(location.hash)) {
  $('#rooms').innerHTML='<option value="demo">Summit League · Demo</option>'+Object.entries(saved()).map(([id,name])=>`<option value="${id}">${esc(name)}</option>`).join('')
  const {showDemo}=await import('./demo.js')
  leaveDemo=showDemo(main,{art,icon,colors})
} else {
  await sync()
}
setInterval(()=>{if(g&&!g.solo&&!document.hidden) sync()},2000)
