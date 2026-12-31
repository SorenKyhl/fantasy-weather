// Local-only, read-only viewer for the offline proofs. No app sources,
// directory listings, original captures or links outside the media tree.
import { createServer } from 'node:http'
import { createReadStream, existsSync, readdirSync, statSync } from 'node:fs'
import { homedir } from 'node:os'
import { extname, join, relative, resolve } from 'node:path'

const root = resolve(process.env.CAST_MEDIA ?? join(homedir(), 'orchestrate/fantasy-weather/media/cast'), 'studio')
const host = process.env.HOST ?? '127.0.0.1'
const port = Number(process.env.PORT ?? 4359)
const types = new Map([
  ['.html', 'text/html; charset=utf-8'], ['.md', 'text/plain; charset=utf-8'],
  ['.json', 'application/json'], ['.mp4', 'video/mp4'], ['.png', 'image/png'],
])
if (!existsSync(join(root, 'verified.json'))) throw Error('Run verify.py --complete and gallery.py first')

// Freeze the file list at startup. Never interpret a request as a disk path.
const files = new Map()
function index(dir) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith('.') || entry.isSymbolicLink()) continue
    const path = join(dir, entry.name)
    if (entry.isDirectory()) { index(path); continue }
    const type = types.get(extname(path))
    if (type && entry.isFile() && entry.name !== 'mesh.json')
      files.set('/' + relative(root, path), { path, type })
  }
}
index(root)
if (!files.has('/index.html')) throw Error('Missing studio gallery')
files.set('/', files.get('/index.html'))

// Safari probes videos with a short byte range, then requests the part it needs.
function interval(value, size) {
  const match = /^bytes=(\d*)-(\d*)$/.exec(value)
  if (!match || !(match[1] || match[2])) return
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]))
  const end = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1
  if (start <= end && end < size) return { start, end }
}

createServer((req, res) => {
  const peer = req.socket.remoteAddress?.replace(/^::ffff:/, '') ?? ''
  if (!/^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(peer))
    return res.writeHead(403).end()
  if (!['GET', 'HEAD'].includes(req.method))
    return res.writeHead(405, { Allow: 'GET, HEAD' }).end()
  const file = files.get(req.url.split('?')[0])
  if (!file) return res.writeHead(404).end()
  const stat = statSync(file.path, { throwIfNoEntry: false })
  if (!stat?.isFile()) return res.writeHead(404).end()
  const size = stat.size
  const headers = {
    'Content-Type': file.type,
    'Accept-Ranges': 'bytes',
    'Cache-Control': 'private, no-cache',
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'",
    'Cross-Origin-Resource-Policy': 'same-origin',
    'Referrer-Policy': 'no-referrer',
  }
  const part = req.headers.range ? interval(req.headers.range, size) : null
  if (req.headers.range && !part)
    return res.writeHead(416, { 'Content-Range': 'bytes */' + size }).end()
  if (part) headers['Content-Range'] = 'bytes ' + part.start + '-' + part.end + '/' + size
  headers['Content-Length'] = part ? part.end - part.start + 1 : size
  res.writeHead(part ? 206 : 200, headers)
  if (req.method === 'HEAD') return res.end()
  const input = createReadStream(file.path, part ?? {})
  input.on('error', () => res.destroy())
  res.on('close', () => input.destroy())
  input.pipe(res)
}).listen(port, host, () => console.log('Cast studio', process.pid, host, port, files.size - 1, 'proof files'))
