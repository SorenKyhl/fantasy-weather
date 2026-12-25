import {readFileSync,writeFileSync,copyFileSync,mkdirSync} from 'node:fs'
const read=f=>readFileSync('public/'+f,'utf8')
for(const dir of ['data','scoring']) mkdirSync('docs/'+dir,{recursive:true})
for(const file of ['draft-board.js','draft-room.js','draft.css','practice.js','cities.js','team.js','identity.js','league.js','activity.js','drawer.js','profile.js','demo.js','explorer.js','map.js','news.js','notifications.js','us-map.js','forecast.js','forecast-points.js','forecast-card.js','forecast-view.js','style.css','data/weather-weekly.json','data/weather-live.json','data/weather-forecast.json',
  ...['index','config','methods','positions','replay','live'].map(name=>'scoring/'+name+'.js')]){
  copyFileSync('public/'+file,'docs/'+file)
}
const page=read('index.html')
const gear=page.match(/<button id="settings".*?<\/button>/s)[0]
const html=page.split('<select')[0].replaceAll('href="/','href="./')
const helpers=read('app.js').split('function notify')[0]
writeFileSync('docs/index.html',html+'<a class="practice-link" href="./practice.html" aria-label="Practice draft">Practice<span> draft</span></a>'+gear+`</nav></header><main>Loading NOAA weather history…</main>
<script type="module">
${helpers}
try {
  const {showDemo}=await import('./demo.js')
  showDemo(main,{art,icon,colors})
} catch(error) {
  main.textContent='Could not load the replay. '+error.message
}
</script></html>\n`)

// Reuse the server's pure draft rules with the static site's catalog.
writeFileSync('docs/draft-engine.js',readFileSync('league.js','utf8').replace('./public/cities.js','./cities.js'))
writeFileSync('docs/practice.html',html+`<a class="practice-link" href="./index.html">Back to demo</a>
</nav></header><div id="draft-turn" class="draft-sr" role="status" aria-atomic="true"></div><main><section class="join"><h1>Practice draft</h1>
<form><label>Your team<input name="team" required maxlength="32"></label>
<label>Managers<select name="size"><option>2</option><option selected>4</option><option>6</option><option>8</option></select></label>
<p>Draft against bots. Reloading clears this practice room.</p>
<button>Start draft</button></form></section></main>
<script type="module">
${helpers}
import {practice} from './practice.js'
import * as rules from './draft-engine.js'
practice(main,{art,icon,colors,esc},rules)
</script></html>\n`)
