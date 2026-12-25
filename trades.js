// The room revision check commits the offer, both rosters and any expirations together.
function owns(game, team, cities) {
  return Number.isInteger(team) && team >= 0 && team < game.teams.length &&
    Array.isArray(cities) && cities.length > 0 && new Set(cities).size === cities.length &&
    cities.every(city => game.lineups[team].includes(city))
}

function valid(game, {from, to, give, get}) {
  return from !== to && owns(game, from, give) && owns(game, to, get) && give.length === get.length
}

export function trade(game, me, action, rounds) {
  const count = rounds * game.size
  if (game.solo || !game.started || game.picks.length !== count)
    throw Error('Trades open after a shared draft.')
  const rostered = new Set(game.lineups.flat())
  if (game.lineups.length !== game.size || game.lineups.some(row => row.length !== rounds) ||
      rostered.size !== count || game.picks.some(p => !rostered.has(p.city)))
    throw Error('Check league rosters before trading.')

  const offers = game.trades ?? []
  const {op, id, to, give, get} = action
  const now = new Date().toISOString()
  const current = Number.isInteger(id) && offers[id - 1]
  if (op !== 'propose') {
    if (!current || current.status !== 'pending' || !valid(game, current))
      throw Error('This offer is no longer available.')
    if (me !== (op === 'cancel' ? current.from : current.to))
      throw Error('You cannot respond to this offer.')
  }

  function close(offer, status) {
    offer.status = status
    offer.closedAt = now
  }

  if (op === 'propose' || op === 'counter') {
    const next = {id:offers.length + 1, from:me, to, give, get, status:'pending', createdAt:now}
    if (!valid(game, next)) throw Error('Choose equal numbers of cities owned by two different teams.')
    if (op === 'counter') {
      if (to !== current.from) throw Error('Counter the original sender.')
      next.counterOf = id
      close(current, 'countered')
    }
    offers.push(next)
    game.trades = offers
  } else if (op === 'decline' || op === 'cancel') {
    close(current, op === 'decline' ? 'declined' : 'cancelled')
  } else if (op === 'accept') {
    // Pair cities in offer order, even if a manager rearranged slots since proposal.
    const {from, to, give, get} = current
    for (const [i, city] of give.entries()) {
      const a = game.lineups[from].indexOf(city)
      const b = game.lineups[to].indexOf(get[i])
      game.lineups[from][a] = get[i]
      game.lineups[to][b] = city
    }
    close(current, 'accepted')
    for (const offer of offers)
      if (offer.status === 'pending' && !valid(game, offer)) close(offer, 'expired')
  } else throw Error('Unknown trade action.')
}
