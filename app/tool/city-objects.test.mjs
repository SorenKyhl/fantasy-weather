import assert from 'node:assert/strict'
import {readFile, readdir} from 'node:fs/promises'
import test from 'node:test'

const file = path => new URL('../' + path, import.meta.url)
const text = path => readFile(file(path), 'utf8')

test('each city has one native model, a stable scorer ID and three row sizes', async () => {
  const source = await text('lib/globe/city.dart')
  const cities = [...source.matchAll(/City(?:\.opponent|\.neutral)?\('([^']+)', '[A-Z]{2}', [\d.-]+, [\d.-]+\)/g)]
    .map(m => m[1])
  const ids = cities.map(city => city.toLowerCase().replace(/[^a-z0-9]+/g, '-'))
  const gallery = [...(await text('tool/preview.html')).matchAll(/alt="([^"]+) at 96, 44 and 28 points"/g)]
    .flatMap(m => m[1].split(', '))
  assert.deepEqual(gallery, [...cities].sort())
  const mobile = [...(await text('lib/globe/cast.dart')).matchAll(/^  (city\w+)\('([a-z-]+)'\)/gm)]
  const swift = (await text('ios/Runner/CastAnchor.swift')).split('// City models')[1].split('// End city models')[0]
  const names = mobile.map(m => m[1])
  assert.equal(ids.length, 72)
  assert.deepEqual(mobile.map(m => m[2]), ids)
  const inventory = [...(await text('docs/city-objects.md')).matchAll(/^\| [^|]+ \| `([a-z-]+)` \| [^|]+ \| (D1 reference|accepted) \|$/gm)]
  assert.deepEqual(inventory.map(m => m[1]), ids)
  assert.equal(inventory.filter(m => m[2] === 'D1 reference').length, 8)
  assert.equal(inventory.filter(m => m[2] === 'accepted').length, 64)
  assert.equal(new Set(names).size, names.length)
  assert.deepEqual(swift.match(/\bcity\w+/g), names)
  const files = await readdir(file('assets/cast'))
  assert.ok(!files.some(asset => asset.includes('Island')))
  const expected = names.flatMap(name => ['.cast', '.webp', '-28.webp', '-44.webp'].map(ext => name + ext))
  assert.deepEqual(files.filter(f => f.startsWith('city')).sort(), expected.sort())
  for (const name of names) {
    for (const [extension, width] of [['.webp', 288], ['-44.webp', 132], ['-28.webp', 84]]) {
      const bytes = await readFile(file('assets/cast/' + name + extension))
      assert.equal(bytes.toString('ascii', 8, 16), 'WEBPVP8X', name)
      assert.ok(bytes[20] & 0x10, name + ' needs alpha')
      assert.equal(bytes.readUIntLE(24, 3) + 1, width)
      assert.equal(bytes.readUIntLE(27, 3) + 1, width)
    }
  }
})
