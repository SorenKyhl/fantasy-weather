// The manager's roster moves, kept in this browser.
//
// Lineups are filed under the real Monday they take effect, never a week number.
// A week uses the latest lineup filed on or before its Monday. Saving only writes
// the next week's Monday and later, so a week that has locked keeps what it had.
const TYPES=['add','waiver','swap','claim-lost']
const DATE=/^\d{4}-\d{2}-\d{2}$/
const list=value=>Array.isArray(value)?value:[]
const text=value=>typeof value==='string' && value.length>0 && value.length<=200

// `dates` holds each week's Monday and `current` is the latest locked week.
export function moveStore({key,dates,current,original,rivals,cities}){
  const next=dates[current]
  const city=i=>Number.isInteger(i) && i>=0 && i<cities
  const mine=i=>city(i) && !rivals.has(i)
  const legal=roster=>Array.isArray(roster) && roster.length===original.length && roster.every(mine) && new Set(roster).size===roster.length
  let lineups={}, storage=null, kept=false

  const before=date=>Object.keys(lineups).filter(d=>d<=date).sort().at(-1)
  const on=date=>[...(lineups[before(date)]??original)]
  const week=date=>dates.indexOf(date)+1

  // Anything this version can't trust is left out, one item at a time.
  function read(saved){
    lineups={}
    if(saved?.version!==1) saved={}
    for(const [date,roster] of Object.entries(saved.lineups??{})){
      if(DATE.test(date) && legal(roster)) lineups[date]=[...roster]
    }
    const events=list(saved.events).filter(e=>e && TYPES.includes(e.type) && week(e.date) && Number.isFinite(e.at) && Math.abs(e.at)<8e15 &&
      (e.type==='swap'?text(e.swap):mine(e.add) && mine(e.drop) && (e.type!=='claim-lost'||text(e.reason))))
      .map(({type,date,at,add,drop,swap,reason})=>({type,week:week(date),at,add,drop,swap,reason}))
    // A claim is only good for the week it was made for.
    const roster=next?on(next):[], claimed=new Set()
    const claims=list(saved.claims).filter(c=>{
      if(!c || !next || c.date!==next || !mine(c.add) || roster.includes(c.add) || !roster.includes(c.drop) || claimed.has(c.add) || !Number.isFinite(c.at) || Math.abs(c.at)>=8e15) return false
      claimed.add(c.add)
      return true
    }).map(({add,drop,at})=>({add,drop,week:current+1,at}))
    const dropped=[...new Set(list(saved.dropped).filter(mine))]
    return {events,claims,dropped,priority:saved.priority===8?8:3}
  }

  return {
    on,
    // Whether the latest moves will still be here after a reload.
    get kept(){return kept},
    open(target){
      storage=target
      let saved=null
      kept=false
      try{
        const raw=storage.getItem(key)
        kept=true
        saved=JSON.parse(raw)
      }catch{}
      return read(saved)
    },
    save({roster,claims,dropped,priority,events}){
      if(next){
        for(const date of Object.keys(lineups)) if(date>=next) delete lineups[date]
        if(on(next).join()!==roster.join()) lineups[next]=[...roster]
      }
      const dated=({week,...rest})=>({...rest,date:dates[week-1]})
      try{
        storage.setItem(key,JSON.stringify({version:1,lineups,claims:claims.map(dated),dropped,priority,events:events.slice(0,100).map(dated)}))
        kept=true
      }catch{kept=false}
      return kept
    }
  }
}
