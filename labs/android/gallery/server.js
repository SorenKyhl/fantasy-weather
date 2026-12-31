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
for (const hz of [60,120]) allow('/camera/'+hz+'.png',join(media,'camera',String(hz),'android-curves.png'));

const cases = JSON.parse(execFileSync('python3',['-c',
  'import json,parity; print(json.dumps([(t["group"],t["id"]) for t in parity.fixtures()]))'
], {cwd:join(root,'..'), encoding:'utf8'}));
for (const [group, id] of cases) {
  const base = join(media,group,id);
  allow('/sheets/'+group+'.png',join(media,group,'android-sheet.png'));
  for (const key of ['ios','android','android-error','android-pair']) {
    allow('/frames/'+id+'/'+key+'.png', join(base,key+'.png'));
  }
}
function catalog() {
  const items = [];
  for (const [group,id] of cases) {
    const base = join(media,group,id);
    if (!['ios.png','android.png','android-diff.json','android-pair.png','android-error.png']
         .every(name => existsSync(join(base,name)))) continue;
    try {
      const data = JSON.parse(readFileSync(join(base,'android-diff.json'),'utf8'));
      if (id !== data.id || data.platform !== 'android') continue;
      const {whole,detail,anchorMaxPoints,contextOnly,verified} = data;
      const sheet = existsSync(join(media,group,'android-sheet.png'));
      items.push({id,group,whole,detail,anchorMaxPoints,contextOnly,verified,sheet});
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
