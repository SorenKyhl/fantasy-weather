// The little of PNG that the radar conversion needs: 8-bit pictures in, 8-bit grayscale
// out. Node's zlib does the compression; nothing here is a dependency.

import {crc32, deflateSync, inflateSync} from 'node:zlib'

const SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
// Bytes per pixel by colour type: gray, RGB, palette, gray+alpha, RGBA.
const CHANNELS: Record<number, number> = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}

// Decodes to straight (not premultiplied) RGBA, 4 bytes a pixel, rows from the top.
export function decodeRgba(png: Uint8Array): {width: number; height: number; rgba: Uint8Array} {
  const data = Buffer.from(png.buffer, png.byteOffset, png.byteLength)
  if (!data.subarray(0, 8).equals(SIGNATURE)) throw Error('Not a PNG file')
  let width = 0, height = 0, type = -1, palette: Buffer | null = null, alphas: Buffer | null = null
  const idat: Buffer[] = []
  for (let at = 8; at + 12 <= data.length;) {
    const length = data.readUInt32BE(at), kind = data.toString('latin1', at + 4, at + 8), body = data.subarray(at + 8, at + 8 + length)
    if (kind === 'IHDR') {
      width = body.readUInt32BE(0); height = body.readUInt32BE(4); type = body[9]!
      if (body[8] !== 8 || !(type in CHANNELS) || body[12] !== 0) throw Error(`PNG of a kind this decoder does not read (depth ${body[8]}, colour type ${type}, interlace ${body[12]})`)
    } else if (kind === 'PLTE') palette = body
    else if (kind === 'tRNS') alphas = body
    else if (kind === 'IDAT') idat.push(body)
    at += 12 + length
  }
  const channels = CHANNELS[type]
  if (!channels || !width || !height || width * height > 16_777_216) throw Error('PNG without a usable header')
  const stride = width * channels, raw = inflateSync(Buffer.concat(idat))
  if (raw.length !== (stride + 1) * height) throw Error('PNG data of the wrong length')
  // Undo the row filters in place.
  const rows = Buffer.alloc(stride * height)
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)]!, from = y * (stride + 1) + 1, to = y * stride
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? rows[to + x - channels]! : 0, b = y ? rows[to + x - stride]! : 0, c = x >= channels && y ? rows[to + x - stride - channels]! : 0
      let predicted = 0
      if (filter === 1) predicted = a
      else if (filter === 2) predicted = b
      else if (filter === 3) predicted = (a + b) >> 1
      else if (filter === 4) {
        const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c)
        predicted = pa <= pb && pa <= pc ? a : pb <= pc ? b : c
      } else if (filter !== 0) throw Error(`PNG row filter ${filter}`)
      rows[to + x] = (raw[from + x]! + predicted) & 255
    }
  }
  const rgba = new Uint8Array(width * height * 4)
  for (let i = 0; i < width * height; i++) {
    const p = i * channels
    if (type === 6) rgba.set(rows.subarray(p, p + 4), i * 4)
    else if (type === 2) rgba.set([rows[p]!, rows[p + 1]!, rows[p + 2]!, 255], i * 4)
    else if (type === 3) {
      const entry = rows[p]!
      if (!palette || entry * 3 + 2 >= palette.length) throw Error('PNG palette entry out of range')
      rgba.set([palette[entry * 3]!, palette[entry * 3 + 1]!, palette[entry * 3 + 2]!, alphas?.[entry] ?? 255], i * 4)
    } else rgba.set([rows[p]!, rows[p]!, rows[p]!, type === 4 ? rows[p + 1]! : 255], i * 4)
  }
  return {width, height, rgba}
}

function chunk(kind: string, body: Buffer): Buffer {
  const out = Buffer.alloc(12 + body.length)
  out.writeUInt32BE(body.length, 0)
  out.write(kind, 4, 'latin1')
  body.copy(out, 8)
  out.writeUInt32BE(crc32(out.subarray(4, 8 + body.length)), 8 + body.length)
  return out
}

// One channel, 8 bits, no palette, alpha, gamma or colour profile: the bytes are the values.
export function encodeGray(width: number, height: number, gray: Uint8Array): Uint8Array {
  if (gray.length !== width * height) throw Error('Gray picture of the wrong length')
  const header = Buffer.alloc(13)
  header.writeUInt32BE(width, 0)
  header.writeUInt32BE(height, 4)
  header[8] = 8 // bit depth; colour type, compression, filter and interlace stay 0
  const raw = Buffer.alloc((width + 1) * height)
  for (let y = 0; y < height; y++) raw.set(gray.subarray(y * width, (y + 1) * width), y * (width + 1) + 1)
  return Buffer.concat([SIGNATURE, chunk('IHDR', header), chunk('IDAT', deflateSync(raw, {level: 9})), chunk('IEND', Buffer.alloc(0))])
}
