// Serve only the public sample plates and comparison statistics. Keep the
// scripts, simulator logs, launch arguments and native reports off the LAN.
import { createServer } from 'node:http';
import { createReadStream, existsSync, readFileSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('.', import.meta.url));
const app = join(root, '../../../app');
const media = process.env.GLOBE_MEDIA || join(homedir(), 'orchestrate/fantasy-weather/media/android');
const routes = new Map();
function allow(url, path, type = 'image/png') {
  routes.set(url, { path, type });
}
allow('/', join(root,'index.html'), 'text/html; charset=utf-8');
allow('/view.js', join(root,'view.js'), 'text/javascript; charset=utf-8');
allow('/style.css', join(root,'style.css'), 'text/css; charset=utf-8');
allow('/icon.png', join(app,'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'));
for (const font of ['Inter','Nunito']) {
  allow('/'+font+'.ttf', join(app,'assets/fonts',font+'.ttf'), 'font/ttf');
}
for (const group of ['camera','duel-motion']) {
  for (const hz of [60,120]) allow('/'+group+'/'+hz+'.png',join(media,group,String(hz),'android-curves.png'));
}

const { cases, builds } = JSON.parse(execFileSync('python3',['-c',
  'import json,parity; print(json.dumps(dict(cases=[(t["group"], t["id"], "game" if t.get("game") else "renderer") for t in parity.fixtures()], builds=parity.sources())))'
], {cwd:join(root,'..'), encoding:'utf8'}));
const sizes = new Map();
for (const [group, id] of cases) {
  const base = join(media,group,id);
  sizes.set(group,(sizes.get(group)||0)+1);
  allow('/sheets/'+group+'.png',join(media,group,'android-sheet.png'));
  for (const key of ['ios','android','android-error','android-pair']) {
    allow('/frames/'+id+'/'+key+'.png', join(base,key+'.png'));
  }
}
for (const [group,n] of sizes) {
  if (n<=12) continue;
  for (let page=1; page<=Math.ceil(n/12); page++) {
    allow('/sheets/'+group+'-'+page+'.png',join(media,group,'android-sheet-'+page+'.png'));
  }
}
function catalog() {
  const items = [];
  const sheets = new Map();
  for (const [group,id,kind] of cases) {
    const base = join(media,group,id);
    try {
      const measured = statSync(join(base,'android-diff.json')).mtimeMs;
      if (['spec.json','ios.png','android.png'].some(name => statSync(join(base,name)).mtimeMs>measured)
          || ['android-pair.png','android-error.png'].some(name => statSync(join(base,name)).mtimeMs<measured)) continue;
      const data = JSON.parse(readFileSync(join(base,'android-diff.json'),'utf8'));
      if (id !== data.id || data.platform !== 'android') continue;
      // Read timing from the recorded input, including when a previous
      // build is visible during a sweep. Serve no raw specs or app logs.
      const {env={}} = JSON.parse(readFileSync(join(base,'spec.json'),'utf8'));
      const reduced = env.CAST_REDUCED===1;
      const phase = !reduced && Number.isFinite(env.CAST_TIME) ? env.CAST_TIME : null;
      const {whole,detail,anchorMaxPoints,contextOnly,verified} = data;
      const current = data.source===builds[kind];
      if (!sheets.has(group)) {
        let batch=[];
        try { batch=JSON.parse(readFileSync(join(media,group,'android-metrics.json'),'utf8')); }
        catch { /* A full sheet is only available after the last case. */ }
        sheets.set(group,batch);
      }
      const batch = sheets.get(group);
      const index = batch.findIndex(v=>v.id===id && v.capture===data.capture);
      const sheet = index>=0 && batch.length===sizes.get(group) && existsSync(join(media,group,'android-sheet.png'));
      const part = Math.floor(index/12)+1;
      const page = sheet && batch.length>12 && existsSync(join(media,group,'android-sheet-'+part+'.png')) ? part : null;
      // Only public numeric timing is exposed. Local slot names and raw
      // channel messages stay with the captures on the workstation.
      const contactTicks = verified && Array.isArray(data.contactTicks) &&
        data.contactTicks.every(n=>Number.isInteger(n) && n>=0 && n<=12000) ? data.contactTicks : null;
      items.push({id,group,whole,detail,anchorMaxPoints,contextOnly,verified,current,sheet,page,reduced,phase,contactTicks});
    } catch { /* The next refresh will pick up any in-progress pair. */ }
  }
  return JSON.stringify(items);
}
const server = createServer((req,res) => {
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Referrer-Policy','no-referrer');
  res.setHeader('Content-Security-Policy',"default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'; object-src 'none'");
  res.setHeader('Cache-Control','no-cache');
  if (req.method !== 'GET' && req.method !== 'HEAD') return res.writeHead(405).end();
  if (req.url === '/index.json') {
    res.setHeader('Content-Type','application/json');
    return res.end(catalog());
  }
  const asset = routes.get(req.url);
  if (!asset || !existsSync(asset.path)) return res.writeHead(404).end();
  const info = statSync(asset.path);
  const tag = '"' + info.mtimeMs + '-' + info.size + '"';
  res.setHeader('ETag',tag);
  if (req.headers['if-none-match']===tag) return res.writeHead(304).end();
  res.writeHead(200,{'Content-Type':asset.type,'Content-Length':info.size});
  if (req.method==='HEAD') return res.end();
  createReadStream(asset.path).on('error',()=>res.destroy()).pipe(res);
});
server.listen(Number(process.env.PORT||4862), process.env.HOST||'127.0.0.1', () => {
  console.log('Globe comparisons on port',server.address().port,'PID',process.pid);
});
