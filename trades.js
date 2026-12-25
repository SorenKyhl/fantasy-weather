// Trades between managers once the draft ends. Offers never change after they are
// sent: a counter closes the original and opens a new one. `g.trades` is append-only
// history, and the draft log in `g.picks` is never touched.
//
//   {id,from,to,give,receive,status,at,closedAt?,counterTo?}
//   `give` leaves `from`, `receive` leaves `to`. The city at each position in one
//   list takes the lineup slot of the city at the same position in the other.
const actions=['trade-propose','trade-accept','trade-decline','trade-cancel','trade-counter']
export const isTrade=type=>actions.includes(type)

// Trades only open after the draft, when every team holds the same number of cities.
const rosterSize=g=>g.picks.length/g.size

// Why these terms can't be carried out on the current rosters, or null when they can.
function problem(g,{from,to,give,receive}) {
  if (!Number.isInteger(to) || to<0 || to>=g.teams.length || to===from) return 'Choose another team in this league.'
  for (const side of [give,receive]) {
    if (!Array.isArray(side) || !side.length || side.some(c=>typeof c!=='string')) return 'Choose at least one city from each team.'
    if (new Set(side).size!==side.length) return 'Choose each city once.'
  }
  if (give.length!==receive.length) return 'Choose the same number of cities from each team.'
  if (!give.every(c=>g.lineups[from].includes(c)) || !receive.every(c=>g.lineups[to].includes(c)))
    return 'A city in this trade has changed teams.'
  if ([from,to].some(i=>g.lineups[i].length!==rosterSize(g))) return 'Both teams need a full roster to trade.'
  return null
}

const sameCities=(a,b)=>a.length===b.length && a.every(c=>b.includes(c))
const sameTerms=(a,b)=>a.from===b.from && a.to===b.to && sameCities(a.give,b.give) && sameCities(a.receive,b.receive)

function voidStale(g,now) {
  for (const t of g.trades) if (t.status==='pending' && problem(g,t)) close(t,'void',now)
}
function close(t,status,now) {
  t.status=status
  t.closedAt=now
}

// Applies one action for team `me`, or throws and leaves the caller to discard `g`.
export function trade(g,me,action,now=Date.now()) {
  if (g.solo) throw Error('Trades need other managers. Practice bots don’t trade.')
  // Ownership follows current lineups. Picks are permanent draft history.
  const rostered=g.lineups.flat()
  const pool=new Set(g.cities.map(c=>c.name))
  if (g.lineups.length!==g.size || g.lineups.some(row=>row.length!==rosterSize(g)) ||
      new Set(rostered).size!==rostered.length || rostered.some(city=>!pool.has(city)))
    throw Error('Check league rosters before trading.')
  g.trades??=[]
  voidStale(g,now)
  function offer(to,extra) {
    const terms={from:me,to,give:action.give,receive:action.receive}
    const reason=problem(g,terms)
    if (reason) throw Error(reason)
    if (g.trades.some(t=>t.status==='pending' && sameTerms(t,terms))) throw Error('You already sent this offer.')
    g.trades.push({id:g.trades.length+1,...terms,status:'pending',at:now,...extra})
  }
  if (action.type==='trade-propose') return offer(action.to)

  const t=g.trades.find(t=>t.id===action.id && [t.from,t.to].includes(me))
  if (!t) throw Error('Offer not found.')
  if (t.status!=='pending') throw Error('This offer is no longer open.')
  if (me!==(action.type==='trade-cancel'?t.from:t.to))
    throw Error(me===t.from?'Only the other manager can answer this offer.':'Only the sender can cancel this offer.')
  if (action.type==='trade-cancel') return close(t,'canceled',now)
  if (action.type==='trade-decline') return close(t,'declined',now)
  if (action.type==='trade-counter') {
    if (Array.isArray(action.give) && Array.isArray(action.receive) && sameCities(action.give,t.receive) && sameCities(action.receive,t.give))
      throw Error('Change at least one city to counter.')
    offer(t.from,{counterTo:t.id})
    return close(t,'countered',now)
  }
  const sender=g.lineups[t.from], recipient=g.lineups[t.to]
  t.give.forEach((city,i)=>{
    const a=sender.indexOf(city), b=recipient.indexOf(t.receive[i])
    sender[a]=t.receive[i]
    recipient[b]=city
  })
  close(t,'accepted',now)
  // Any other open offer that relied on these cities ends with this trade.
  voidStale(g,now)
}

// What one manager may see: their own offers, plus every completed trade.
// An open offer whose rosters have since changed already reads as void.
export function tradesFor(g,me) {
  return (g.trades??[]).filter(t=>t.status==='accepted' || [t.from,t.to].includes(me))
    .map(t=>t.status==='pending' && problem(g,t)?{...t,status:'void'}:t)
}
