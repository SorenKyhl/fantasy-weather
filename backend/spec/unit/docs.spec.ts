// The documents are the contract for the app lane and the map for whoever reads the logs.
// A name that exists in the code and not in the documents is a record nobody can find.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync, readdirSync} from 'node:fs'

const read = (path: string) => readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8')
const source = readdirSync(new URL('../../src', import.meta.url)).map(f => read(`src/${f}`)).join('\n')
const found = (pattern: RegExp) => [...new Set([...source.matchAll(pattern)].map(m => m[1]!))].sort()

test('docs/events.md lists every event the server tracks', () => {
  const events = found(/'(server\.[a-z0-9_]+\.[a-z0-9_]+)'/g)
  assert.ok(events.length >= 14, `found only ${events.length} events: the pattern no longer matches the code`)
  const doc = read('docs/events.md')
  assert.deepEqual(events.filter(name => !doc.includes(`\`${name}\``)), [])
})

test('docs/events.md lists every log line name', () => {
  const names = found(/(?:\.info|\.warn|\.error|eachLeague|stop)\((?:deps, )?'([a-z0-9_.]+)'/g)
  assert.ok(names.length >= 14, `found only ${names.length} log names: the pattern no longer matches the code`)
  const doc = read('docs/events.md')
  assert.deepEqual(names.filter(name => !doc.includes(`\`${name}\``)), [])
})

test('docs/flutter-contract.md lists every error code the API can answer with', () => {
  const codes = found(/new AppError\(\s*\d+,\s*'([a-z_]+\/[a-z_]+)'/g)
  assert.ok(codes.length >= 25, `found only ${codes.length} codes: the pattern no longer matches the code`)
  const doc = read('docs/flutter-contract.md')
  assert.deepEqual(codes.filter(code => !doc.includes(`\`${code}\``)), [])
})

test('the six documents exist', () => {
  for (const name of ['architecture', 'data-model', 'events', 'runbook', 'deploy', 'flutter-contract']) assert.ok(read(`docs/${name}.md`).length > 500, name)
})
