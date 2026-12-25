// Weather → Forecast: cards for one team's cities, or every city.
import {esc} from './identity.js'
import {freshness,loadForecast} from './forecast.js'
import {forecastCard,forecastCredit,pointsKey} from './forecast-card.js'

// `result` is what loadForecast returned, or null while the first load is running.
export function forecastResults(cities,result,now=Date.now(),points=null){
  if(!result) return '<p role="status">Loading forecast…</p>'
  const {snapshot,error}=result
  const retry='<button class="secondary" data-retry>Try again</button>'
  if(!snapshot) return `<div class="forecast-notice" role="status"><p>Could not load the forecast. Check your connection and try again.</p>${retry}</div>`
  const {stale,label}=freshness(snapshot,now)
  const notice=error?`<div class="forecast-notice" role="status"><p>Could not check for a newer forecast. This one was fetched ${label}.</p>${retry}</div>`:
    stale?`<div class="forecast-notice" role="status"><p>This forecast was fetched ${label}, so conditions may have changed.</p></div>`:''
  return `${notice}${points?pointsKey(points):''}<div class="forecast-grid">${cities.map(city=>forecastCard(city,snapshot,now,points)).join('')}</div>
    ${forecastCredit(snapshot,now)}
    <details><summary>How this works</summary>
    ${points?'<p>Points apply this league’s scoring rules to each Monday–Sunday week, using official reports for past days and the forecast for the rest. Good is the top 25% of real weeks at this time of year, big the top 10% and huge the top 3%. Next week is less certain.</p><p>Under each score is the weather behind it: inches of rain or snow, or average temperature compared with normal. Daily points are what each day adds to its week. A day that brings the week’s temperature back toward normal takes points away.</p>':''}
    <p>Days follow each city’s local date. Forecasts don’t change league scores or projections.</p></details>`
}

// `points(snapshot,now)` is optional and returns what forecastPoints does.
export function forecastView({catalog,teams,roster,points,load=loadForecast}){
  let shown='0', result=null, predicted=null
  const cities=()=>shown==='all'?[...catalog].sort((a,b)=>a.name.localeCompare(b.name)):roster(+shown).map(i=>catalog[i])
  return {mount(root){
    predicted=null // the rules may have changed since the last visit
    root.innerHTML=`<label>Cities <select name="forecast-cities">${teams.map((name,i)=>`<option value="${i}">${esc(name)}</option>`).join('')}<option value="all">All ${catalog.length} cities</option></select></label><div class="forecast-results"></div>`
    const select=root.querySelector('select'), results=root.querySelector('.forecast-results')
    select.value=shown
    const render=()=>{results.innerHTML=forecastResults(cities(),result,Date.now(),predicted)}
    async function refresh(){
      result=await load()
      predicted=points&&result.snapshot?points(result.snapshot,Date.now()):null
      if(root.isConnected) render()
    }
    // The page around this view redraws on clicks and changes it doesn't recognize.
    root.onchange=e=>{e.stopPropagation();shown=select.value;render()}
    root.onclick=e=>{
      e.stopPropagation()
      const button=e.target.closest('[data-retry]')
      if(!button || button.disabled) return
      button.disabled=true
      select.focus({preventScroll:true})
      refresh()
    }
    // A tab left open overnight would keep yesterday's "Today", so update when it is seen again.
    const page=root.ownerDocument
    page?.addEventListener('visibilitychange',function seen(){
      if(!root.isConnected) return page.removeEventListener('visibilitychange',seen)
      if(page.visibilityState==='visible') refresh()
    })
    render()
    refresh()
  }}
}
