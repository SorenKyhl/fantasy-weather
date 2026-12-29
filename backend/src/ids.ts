import {randomBytes} from 'node:crypto'

// UUIDv7: 48 bits of Unix milliseconds, then random bits. Ids sort by creation time,
// so /events reads in order without an index on created_at.
export function uuidv7(now: Date = new Date()): string {
  const b = randomBytes(16)
  b.writeUIntBE(now.getTime(), 0, 6)
  b[6] = (b[6]! & 0x0f) | 0x70
  b[8] = (b[8]! & 0x3f) | 0x80
  const h = b.toString('hex')
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`
}

// No 0, O, 1 or I: a person reads this aloud from a screenshot.
const REF_ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'

// R-XXXXXXXX. The server mints these; clients mint C- refs in the same shape.
export function newErrorRef(): string {
  return 'R-' + Array.from(randomBytes(8), x => REF_ALPHABET[x % 32]).join('')
}

const refPattern = (prefix: string) => `^${prefix}-[${REF_ALPHABET}]{8}$`
export const ERROR_REF_PATTERN = refPattern('R')
export const CLIENT_REF_PATTERN = refPattern('C')
