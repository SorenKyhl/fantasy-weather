import {readFileSync,writeFileSync,copyFileSync,mkdirSync} from 'node:fs'
const read=f=>readFileSync('public/'+f,'utf8')
for(const dir of ['data','scoring']) mkdirSync('docs/'+dir,{recursive:true})
for(const file of ['cities.js','team.js','demo.js','explorer.js','map.js','us-map.js','forecast.js','forecast-card.js','forecast-view.js','style.css','data/weather-weekly.json','data/weather-live.json','data/weather-forecast.json',
  ...['index','config','methods','positions','replay','live'].map(name=>'scoring/'+name+'.js')]){
  copyFileSync('public/'+file,'docs/'+file)
}
const html=read('index.html').split('<select')[0].replace('href="/style.css"','href="./style.css"')
const helpers=read('app.js').split('function notify')[0]
writeFileSync('docs/index.html',html+`</nav></header><main>Loading NOAA weather history…</main>
<script type="module">
${helpers}
try {
  const {showDemo}=await import('./demo.js')
  showDemo(main,{art,icon,colors})
} catch(error) {
  main.textContent='Could not load the replay. '+error.message
}
</script></html>\n`)
