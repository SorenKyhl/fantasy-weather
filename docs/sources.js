// Weather → Sources: when each dataset was last pulled and how it is gathered.
import {freshness,loadForecast} from './forecast.js'

const day=d=>new Date(d+'T00:00:00Z').toLocaleDateString('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})
function pulled(at,now){
  if(!Number.isFinite(Date.parse(at))) return 'Not available'
  const time=new Date(at).toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'})
  return `<time datetime="${new Date(at).toISOString()}">${time}</time> (${freshness({fetchedAt:at},now).label})`
}

// `forecast` is what loadForecast returned, or null while it is still loading.
export function sourcesHtml(history,forecast,now=Date.now()){
  const archived=history.weekStarts[(history.archiveWeeks??history.weekStarts.length)-1]
  const archiveEnd=new Date(Date.parse(archived)+6*86400000).toISOString().slice(0,10)
  const unreported=history.stations.filter(s=>!s.nwsCli).map(s=>s.city)
  const fetched=forecast?forecast.snapshot?pulled(forecast.snapshot.fetchedAt,now):'Not available':'Loading…'
  return `<section class="pool settings sources">
    <h3>Daily weather reports</h3>
    <p><b>Last pull:</b> ${pulled(history.liveUpdatedAt,now)}${history.liveUpdatedAt&&history.today?`<br><b>Newest report:</b> ${day(history.today)}`:''}</p>
    <p>The National Weather Service’s Daily Climate Report for each city’s station, collected through the <a href="https://mesonet.agron.iastate.edu/">Iowa Environmental Mesonet</a> every three hours. These score the current week and weeks the archive hasn’t reached. They are preliminary until NOAA publishes the final record.</p>
    <p>A week in progress is scored on the days reported so far. A finished week needs all seven days for rain and snow, or six for temperature, or it stays unscored. A missing report never counts as a dry day. A trace counts as zero. Thunder is not in these reports, so it waits for the archive.</p>
    ${unreported.length?`<p>No daily report: ${unreported.join(', ')}. Their recent weeks wait for the archive.</p>`:''}
    <h3>Historical archive</h3>
    <p><b>Complete through:</b> ${day(archiveEnd)}</p>
    <p><a href="https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily">NOAA GHCN-Daily</a> observations for ${history.stations.length} stations, one per city, since ${day(history.weekStarts[0])}. Refreshed every Tuesday, usually about a week behind. It replaces the preliminary reports, sets each city’s normal for the time of year and feeds the Data page.</p>
    <p>Scoring weeks run Monday to Sunday. Projections average the same week in every earlier year on record, back to ${history.weekStarts[0].slice(0,4)}, and skip years without a report. They are not weather forecasts. Unreported or ineligible slots are left out of totals.</p>
    <h3>Live station reports</h3>
    <p>“Falling now” comes straight from each airport station’s latest report, by way of the <a href="https://mesonet.agron.iastate.edu/">Iowa Environmental Mesonet</a>. Your browser checks every ten minutes while the league is open and ignores reports over 90 minutes old.</p>
    <p>These are unofficial and never change scores, standings or projections. They show what is falling and how hard, not how much: gauges misread in snow, and these reports have no reliable snowfall total. Falling snow often melts or adds up to only a trace. Points wait for the Daily Climate Report, usually overnight.</p>
    <h3>Forecast</h3>
    <p><b>Last pull:</b> ${fetched}</p>
    <p>Daily forecasts for every station from <a href="https://open-meteo.com/">Open-Meteo.com</a> (<a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>), pulled every three hours. Used on the Forecast page only. They never change scores or projections.</p></section>`
}

export function sourcesView({history,load=loadForecast}){
  return {async mount(root){
    root.innerHTML=sourcesHtml(history,null)
    const forecast=await load()
    if(root.isConnected) root.innerHTML=sourcesHtml(history,forecast)
  }}
}
