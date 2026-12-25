import { createServer } from 'node:http'
import { readFileSync } from 'node:fs'
import { randomBytes, createHash } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { chatSeat, chatStore } from './chat.js'
import { create, move, view } from './league.js'

const db = new DatabaseSync(process.env.DB_PATH || 'league.sqlite')
db.exec('CREATE TABLE IF NOT EXISTS rooms (id TEXT PRIMARY KEY, revision INTEGER, data TEXT)')
const chat = chatStore(db)
const read = db.prepare('SELECT revision,data FROM rooms WHERE id=?')
const insert = db.prepare('INSERT INTO rooms VALUES (?,0,?)')
const save = db.prepare('UPDATE rooms SET revision=revision+1,data=? WHERE id=? AND revision=?')
const files = new Map([['/','text/html'],['/app.js','text/javascript'],['/cities.js','text/javascript'],['/demo.js','text/javascript'],['/team.js','text/javascript'],['/identity.js','text/javascript'],['/league.js','text/javascript'],['/activity.js','text/javascript'],['/drawer.js','text/javascript'],['/profile.js','text/javascript'],['/explorer.js','text/javascript'],['/map.js','text/javascript'],['/news.js','text/javascript'],['/notifications.js','text/javascript'],['/us-map.js','text/javascript'],['/style.css','text/css']])
files.set('/chat.js','text/javascript')
files.set('/chat.css','text/css')
files.set('/data/weather-weekly.json','application/json')
files.set('/data/weather-live.json','application/json')
files.set('/data/weather-forecast.json','application/json')
for(const file of ['/forecast.js','/forecast-points.js','/forecast-card.js','/forecast-view.js']) files.set(file,'text/javascript')
for(const file of ['index','config','methods','positions','replay','live']) files.set('/scoring/'+file+'.js','text/javascript')
const port = Number(process.env.PORT || 3000)
const host = process.env.HOST || '127.0.0.1'
const server=createServer(async (req,res) => {
  res.setHeader('Cache-Control','no-store')
  res.setHeader('Referrer-Policy','no-referrer')
  res.setHeader('Content-Security-Policy',"default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'")
  const [path]=req.url.split('?')
  if (req.method==='GET' && files.has(path)) {
    res.setHeader('Content-Type',files.get(path)+'; charset=utf-8')
    return res.end(readFileSync(new URL('./public'+(path==='/'?'/index.html':path),import.meta.url)))
  }
  const route = req.url.match(/^\/api\/rooms(?:\/([a-f0-9]{32})(\/chat(?:\?after=(\d{1,15}))?)?)?$/)
  if (!route || !['GET','POST'].includes(req.method)) return res.writeHead(404).end()
  res.setHeader('Content-Type','application/json')
  const token = req.headers.authorization || ''
  if (!/^Bearer [a-f0-9]{64}$/.test(token)) return res.writeHead(401).end()
  const key = createHash('sha256').update(token).digest('hex')
  let id = route[1]
  try {
    let action
    if (req.method==='POST') {
      if (req.headers['content-type']!=='application/json') return res.writeHead(403).end()
      let body=''
      req.setEncoding('utf8')
      for await (const chunk of req) {
        body+=chunk
        if (body.length>4096) return res.writeHead(413).end()
      }
      action=JSON.parse(body)
      if (!action?.type) throw Error('Missing action.')
    }
    if (!id && action?.type==='create') {
      id=randomBytes(16).toString('hex')
      insert.run(id,JSON.stringify(create(action,key)))
    } else {
      const row=id && read.get(id)
      if (!row) return res.writeHead(404).end()
      if (route[2]) {
        const game=JSON.parse(row.data), seat=chatSeat(game,key)
        if (seat<0) return res.writeHead(403).end()
        if (action) chat.post(id,seat,action)
        return res.end(JSON.stringify({messages:chat.since(id,game.teams,Number(route[3]??0))}))
      }
      if (action) {
        if (action.revision!==row.revision && action.type!=='join') return res.writeHead(409).end()
        const game=JSON.parse(row.data)
        move(game,action,key)
        if (!save.run(JSON.stringify(game),id,row.revision).changes) return res.writeHead(409).end()
      }
    }
    const {revision,data}=read.get(id)
    res.end(JSON.stringify({...view(JSON.parse(data),key),id,revision}))
  } catch (error) {
    res.writeHead(400).end(JSON.stringify({error:error.message}))
  }
}).listen(port,host,()=>console.log('Fantasy Weather at http://'+host+':'+server.address().port))
