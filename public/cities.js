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
  'Burlington|VT|Inland|snow','Jackson|WY|Mountain|peak','Charleston|SC|Coastal|sea','St. Louis|MO|Inland|forest'
].map(row => {
  const [name,state,region,art] = row.split('|')
  return {name,state,region,art}
})
