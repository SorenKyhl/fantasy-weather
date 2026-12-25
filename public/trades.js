export function tradeDesk(esc, render, sync) {
  let draft, review
  function reset() {
    draft = null
    review = false
  }
  function redraw() {
    render()
    document.querySelector('.trades h2')?.focus()
  }
  function label(g) {
    const n = g.trades?.filter(t => t.status === 'pending' && t.to === g.me).length
    return n ? `Trades (${n})` : 'Trades'
  }
  function button(op, text, id = '', secondary = false) {
    return `<button class="${secondary?'secondary':''}" data-trade="${op}" data-id="${id}">${text}</button>`
  }
  function terms(g, offer) {
    const {from,to,give,get} = offer
    const who = i => i === g.me ? 'You send' : esc(g.teams[i])+' sends'
    return `<div class="trade-terms"><div><small>${who(from)}</small>${give.map(esc).join(', ')}</div>
      <div><small>${who(to)}</small>${get.map(esc).join(', ')}</div></div>`
  }
  function card(g, offer) {
    const {id,status,from,to,counterOf} = offer
    let actions = ''
    if (status === 'pending') {
      if (to === g.me) actions = button('accept','Accept',id)+button('counter','Counter',id,true)+button('decline','Decline',id,true)
      if (from === g.me) actions = button('cancel','Cancel offer',id,true)
    }
    const date = new Date(offer.closedAt ?? offer.createdAt)
    return `<section aria-label="Offer ${id}">
      <small>#${id}${counterOf?' · Counter to #'+counterOf:''} · ${date.toLocaleString()}</small>
      <b class="trade-status">${status}</b>${terms(g,offer)}
      ${actions?`<div class="trade-actions">${actions}</div>`:''}</section>`
  }
  function composer(g) {
    const {to,id} = draft
    const title = id ? 'Counter #'+id : 'New offer'
    if (review) return `<h2 tabindex="-1">Review trade with ${esc(g.teams[to])}</h2>
      ${terms(g,draft)}<p>Cities replace each other in the order shown when accepted. All league members can see offers.</p>
      <div class="trade-actions">${button('send',id?'Send counter':'Propose trade')}${button('edit','Edit', '',true)}</div>`
    function choices(side, team, heading) {
      return `<fieldset><legend>${heading}</legend>${g.lineups[team].map((city,i)=>
        `<label><input type="checkbox" data-side="${side}" value="${esc(city)}" ${draft[side].includes(city)?'checked':''}>
          <span>${esc(city)}<small>${esc(g.slots[i])}</small></span></label>`).join('')}</fieldset>`
    }
    return `<h2 tabindex="-1">${title}</h2><label>Trade partner<select data-partner ${id?'disabled':''}>
      ${g.teams.map((name,i)=>i===g.me?'':`<option value="${i}" ${i===to?'selected':''}>${esc(name)}</option>`).join('')}</select></label>
      <div class="trade-choices">${choices('give',g.me,'You send')}${choices('get',to,'You receive')}</div>
      <p role="status">${counts()}</p><div class="trade-actions">
      <button data-trade="review" ${balanced()?'':'disabled'}>Review trade</button>${button('discard','Discard','',true)}</div>`
  }
  function counts() {
    return `${draft.give.length} sending · ${draft.get.length} receiving. Select the same number on each side.`
  }
  function balanced() {
    return draft.give.length && draft.give.length === draft.get.length
  }
  function html(g) {
    const offers = (g.trades ?? []).slice().reverse()
    let notice = ''
    if (draft && ((draft.id && g.trades[draft.id-1]?.status !== 'pending') ||
        draft.give.some(c=>!g.lineups[g.me].includes(c)) || draft.get.some(c=>!g.lineups[draft.to].includes(c)))) {
      reset()
      notice = '<p role="alert">The offer or ownership changed. Start a new trade.</p>'
    }
    const pending = offers.filter(t=>t.status==='pending')
    const history = offers.filter(t=>t.status!=='pending')
    return `<div class="trades">${draft ? composer(g) : `
      <div class="trade-actions"><h2 tabindex="-1">Trades</h2>${button('new','New trade')}</div>${notice}
      <p>Exchange equal numbers of cities. Accepted trades take effect immediately.</p>
      <h3>Open offers</h3>${pending.map(t=>card(g,t)).join('') || '<p>No pending offers.</p>'}
      <h3>Trade history</h3>${history.map(t=>card(g,t)).join('') || '<p>No closed offers.</p>'}`}</div>`
  }
  function change(input) {
    if (input.hasAttribute('data-partner')) {
      draft.to = Number(input.value)
      draft.get = []
      redraw()
    } else if (input.dataset.side) {
      const list = draft[input.dataset.side]
      if (input.checked) list.push(input.value)
      else list.splice(list.indexOf(input.value),1)
      document.querySelector('.trades [role=status]').textContent = counts()
      document.querySelector('[data-trade=review]').disabled = !balanced()
    }
  }
  function click(g,{trade:op,id}) {
    if (op === 'new') draft = {from:g.me,to:g.me===0?1:0,give:[],get:[]}
    else if (op === 'counter') {
      const offer = g.trades[id-1]
      draft = {from:g.me,id:offer.id,to:offer.from,give:[...offer.get],get:[...offer.give]}
    } else if (op === 'discard') reset()
    else if (op === 'review' || op === 'edit') review = op === 'review'
    else if (op === 'send') return sync({type:'trade',op:draft.id?'counter':'propose',...draft})
    else return sync({type:'trade',op,id:Number(id)})
    redraw()
  }
  return {reset,label,html,click,change}
}
