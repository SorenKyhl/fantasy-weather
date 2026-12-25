import {badgeFor} from './cities.js'
import {draftBoard,revealPick,pickList,turnMessage} from './draft-board.js'

export function draftRoom(main,{art,icon,colors,esc,sync,notify}) {
  const $=selector=>main.querySelector(selector)
  let g, shown, tab='Cities', query='', region=''
  function team(i) {
    return `<article style="--c:${colors[i]}" class="${i===g.turn?'active':''}"><span class="avatar">${icon(i)}</span><div><b>${esc(g.teams[i]||'Open seat')}</b><small>${i===g.turn?'On the clock':i===g.me?'You':g.solo?'Bot':g.teams[i]?'Ready':'Waiting'}</small></div></article>`
  }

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
    $('#rows').innerHTML=cities.map(c=>`<div class="city">${art(c.art)}<b>${c.name} <small>${c.state}</small></b><span>${c.region}</span><button aria-label="Draft ${esc(c.name)}" data-city="${c.name}" ${g.turn===g.me?'':'disabled'}>Draft</button></div>`).join('')||'<p>No cities match your filters.</p>'
  }
  function render(next=g) {
    if(next!==g && next.id!==g?.id) {tab='Cities';query=region=''}
    const old=main.querySelector('.snake-scroll')
    const follow=!old || next.id!==g.id || next.picks.length!==shown
    const focused=main.ownerDocument.activeElement
    const scroll=old && [old.scrollLeft,old.scrollTop]
    const rowsTop=$('#rows')?.scrollTop
    const sameRoom=g && next.id===g.id
    g=next
    // Practice rooms mutate their picks in place, so keep the count, not the array.
    shown=g.picks.length
    const live=main.ownerDocument.getElementById?.('draft-turn')
    if(live && live.textContent!==turnMessage(g)) live.textContent=turnMessage(g)
    main.onclick=draftClick
    main.onchange=draftChange

    if (g.me<0) {
      main.innerHTML=`<section class="join"><small>LEAGUE INVITATION</small><h1>${esc(g.name)}</h1>${g.full?'This league is full.':`<form><label>Your team<input required maxlength="32" placeholder="Team name"></label><p>Your seat is saved in this browser only.</p><button>Join league</button></form>`}</section>`
      if (!g.full) $('form').onsubmit=e=>{e.preventDefault();sync({type:'join',team:$('input').value})}
      return
    }
    const round=Math.min(g.slots.length,Math.floor(g.picks.length/g.size)+1)
    const status=g.complete?'Draft complete':!g.started?g.teams.length+' of '+g.size+' joined':g.turn===g.me?'Your pick':esc(g.teams[g.turn])+' is picking'
    main.innerHTML=`
    <div class="title draft-title"><div><small>${g.solo?'PRACTICE':'PRIVATE LEAGUE'} &nbsp; / &nbsp; ${g.size} TEAMS &nbsp; / &nbsp; SNAKE</small><h1>${g.started?'Draft room':esc(g.name)}</h1></div>
    <div class="status"><b>● &nbsp;${status}</b>${!g.started?`<button id="invite">Copy invite link</button>${g.me===0?`<button id="start" ${g.teams.length===g.size?'':'disabled'}>Start draft</button>`:''}`:g.complete?'':`<span>Round ${round} &nbsp;·&nbsp; Pick ${g.picks.length+1}</span>`}</div></div>
    ${g.started?draftBoard(g,{colors,esc,art}):`<div class="strip">${Array.from({length:g.size},(_,i)=>team(i)).join('')}</div>`}
    ${!g.started?'<p>Share the link privately. The host starts when all seats are filled. Draft order follows join order.</p>':''}
    <div class="grid draft-grid"><section><div class="tabs">${['Cities','My picks','Draft log','Teams'].map(t=>`<button data-tab="${t}" aria-pressed="${tab===t}" class="${tab===t?'selected':''}">${t}</button>`).join('')}</div>
    ${tab==='Cities'?`<div class="filters"><input type="search" placeholder="Search cities" aria-label="Search cities" value="${esc(query)}"><select id="region" aria-label="Region"><option value="">All regions</option>${[...new Set(g.cities.map(c=>c.region))].sort().map(r=>`<option ${r===region?'selected':''}>${r}</option>`).join('')}</select></div><div class="head"><span>CITY</span><span>REGION</span><span>${g.cities.length-g.picks.length} LEFT</span></div><div id="rows"></div>`:
    tab==='Teams'?g.teams.map((_,i)=>roster(i)).join(''):
    pickList(g,tab==='My picks',{art,esc})}</section>
    <aside>${roster(g.me)}<section><h3>Draft details</h3><p>${g.slots.length} rounds, reversing order each round. Draft any city into the next open slot, then swap positions on your roster.</p><p>${g.solo?'Bots pick automatically between your turns.':'Picks update automatically. Return using this browser to keep your seat.'}</p></section></aside></div>`
    const board=main.querySelector('.snake-scroll')
    if(follow) revealPick(main,g.complete?'last':'now')
    else if(board) board.scrollTo(...scroll)
    if(old && focused===old) board?.focus({preventScroll:true})
    if(focused?.dataset?.city || focused?.id==='start') board?.focus({preventScroll:true})
    if(focused?.dataset?.from) $(`[data-from="${focused.dataset.from}"]`)?.focus({preventScroll:true})
    if(focused?.id==='region') $('#region')?.focus({preventScroll:true})
    if(focused?.dataset?.tab) main.querySelector('.tabs .selected')?.focus({preventScroll:true})
    if (tab==='Cities') {
      rows()
      if(sameRoom && rowsTop) $('#rows').scrollTop=rowsTop
      $('.filters input').oninput=e=>{query=e.target.value;rows()}
      $('#region').onchange=e=>{region=e.target.value;rows()}
    }
  }
  function draftChange(e){
    if (e.target.hasAttribute('data-from') && e.target.value) sync({type:'swap',from:+e.target.dataset.from,to:+e.target.value})
  }
  async function draftClick(e){
    const {city,tab:t,jump}=e.target.dataset
    if(jump) {
      revealPick(main,jump)
      main.querySelector('.snake-scroll').focus({preventScroll:true})
    }
    if (t) {tab=t;render()}
    if (city) sync({type:'draft',city})
    if (e.target.id==='start') sync({type:'start'})
    if (e.target.id==='invite') {
      try {await navigator.clipboard.writeText(location.href);notify('Invite link copied')}
      catch {prompt('Copy this invite link',location.href)}
    }
  }
  return render
}
