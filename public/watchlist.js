// Starred cities for one league, kept in this browser. Cities are stored by name,
// so the list survives changes to the order of the city pool.
export function watchlist(league,cities,getStorage=()=>globalThis.localStorage) {
  const key='watchlist:'+league
  const known=new Set(cities)
  // Holds the list for this visit when the browser refuses to store it.
  let memory
  function names() {
    if(memory) return memory
    try {
      const list=JSON.parse(getStorage().getItem(key))
      return new Set(Array.isArray(list)?list.filter(name=>known.has(name)):[])
    } catch {return new Set()}
  }
  return {
    names,
    // Returns whether the change will outlast this visit.
    toggle(name) {
      const next=new Set(names())
      if(!next.delete(name) && known.has(name)) next.add(name)
      try {
        getStorage().setItem(key,JSON.stringify([...next]))
        memory=undefined
        return true
      } catch {
        memory=next
        return false
      }
    }
  }
}

export function watchButton(index,{name,state},on) {
  return `<button class="watch" data-watch="${index}" aria-pressed="${on}" aria-label="Watch ${name}, ${state}"><span aria-hidden="true">${on?'★':'☆'}</span></button>`
}

export function watchFilter(count,on) {
  return `<button class="secondary watch-filter" data-action="watching" aria-pressed="${on}"><span aria-hidden="true">${on?'★':'☆'}</span> Watchlist (${count})</button>`
}

export function emptyWatchlist(count) {
  return `<div class="watch-empty"><h3>${count?'No matching cities':'Your watchlist is empty'}</h3>
    <p>${count?'None of your watched cities match this search and tab.':'Select ☆ beside any city to follow it here. Watching a city doesn’t add it to your team.'}</p>
    <button data-action="${count?'watched':'browse'}">${count?'Show all watched cities':'Browse all cities'}</button></div>`
}
