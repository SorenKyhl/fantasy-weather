// The radar picture is converted on the server so that the phone can use its bytes as they
// are. The app's renderer and this conversion must agree to the bit, or every phone shows
// a radar that is subtly wrong with nothing to notice it by.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {readFileSync} from 'node:fs'
import {decodeRgba, encodeGray} from '../../src/png.ts'
import {gribValidTime, latestTime, radarIntensity} from '../../src/weather_maps.ts'

const sample = (name: string) => readFileSync(new URL(`../../../app/assets/weather/${name}`, import.meta.url))

test('the radar conversion gives the bytes that the iOS renderer makes from the same picture', () => {
  // Lane globe's numbers from the iOS code, for the sample that ships in the app.
  const gray = radarIntensity(sample('radar.png'), 2048, 1024)
  assert.equal(gray.filter(v => v !== 0).length, 95_452)
  assert.equal(createHash('sha256').update(gray).digest('hex'), '48cf39de6ceec1f4d1bb3b2b468820d4fecc421047e4246e95146473b0b8b760')
  // What the phone downloads decodes back to exactly those bytes, and is far smaller than NOAA's file.
  const png = encodeGray(2048, 1024, gray)
  const back = decodeRgba(png)
  assert.deepEqual(Buffer.from(back.rgba.filter((_, i) => i % 4 === 0)), Buffer.from(gray))
  assert.deepEqual([png[24], png[25]], [8, 0]) // 8 bits, grayscale: no palette, no alpha
  assert.ok(png.length < 100_000, `${png.length} bytes`)
})

test('a radar picture of another size is refused, not stretched', () => {
  assert.throws(() => radarIntensity(sample('radar.png'), 1024, 512), /2048 × 1024/)
  assert.throws(() => radarIntensity(Buffer.from('<ServiceExceptionReport/>'), 2048, 1024), /Not a PNG/)
})

test('the PNG reader reads the palette pictures that NOAA also sends', () => {
  // The lightning sample is a palette PNG with transparency; the radar could become one.
  const {width, height, rgba} = decodeRgba(sample('lightning.png'))
  assert.deepEqual([width, height, rgba.length], [2048, 1024, 2048 * 1024 * 4])
  assert.ok(rgba.some((v, i) => i % 4 === 3 && v === 0) && rgba.some((v, i) => i % 4 === 3 && v > 192), 'clear and active cells')
})

test('the observation time is the one the service names for that layer, not for its neighbour', () => {
  const list = `<Layer><Name>goes_longwave_imagery</Name><Title>x</Title><Dimension name="time" units="ISO8601" default="2026-12-27T20:03:00Z">2026-12-27T16:00:00.000Z/2026-12-27T20:03:00.000Z/PT5M</Dimension></Layer>
    <Layer><Name>global_longwave_imagery_mosaic</Name><Dimension units="ISO8601" default="2026-12-27T19:00:00.000Z" name="time">x</Dimension></Layer>`
  assert.equal(latestTime(list, 'goes_longwave_imagery').toISOString(), '2026-12-27T20:03:00.000Z')
  assert.equal(latestTime(list, 'global_longwave_imagery_mosaic').toISOString(), '2026-12-27T19:00:00.000Z')
  // No time is a failure of the run for that layer: a guess would be a wrong sky.
  assert.throws(() => latestTime(list, 'conus_bref_qcd'), /No observation time/)
  assert.throws(() => latestTime('<Layer><Name>conus_bref_qcd</Name><Dimension name="time" default="soon"/></Layer>', 'conus_bref_qcd'), /No observation time/)
})

test('the wind file itself says which time it is for', () => {
  // The app's sample: the 12 UTC run of December 27 with a 6 hour lead. The emulator serves this
  // file, and its manifest must say 18:00 of that day, or the app rejects the pair.
  assert.equal(gribValidTime(sample('wind.grib2')).toISOString(), '2026-12-27T18:00:00.000Z')
  assert.throws(() => gribValidTime(Buffer.from('GRIB, cut short')), /which time/)
})
