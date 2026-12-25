// League chat for joined managers. It polls its own endpoint and mounts outside <main>,
// so draft updates never redraw it and messages never redraw the draft.
const historyLimit=200, textLimit=500, pollEvery=2000
const nonce=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('')

function storage(area) {
  return {
    get(key){try{return globalThis[area].getItem(key)}catch{return null}},
    set(key,value){try{globalThis[area].setItem(key,value)}catch{}}
  }
}

// Messages, unread count and sending for one room, with no page attached.
export function chatFeed({id,me,token,request=(...args)=>fetch(...args),local=storage('localStorage')}) {
  let messages=[], last=0, seen=0, loaded=false, pending
  const key='chat-read:'+id+':'+me
  // Another tab may have read further.
  const read=()=>seen=Math.max(seen,Number(local.get(key))||0)
  async function call(body) {
    const response=await request(`/api/rooms/${id}/chat?after=${last}`,{
      method:body?'POST':'GET',signal:AbortSignal.timeout(10000),
      headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},
      body:body && JSON.stringify(body)})
    if (!response.ok) throw Error(response.status===400?(await response.json()).error:
      response.status===403?'Only managers in this league can chat.':'Could not reach league chat.')
    // A poll and a send can overlap, so skip anything the other one already delivered.
    const fresh=(await response.json()).messages.filter(m=>m.id>last)
    messages=[...messages,...fresh].slice(-historyLimit)
    last=messages.at(-1)?.id??0
    loaded=true
    return fresh
  }
  return {
    poll:()=>call(),
    async send(text) {
      if (pending?.text!==text) pending={text,nonce:nonce()}
      const fresh=await call({type:'message',...pending})
      pending=undefined
      return fresh
    },
    markRead() {
      if (last>read()) local.set(key,String(seen=last))
    },
    unread() {
      const from=read()
      return messages.filter(m=>m.seat!==me && m.id>from).length
    },
    get messages(){return messages},
    get loaded(){return loaded}
  }
}

function el(tag,props={},...children) {
  const node=document.createElement(tag)
  for (const [name,value] of Object.entries(props)) {
    if (name in node) node[name]=value
    else node.setAttribute(name,value)
  }
  node.append(...children)
  return node
}

function chatPanel({id,me,token,icon,colors}) {
  const feed=chatFeed({id,me,token}), drafts=storage('sessionStorage'), draftKey='chat-draft:'+id+':'+me
  let open=false, pinned=true, stopped=false, polling=false, sending=false, offline='', failure=''

  const badge=el('span',{className:'chat-count',ariaHidden:'true',hidden:true})
  const bubble=el('span',{className:'chat-icon',ariaHidden:'true'})
  bubble.innerHTML='<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><path d="M4 3h16q2 0 2 2v11q0 2-2 2H9l-6 4v-4q-1 0-1-2V5q0-2 2-2Z M7 9h10M7 13h6"/></svg>'
  const toggle=el('button',{type:'button',className:'chat-toggle','aria-controls':'chat-body','aria-expanded':'false'},
    bubble,el('span',{},'League chat'),badge,el('span',{className:'chat-chevron',ariaHidden:'true'}))
  const empty=el('p',{className:'chat-empty'},'Loading messages…')
  const items=el('ol',{role:'list'})
  const list=el('div',{className:'chat-list',role:'log',tabIndex:0,'aria-label':'Messages'},items)
  const jump=el('button',{type:'button',className:'chat-jump',hidden:true},'New messages ↓')
  const input=el('textarea',{rows:1,maxLength:textLimit,placeholder:'Message your league','aria-label':'Message your league',enterKeyHint:'send'})
  const submit=el('button',{type:'submit'},'Send')
  const form=el('form',{className:'chat-form'},input,submit)
  const note=el('p',{className:'chat-note',role:'status'})
  const body=el('div',{id:'chat-body',className:'chat-body',hidden:true},empty,list,jump,note,form)
  const announce=el('span',{className:'chat-announce',role:'status'})
  const root=el('section',{className:'chat','aria-label':'League chat'},el('h2',{},toggle),body,announce)
  input.value=drafts.get(draftKey)??''

  function row(m) {
    const avatar=el('span',{className:'avatar',ariaHidden:'true'})
    avatar.style.setProperty('--c',colors[m.seat])
    avatar.innerHTML=icon(m.seat)
    const at=new Date(m.at)
    // Names and messages are only ever set as text, never parsed as HTML.
    return el('li',{className:m.seat===me?'mine':''},avatar,el('div',{},
      el('b',{dir:'auto'},m.team),m.seat===me?el('small',{},'You'):'',
      el('time',{dateTime:at.toISOString()},at.toLocaleString([],{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'})),
      el('p',{dir:'auto'},m.text)))
  }
  const toEnd=()=>{list.scrollTop=list.scrollHeight}
  function update(fresh=[],first=false) {
    if (stopped) return
    items.append(...fresh.map(row))
    while (items.children.length>feed.messages.length) items.children[0].remove()
    empty.hidden=feed.messages.length>0
    if (feed.loaded) empty.textContent='No messages yet. Start the conversation.'
    if (open && pinned) {
      if (fresh.length) toEnd()
      if (!document.hidden) feed.markRead()
    }
    const count=feed.unread()
    badge.hidden=!count
    badge.textContent=count>99?'99+':count
    toggle.setAttribute('aria-label','League chat'+(count?`, ${count} unread`:''))
    jump.hidden=!open || pinned || !count
    const text=failure||offline
    if (note.textContent!==text) note.textContent=text
    const others=fresh.filter(m=>m.seat!==me)
    if (!open && !first && count && others.length) announce.textContent=`New league chat message from ${others.at(-1).team}. ${count} unread.`
  }
  async function poll() {
    if (polling || stopped || document.hidden) return
    polling=true
    const first=!feed.loaded
    let fresh
    try {
      fresh=await feed.poll()
      offline=''
    } catch(e) {offline=e.message+' Retrying…'}
    polling=false
    update(fresh,first)
  }

  toggle.onclick=()=>{
    open=!open
    root.classList.toggle('open',open)
    body.hidden=!open
    toggle.setAttribute('aria-expanded',String(open))
    if (open) {
      pinned=true
      announce.textContent=''
      toEnd()
      // On touch screens focusing would raise the keyboard over the history.
      if (matchMedia('(pointer:fine)').matches) input.focus()
    }
    update()
  }
  root.onkeydown=e=>{
    if (e.key!=='Escape' || !open || e.isComposing) return
    toggle.onclick()
    toggle.focus()
  }
  list.onscroll=()=>{
    pinned=list.scrollHeight-list.scrollTop-list.clientHeight<40
    update()
  }
  jump.onclick=()=>{
    pinned=true
    toEnd()
    list.focus()
    update()
  }
  input.oninput=()=>{
    drafts.set(draftKey,input.value)
    if (failure) {failure='';update()}
  }
  input.onkeydown=e=>{
    if (e.key!=='Enter' || e.shiftKey || e.isComposing) return
    e.preventDefault()
    form.requestSubmit()
  }
  form.onsubmit=async e=>{
    e.preventDefault()
    if (sending || !input.value.trim()) return
    const text=input.value
    sending=true
    submit.setAttribute('aria-disabled','true')
    failure=''
    let fresh
    try {
      fresh=await feed.send(text)
      if (!stopped && input.value===text) {
        input.value=''
        drafts.set(draftKey,'')
      }
      offline=''
      pinned=true
    } catch(error) {
      failure=(error.name==='TimeoutError'||error instanceof TypeError?'Could not reach league chat.':error.message)+' Your message was not cleared.'
    }
    sending=false
    submit.setAttribute('aria-disabled','false')
    update(fresh)
    if (fresh) toEnd()
  }

  // Keep the composer above a phone's on-screen keyboard.
  const page=document.documentElement, view=globalThis.visualViewport
  function fit() {
    if (view.scale>1.01) return
    page.style.setProperty('--chat-view',view.height+'px')
    page.style.setProperty('--chat-keyboard',Math.max(0,innerHeight-view.height-view.offsetTop)+'px')
    if (open && pinned) toEnd()
  }
  view?.addEventListener('resize',fit)
  view?.addEventListener('scroll',fit)
  const style=el('link',{rel:'stylesheet',href:'/chat.css'})
  document.head.append(style)
  document.body.append(root)
  const timer=setInterval(poll,pollEvery)
  poll()
  return {id,me,stop(){
    stopped=true
    clearInterval(timer)
    view?.removeEventListener('resize',fit)
    view?.removeEventListener('scroll',fit)
    root.remove()
    style.remove()
  }}
}

// Returns show(room): opens that room's chat for a joined manager, or closes chat otherwise.
export function leagueChat({icon,colors}) {
  let panel
  return ({id,me,solo},token)=>{
    const allowed=me>=0 && !solo
    if (allowed && panel?.id===id && panel.me===me) return
    panel?.stop()
    panel=allowed?chatPanel({id,me,token,icon,colors}):undefined
  }
}
