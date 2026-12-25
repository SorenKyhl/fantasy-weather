import {esc} from './identity.js'

// The Trades tab in a shared league. The server owns every rule; checks here only
// guide the manager. Local steps redraw this panel alone, so drafts of an offer
// survive the league's two-second refresh.
const labels={accepted:'Accepted',declined:'Declined',countered:'Countered',canceled:'Canceled',void:'No longer valid'}
const slug=city=>city.replace(/\W+/g,'-')

export const incoming=g=>(g?.trades??[]).filter(t=>t.status==='pending' && t.to===g.me)

// What another manager did to my offers between two refreshes, in one sentence.
export function tradeNews(before,after) {
  if (!before || before.id!==after.id || before.me!==after.me) return ''
  const old=new Map((before.trades??[]).map(t=>[t.id,t.status])), me=after.me
  const changed=(after.trades??[]).filter(t=>[t.from,t.to].includes(me) && old.get(t.id)!==t.status)
  const fresh=changed.filter(t=>t.status==='pending' && t.to===me)
  if (fresh.length) return fresh.length>1?`You have ${fresh.length} new trade offers.`:
    `${after.teams[fresh[0].from]} ${fresh[0].counterTo?'countered your offer':'sent you a trade offer'}.`
  for (const t of changed) {
    if (t.from===me && ['accepted','declined'].includes(t.status)) return `${after.teams[t.to]} ${t.status} your trade offer.`
    if (t.to===me && t.status==='canceled') return `${after.teams[t.from]} canceled their trade offer.`
    if (t.status==='void') return 'A trade offer closed because a city changed teams.'
  }
  return ''
}

// `send` resolves to true once the server has saved an action.
export function tradePanel({send,refresh,notify,art}) {
  let g, root, sending=false, state={mode:'list'}
  const name=i=>i===g.me?'You':esc(g.teams[i])
  const find=id=>g.trades.find(t=>t.id===id)
  const open=id=>find(id)?.status==='pending'
  const button=(act,label,{id='',cls='secondary',attrs=''}={})=>
    `<button type="button" class="${cls}" id="trade-${act}${id&&'-'+id}" data-act="${act}" data-id="${id}" ${attrs}>${label}</button>`
  // Slot order keeps the pairing on the review screen the same as the server's.
  const chosen=side=>g.lineups[side==='give'?g.me:state.partner]?.filter(c=>state[side].has(c))??[]

  function city(c,note='') {
    const info=g.cities.find(x=>x.name===c)
    return `<li>${info?art(info.art):''}<span><b>${esc(c)}</b> <small>${info?.state??''}</small>${note?`<small class="trade-slot">${note}</small>`:''}</span></li>`
  }
  function terms(give,get,partner,slots) {
    const note=i=>slots?`Takes ${g.slots[g.lineups[g.me].indexOf(give[i])]}`:''
    return `<div class="trade-sides"><div><h4>You give</h4><ul role="list">${give.map(c=>city(c)).join('')}</ul></div>
      <div><h4>You get <small>from ${esc(g.teams[partner])}</small></h4><ul role="list">${get.map((c,i)=>city(c,note(i))).join('')}</ul></div></div>`
  }
  const when=at=>`<time datetime="${new Date(at).toISOString()}">${new Date(at).toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'})}</time>`
  const heading=(text,aside='')=>`<h3 id="trade-heading" tabindex="-1">${text}${aside}</h3>`

  function card(t) {
    const mine=t.from===g.me, partner=mine?t.to:t.from
    const controls=mine?button('cancel','Cancel offer',{id:t.id,attrs:`aria-label="Cancel offer to ${esc(g.teams[partner])}"`}):
      button('accept','Review and accept',{id:t.id,cls:'',attrs:`aria-label="Review and accept offer from ${esc(g.teams[partner])}"`})+
      button('counter','Counter',{id:t.id,attrs:`aria-label="Counter offer from ${esc(g.teams[partner])}"`})+
      button('decline','Decline',{id:t.id,attrs:`aria-label="Decline offer from ${esc(g.teams[partner])}"`})
    return `<li class="trade-card"><p><b>${mine?'To':'From'} ${esc(g.teams[partner])}</b><small>${t.counterTo?'Counteroffer · ':''}${when(t.at)}</small></p>
      ${mine?terms(t.give,t.receive,partner):terms(t.receive,t.give,partner)}<div class="trade-actions">${controls}</div></li>`
  }
  function past(t) {
    const line=(i,cities)=>`<span>${name(i)} ${t.status==='accepted'?'gave':i===t.from?'offered':'would give'} <b>${esc(cities.join(', '))}</b></span>`
    return `<li class="trade-past"><p><b>${name(t.from)} and ${t.to===g.me?'you':name(t.to)}</b><small class="trade-${t.status}">${labels[t.status]}</small></p>
      ${line(t.from,t.give)}${line(t.to,t.receive)}<small>${when(t.closedAt??t.at)}</small></li>`
  }
  function overview() {
    const pending=g.trades.filter(t=>t.status==='pending').reverse()
    const received=pending.filter(t=>t.to===g.me), sent=pending.filter(t=>t.from===g.me)
    const history=g.trades.filter(t=>t.status!=='pending').sort((a,b)=>(b.closedAt??b.at)-(a.closedAt??a.at)||b.id-a.id)
    const section=(title,items,empty)=>`<h4 class="trade-label">${title}</h4>${items.length?`<ul role="list">${items.join('')}</ul>`:`<p>${empty}</p>`}`
    return heading('Trades',button('propose','Propose trade',{cls:''}))+
      section('Offers for you',received.map(card),'No offers waiting for you.')+
      section('Offers you sent',sent.map(card),'You have no open offers.')+
      section('Trade history',history.map(past),'No trades yet. Completed trades are visible to the whole league.')
  }
  function issue() {
    if (state.partner==null) return 'Choose a team to trade with.'
    const give=chosen('give'), get=chosen('get')
    if (!give.length || !get.length) return 'Choose at least one city from each team.'
    if (give.length!==get.length) return `You give ${give.length} and get ${get.length}. Choose the same number from each team.`
    const original=state.counterTo && find(state.counterTo)
    if (original && give.length===original.receive.length && give.every(c=>original.receive.includes(c)) && get.every(c=>original.give.includes(c)))
      return 'Change at least one city to counter.'
    return ''
  }
  function balance() {
    const n=chosen('give').length
    return issue()||`Even trade: ${n} ${n===1?'city':'cities'} each.`
  }
  function picks(side) {
    const owner=side==='give'?g.me:state.partner
    return `<fieldset><legend>You ${side}</legend>${g.lineups[owner].map((c,i)=>`<label class="trade-pick"><input type="checkbox" id="trade-${side}-${slug(c)}" data-side="${side}" value="${esc(c)}" ${state[side].has(c)?'checked':''}>
      <span><b>${esc(c)}</b><small>${g.slots[i]}</small></span></label>`).join('')}</fieldset>`
  }
  function compose() {
    const {partner,counterTo}=state
    return heading(counterTo?`Counter ${esc(g.teams[partner])}`:'Propose trade',button('close','Close'))+
      `<div class="trade-form">${counterTo?'':`<label>Trade with<select id="trade-partner"><option value="" ${partner==null?'selected':''} disabled>Choose a team</option>${g.teams.map((t,i)=>i===g.me?'':`<option value="${i}" ${i===partner?'selected':''}>${esc(t)}</option>`).join('')}</select></label>`}
      ${partner==null?'':`<div class="trade-sides">${picks('give')}${picks('get')}</div>`}
      <p class="trade-balance" role="status">${balance()}</p>
      <div class="trade-actions">${button('review','Review offer',{cls:'',attrs:issue()?'disabled':''})}</div></div>`
  }
  function review() {
    return heading(state.counterTo?'Review counteroffer':'Review offer')+terms(chosen('give'),chosen('get'),state.partner,true)+
      `<p>${esc(g.teams[state.partner])} can accept, decline or counter. You can cancel until they answer.${state.counterTo?' Sending this closes their original offer.':''} Lineup spots shown use today’s rosters.</p>
      <div class="trade-actions">${button('send',state.counterTo?'Send counteroffer':'Send offer',{cls:''})}${button('edit','Edit')}</div>`
  }
  function accept() {
    const t=find(state.id)
    return heading('Accept this trade?')+terms(t.receive,t.give,t.from,true)+
      `<p>Cities change teams right away and this can’t be undone. Other open offers that include them will close.</p>
      <div class="trade-actions">${button('confirm','Accept trade',{cls:''})}${button('close','Back')}</div>`
  }
  function draw(focus) {
    if (!root) return
    root.innerHTML=g.complete?({list:overview,compose,review,accept})[state.mode]():heading('Trades')+'<p>Trades open when the draft ends.</p>'
    if (sending) lock()
    if (focus) root.querySelector('#trade-heading')?.focus()
  }
  function lock() {
    root.querySelectorAll('button,input,select').forEach(el=>{el.disabled=true})
  }
  // Drop whatever a league update has made impossible, and say so.
  function reconcile() {
    if (sending) return
    const answering=state.mode==='accept'?state.id:state.counterTo
    if (answering && !open(answering)) {
      state={mode:'list'}
      notify('That offer is no longer open.')
    } else if (state.give) {
      const before=state.give.size+state.get.size
      state.give=new Set(chosen('give'))
      state.get=new Set(chosen('get'))
      if (state.give.size+state.get.size<before) {
        state.mode='compose'
        notify('A city in your offer changed teams. Check your choices.')
      }
    }
  }
  async function submit(action,message) {
    sending=true
    lock()
    const saved=await send(action)
    sending=false
    if (saved) {
      state={mode:'list'}
      notify(message)
    } else await refresh()
    draw(true)
  }
  function click(e) {
    const el=e.target.closest('[data-act]')
    if (!el || sending) return
    const id=Number(el.dataset.id), t=find(id)
    switch (el.dataset.act) {
      case 'propose':{
        const others=g.teams.map((_,i)=>i).filter(i=>i!==g.me)
        state={mode:'compose',partner:others.length===1?others[0]:null,give:new Set(),get:new Set()}
        break
      }
      case 'counter':state={mode:'compose',partner:t.from,counterTo:id,give:new Set(t.receive),get:new Set(t.give)};break
      case 'accept':state={mode:'accept',id};break
      case 'review':if (issue()) return;state.mode='review';break
      case 'edit':state.mode='compose';break
      case 'close':state={mode:'list'};break
      case 'cancel':return submit({type:'trade-cancel',id},'Offer canceled.')
      case 'decline':return submit({type:'trade-decline',id},'Offer declined.')
      case 'confirm':return submit({type:'trade-accept',id:state.id},'Trade complete. Rosters are updated.')
      case 'send':{
        const cities={give:chosen('give'),receive:chosen('get')}
        return state.counterTo?submit({type:'trade-counter',id:state.counterTo,...cities},'Counteroffer sent.'):
          submit({type:'trade-propose',to:state.partner,...cities},'Trade offer sent.')
      }
    }
    draw(true)
  }
  function change(e) {
    const el=e.target
    if (sending) return
    if (el.id==='trade-partner') {
      state.partner=Number(el.value)
      state.get=new Set()
      draw()
      root.querySelector('#trade-partner')?.focus()
    } else if (el.dataset.side) {
      state[el.dataset.side][el.checked?'add':'delete'](el.value)
      // In place, so focus stays put and screen readers hear the new balance.
      root.querySelector('.trade-balance').textContent=balance()
      root.querySelector('#trade-review').disabled=!!issue()
    }
  }
  return {
    mount(element,league) {
      if (g?.id!==league.id) state={mode:'list'}
      g=league
      root=element
      root.onclick=click
      root.onchange=change
      reconcile()
      draw()
    },
    // Call before the page is rebuilt, then call the result to put focus back.
    keepFocus() {
      const active=root?.contains(document.activeElement) && document.activeElement.id
      return ()=>{
        if (!active || !root.isConnected) return
        const target=document.getElementById(active)
        ;(target && !target.disabled?target:document.getElementById('trade-heading'))?.focus({preventScroll:true})
      }
    }
  }
}
