import {readFileSync,writeFileSync} from 'node:fs'
const read=f=>readFileSync('public/'+f,'utf8')
const html=read('index.html').split('<select')[0].replace('<link rel="stylesheet" href="/style.css">',()=>'<style>'+read('style.css')+'</style>')+'</nav></header><main></main><script>'+read('app.js').split('function notify')[0]+read('cities.js').replace('export ','')+read('demo.js').split('\n').slice(1).join('\n').replaceAll('export ','')+'\nshowDemo(main,{art,icon,colors},location.hash===\'#players\'?\'Players\':\'Matchups\')</script>'
writeFileSync('docs/index.html',html)
