// A modal detail panel that sits over the current page: a side drawer on wide
// screens, a bottom sheet on phones (see .detail-drawer in style.css). The page
// underneath stays mounted, so its scroll position and filters are untouched.
//
// onDismiss runs when the person asks to leave (Escape, backdrop, system close).
// The owner decides what that means and calls hide().
export function detailDrawer(doc,{label,onDismiss}){
  const el=doc?.createElement('dialog')??{}
  el.className='detail-drawer'
  el.setAttribute?.('aria-labelledby',label)
  el.oncancel=e=>{
    if(e.target!==el) return
    e.preventDefault()
    onDismiss()
  }
  // Some browsers close a dialog without a cancelable event.
  el.onclose=e=>{if(e.target===el && !el.open) onDismiss(true)}
  doc?.body.append(el)
  // The first of these still present after an update keeps the focus.
  function held(){
    const active=doc?.activeElement
    if(!active || !el.contains?.(active)) return null
    if(active.name) return `[name="${active.name}"]`
    const data=['position','watch','action'].find(key=>active.dataset[key]!==undefined)
    return data?`[data-${data}="${active.dataset[data]}"]`:null
  }
  return {
    el,
    show(html){
      el.innerHTML=html
      if(!el.open) el.showModal?.()
      el.scrollTop=0
      this.focus()
    },
    // Redraw in place, keeping the reader's position in the panel.
    update(html){
      const top=el.scrollTop, selector=held()
      el.innerHTML=html
      el.scrollTop=top
      const target=selector && el.querySelector?.(selector)
      if(target) target.focus({preventScroll:true})
      else this.focus()
    },
    focus(){el.querySelector?.('#'+label)?.focus({preventScroll:true})},
    hide(){
      if(el.open) el.close?.()
      el.innerHTML=''
    },
    isBackdrop(e){
      if(e.target!==el) return false
      const box=el.getBoundingClientRect()
      return e.clientX<box.left || e.clientX>box.right || e.clientY<box.top || e.clientY>box.bottom
    },
    remove(){
      el.oncancel=el.onclose=null
      el.remove?.()
    }
  }
}
