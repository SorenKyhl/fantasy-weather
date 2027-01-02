import {readFileSync,writeFileSync,copyFileSync,mkdirSync} from 'node:fs'
const read=f=>readFileSync('public/'+f,'utf8')
for(const dir of ['data','scoring']) mkdirSync('docs/'+dir,{recursive:true})
for(const file of ['scoring-feed.js','live-now.js','cities.js','team.js','identity.js','league.js','activity.js','drawer.js','profile.js','demo.js','explorer.js','map.js','news.js','notifications.js','projection.js','us-map.js','forecast.js','forecast-points.js','forecast-card.js','forecast-view.js','sources.js','style.css','favicon.ico','favicon.svg','apple-touch-icon.png','data/weather-weekly.json','data/weather-live.json','data/weather-forecast.json',
  ...['index','config','methods','positions','replay','live','expected'].map(name=>'scoring/'+name+'.js')]){
  copyFileSync('public/'+file,'docs/'+file)
}
const page=read('index.html')
const gear=page.match(/<button id="settings".*?<\/button>/s)[0]
const html=page.split('<div class="league-picker"')[0].replace('href="/style.css"','href="./style.css"')
const helpers=read('app.js').split('function notify')[0]
writeFileSync('docs/index.html',html+'<div class="league-picker static">Fisher Hall</div>'+gear+`</nav></header><main>Loading NOAA weather history…</main>
<script type="module">
${helpers}
try {
  const {showDemo}=await import('./demo.js')
  showDemo(main,{art,icon,colors})
} catch(error) {
  main.textContent='Could not load the replay. '+error.message
}
</script></html>\n`)
