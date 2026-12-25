// Forward-looking daily forecasts, saved by scripts/update-forecast.mjs.
// Separate from the replay: nothing here reads or changes scores and projections.
const HOUR=3600000
export const STALE_AFTER=12*HOUR // the file is normally rebuilt every three hours
const RECHECK=HOUR/4
const URL_=new URL('./data/weather-forecast.json',import.meta.url)

export function parseForecast(data){
  if(!Number.isFinite(Date.parse(data?.fetchedAt)) || !data.cities || typeof data.cities!=='object') throw Error('Unreadable forecast file')
  return data
}

// One small file covers every city. Keep the last good copy so a dropped connection
// still shows a forecast; `error` says the copy could not be refreshed.
export function forecastLoader(get=url=>fetch(url,{cache:'no-cache',signal:AbortSignal.timeout(15000)}),now=Date.now){
  let snapshot=null, checked=-Infinity, pending=null
  async function load(){
    try{
      const response=await get(URL_)
      if(!response.ok) throw Error('HTTP '+response.status)
      snapshot=parseForecast(await response.json())
      checked=now()
      return {snapshot,error:null}
    }catch(error){
      return {snapshot,error}
    }
  }
  return ()=>{
    if(snapshot && now()-checked<RECHECK) return Promise.resolve({snapshot,error:null})
    return pending??=load().finally(()=>{pending=null})
  }
}
export const loadForecast=forecastLoader()

export const localDate=(timezone,now=Date.now())=>{
  const part=Object.fromEntries(new Intl.DateTimeFormat('en-US',{timeZone:timezone,year:'numeric',month:'2-digit',day:'2-digit'})
    .formatToParts(now).map(p=>[p.type,p.value]))
  return `${part.year}-${part.month}-${part.day}`
}

// Up to seven days from the city's own local today. The file holds more, for scoring whole weeks. Status is ready, expired or missing.
export function cityForecast(snapshot,name,now=Date.now()){
  const city=snapshot&&Object.hasOwn(snapshot.cities,name)?snapshot.cities[name]:null
  if(!city?.days?.length) return {status:'missing',days:[]}
  let today
  try{today=localDate(city.timezone,now)}catch{return {status:'missing',days:[]}}
  const days=city.days.filter(day=>day.date>=today).slice(0,7)
  return {status:days.length?'ready':'expired',days,today,timezone:city.timezone}
}

export function freshness(snapshot,now=Date.now()){
  const age=Math.max(0,now-Date.parse(snapshot.fetchedAt)), hours=Math.floor(age/HOUR)
  const count=(n,unit)=>`${n} ${unit}${n===1?'':'s'} ago`
  return {stale:age>STALE_AFTER,label:hours<1?'less than an hour ago':hours<48?count(hours,'hour'):count(Math.floor(hours/24),'day')}
}

// WMO weather codes: the most severe weather expected that day.
const CODES=[
  [[0],'Clear','sun'],[[1],'Mostly clear','sun'],[[2],'Partly cloudy','partly'],[[3],'Overcast','cloud'],[[45,48],'Fog','fog'],
  [[51,53,55],'Drizzle','rain'],[[56,57],'Freezing drizzle','ice'],[[61],'Light rain','rain'],[[63],'Rain','rain'],[[65],'Heavy rain','rain'],
  [[66,67],'Freezing rain','ice'],[[71],'Light snow','snow'],[[73],'Snow','snow'],[[75],'Heavy snow','snow'],[[77],'Snow grains','snow'],
  [[80,81],'Showers','rain'],[[82],'Heavy showers','rain'],[[85],'Snow showers','snow'],[[86],'Heavy snow showers','snow'],
  [[95],'Thunderstorms','storm'],[[96,99],'Thunderstorms with hail','storm'],
]
export function condition(code){
  const [,label,icon]=CODES.find(([codes])=>codes.includes(code))??[null,'Conditions unavailable',null]
  return {label,icon}
}
