// The invite link host (backend/hosting). Apple and Google read two small files from it
// to decide whether a tap on an invite link opens the app. A wrong id, path or content
// type there fails in silence: the link just opens the browser.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {newInviteCode} from '../../src/game.ts'

const read = (path: string) => readFileSync(new URL(`../../hosting/${path}`, import.meta.url), 'utf8')
const config = JSON.parse(read('config.json')) as {rewrites: {glob: string; path: string}[]; headers: {glob: string; headers: Record<string, string>}[]}

test('Apple is told that the app opens /j/ links, and gets JSON without a redirect', () => {
  const file = JSON.parse(read('public/.well-known/apple-app-site-association'))
  assert.deepEqual(file.applinks.details, [{appIDs: ['7JTEG44RSW.com.mcmackmedia.fantasysnowfall'], components: [{'/': '/j/*', comment: 'An invite link: /j/<invite code>'}]}])
  // The file has no extension, so the host must be told its type. No rewrite touches it.
  const header = config.headers.find(h => h.glob === '/.well-known/apple-app-site-association')
  assert.equal(header?.headers['Content-Type'], 'application/json')
  assert.deepEqual(config.rewrites, [{glob: '/j/**', path: '/j.html'}])
})

test('Google is told which Android app, signed with which key, opens the links', () => {
  const [statement] = JSON.parse(read('public/.well-known/assetlinks.json'))
  assert.deepEqual(statement.relation, ['delegate_permission/common.handle_all_urls'])
  assert.equal(statement.target.package_name, 'com.mcmackmedia.fantasysnowfall')
  for (const print of statement.target.sha256_cert_fingerprints) assert.match(print, /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/)
})

test('the invite page shows the code and asks no server about it', () => {
  // A page that looked a code up would tell anyone which codes are real.
  const page = read('public/j.html'), script = read('public/j.js')
  assert.doesNotMatch(script, /fetch|XMLHttpRequest|WebSocket|sendBeacon|import\(/)
  assert.doesNotMatch(page + script, /https?:\/\//) // nothing is loaded from another host
  assert.doesNotMatch(script, /innerHTML|document\.write|eval\(/) // the code comes from the address: text only
  for (const tag of ['og:title', 'og:description', 'og:type', 'twitter:card', 'twitter:title']) assert.ok(page.includes(`"${tag}"`), tag)
  // The page accepts exactly the codes the API makes.
  const shape = new RegExp(/test\(typed\)/.test(script) ? script.match(/const code = \/(.+?)\/\.test/)![1]! : 'no pattern found')
  for (let i = 0; i < 200; i++) assert.match(newInviteCode(), shape)
  assert.doesNotMatch('ABCDE0', shape)
})

test('every page forbids scripts and pictures from other hosts', () => {
  const all = config.headers.find(h => h.glob === '**')!.headers
  assert.match(all['Content-Security-Policy']!, /default-src 'none'.*script-src 'self'/)
  // The invite code is in the address: it must not travel to the store in a Referer header.
  assert.equal(all['Referrer-Policy'], 'no-referrer')
})
