import {catalog,slots} from './public/cities.js'
import {isTrade,trade,tradesFor} from './trades.js'

const bots = ['Cold Front','Rainmakers','High Pressure','The Cyclones','Sun Dogs','Jet Stream','Cirrus Club']
export {slots}
const legacySlots = ['Rainfall','Snowfall','Temperature','Bench']

function label(value) {
  if (typeof value !== 'string' || !value.trim() || value.length > 32) throw Error('Enter a name of 1–32 characters.')
  return value.trim()
}

export function create({name,team,size,solo},key) {
  if (![2,4,6,8].includes(size)) throw Error('Invalid league size.')
  return {slots,name:label(name),size,solo:!!solo,started:!!solo,
    teams:[label(team),...(solo?bots.slice(0,size-1):[])],
    keys:[key],cities:catalog.slice(0,size*(slots.length+1)), picks:[],lineups:Array.from({length:size},()=>[])}
}

function turn(g) {
  const n = g.picks.length
  if (!g.started || n >= g.size*(g.slots??legacySlots).length) return null
  return Math.floor(n/g.size)%2 ? g.size-1-n%g.size : n%g.size
}

export function view(g,key) {
  const me = g.keys.indexOf(key)
  if (me < 0) return {name:g.name,full:g.teams.length===g.size,count:g.teams.length,size:g.size,me}
  const {keys,...state} = g
  return {...state,trades:tradesFor(g,me),me,slots:g.slots??legacySlots,turn:turn(g),complete:g.started && turn(g)===null}
}

export function move(g,action,key) {
  const me = g.keys.indexOf(key)
  if (action.type==='join' && me<0 && g.teams.length<g.size) {
    const team = label(action.team)
    if (g.teams.some(t=>t.toLowerCase()===team.toLowerCase())) throw Error('Team name taken.')
    g.teams.push(team)
    g.keys.push(key)
    return
  }
  if (me<0) throw Error('No seat available.')
  if (action.type==='start' && me===0 && !g.started && g.teams.length===g.size) {
    g.started=true
    return
  }
  if (isTrade(action.type)) {
    if (!g.started || turn(g)!==null) throw Error('Trades open when the draft ends.')
    return trade(g,me,action)
  }
  const lineup = g.lineups[me]
  if (action.type==='swap') {
    const {from,to} = action
    if (![from,to].every(i=>Number.isInteger(i) && i>=0 && i<lineup.length))
      throw Error('Choose two filled slots.')
    ;[lineup[from],lineup[to]] = [lineup[to],lineup[from]]
    return
  }
  const available = g.cities.map(c=>c.name).filter(c=>!g.picks.some(p=>p.city===c))
  if (action.type!=='draft' || turn(g)!==me || !available.includes(action.city))
    throw Error('This pick is unavailable.')
  function pick(index) {
    const team = turn(g)
    const [city] = available.splice(index,1)
    g.lineups[team].push(city)
    g.picks.push({team,city})
  }
  pick(available.indexOf(action.city))
  while (g.solo && turn(g)!==null && turn(g)!==0) pick(Math.floor(Math.random()*available.length))
}
