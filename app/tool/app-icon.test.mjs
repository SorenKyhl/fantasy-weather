import test from 'node:test'
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'

test('the iOS catalog supplies an opaque RGB PNG at each requested scale', async () => {
  const catalog = new URL('../ios/Runner/Assets.xcassets/AppIcon.appiconset/', import.meta.url)
  const {images} = JSON.parse(await readFile(new URL('Contents.json', catalog), 'utf8'))
  assert.ok(images.some(i => i.idiom === 'ios-marketing' && i.size === '1024x1024' && i.scale === '1x'))
  for (const {filename, size, scale} of images) {
    const bytes = await readFile(new URL(filename, catalog))
    assert.equal(bytes.subarray(0, 8).toString('hex'), '89504e470d0a1a0a', filename)
    const [width, height] = size.split('x').map(n => Number(n) * parseInt(scale, 10))
    assert.equal(bytes.readUInt32BE(16), width, filename)
    assert.equal(bytes.readUInt32BE(20), height, filename)
    assert.equal(bytes[25], 2, filename + ' must use RGB without alpha')
    // Truecolor PNGs can also carry a transparent color key.
    for (let p = 8; p < bytes.length; p += 12 + bytes.readUInt32BE(p)) {
      assert.notEqual(bytes.toString('ascii', p + 4, p + 8), 'tRNS', filename)
    }
  }
})
