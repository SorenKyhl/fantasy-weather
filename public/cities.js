export const catalog = [
  'Buffalo|NY|Lakes|snow','Denver|CO|Mountain|peak','Miami|FL|Coastal|sea','Portland|OR|Pacific|forest',
  'Phoenix|AZ|Desert|sun','Chicago|IL|Lakes|sea','Boston|MA|Coastal|sea','Minneapolis|MN|Plains|snow',
  'Seattle|WA|Pacific|forest','San Antonio|TX|Plains|sun','Salt Lake City|UT|Mountain|peak','Atlanta|GA|Inland|forest',
  'New Orleans|LA|Coastal|sea','Fargo|ND|Plains|snow','Las Vegas|NV|Desert|sun','Pittsburgh|PA|Inland|forest',
  'San Francisco|CA|Pacific|sea','Detroit|MI|Lakes|snow','Nashville|TN|Inland|forest','Boise|ID|Mountain|peak',
  'Cleveland|OH|Lakes|snow','Albuquerque|NM|Desert|sun','New York|NY|Coastal|sea','Kansas City|MO|Plains|forest',
  'Los Angeles|CA|Pacific|sea','Raleigh|NC|Inland|forest','Houston|TX|Coastal|sea','Billings|MT|Mountain|peak',
  'Omaha|NE|Plains|snow','Spokane|WA|Inland|forest','Tampa|FL|Coastal|sea','El Paso|TX|Desert|sun',
  'Milwaukee|WI|Lakes|snow','Philadelphia|PA|Inland|forest','Dallas|TX|Plains|sun','San Diego|CA|Pacific|sea',
  'Burlington|VT|Inland|snow','Cheyenne|WY|Mountain|peak','Charleston|SC|Coastal|sea','St. Louis|MO|Inland|forest',
  'Syracuse|NY|Lakes|snow','Rochester|NY|Lakes|snow','Erie|PA|Lakes|snow','Duluth|MN|Lakes|snow',
  'Sioux Falls|SD|Plains|snow','Indianapolis|IN|Inland|forest','Columbus|OH|Inland|forest','Washington|DC|Coastal|sea',
  'Caribou|ME|Inland|snow','Charlotte|NC|Inland|forest','Memphis|TN|Inland|forest','Jacksonville|FL|Coastal|sea',
  'Mobile|AL|Coastal|sea','Austin|TX|Plains|sun','Oklahoma City|OK|Plains|sun','Tucson|AZ|Desert|sun',
  'Reno|NV|Mountain|peak','Sacramento|CA|Inland|sun','Anchorage|AK|Mountain|peak','Fairbanks|AK|Inland|snow',
  'Juneau|AK|Coastal|snow','Honolulu|HI|Pacific|sea','Savannah|GA|Coastal|sea','Orlando|FL|Inland|sun',
  'Richmond|VA|Inland|forest','Birmingham|AL|Inland|forest','Tulsa|OK|Plains|sun','Bangor|ME|Inland|snow',
  'Madison|WI|Lakes|snow','Des Moines|IA|Plains|snow','Louisville|KY|Inland|forest','Cincinnati|OH|Inland|forest'
].map(row => {
  const [name,state,region,art] = row.split('|')
  return {name,state,region,art}
})

export const slots=['Rainfall 1','Rainfall 2','Snowfall 1','Snowfall 2','Temperature 1','Temperature 2','Flex','Bench']
export const badges={
  Rainfall:['RAIN',1],Snowfall:['SNOW',3],Temperature:['TEMP',2],
  'Snow belt':['BELT',3],'Sun belt':['SUN',4],Flex:['FLEX',5],Bench:['BN',0]
}
export function badgeFor(slot){
  return badges[slot.replace(/ [12]$/,'')]
}
