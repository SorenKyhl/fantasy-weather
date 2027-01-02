// League rules that need no database: names, the roster slots, the snake draft order and
// who plays whom. Ported from the prototype's league.js and public/demo.js.

import {AppError} from './errors.ts'
import {CITIES} from './cities.ts'
import type {SlotPosition} from './scoring.ts'
import {randomInt} from 'node:crypto'

// 72 cities hold eight teams of eight, with a roster's worth left for swaps.
export const LEAGUE_SIZE_MIN = 2, LEAGUE_SIZE_MAX = 8
export const isLeagueSize = (size: number) => Number.isInteger(size) && size >= LEAGUE_SIZE_MIN && size <= LEAGUE_SIZE_MAX
export const WEEKS_COUNT = 7

// A roster in slot order. The draft fills the slots in this order.
export const SLOT_KEYS = ['rain_1', 'rain_2', 'snow_1', 'snow_2', 'temperature_1', 'temperature_2', 'flex', 'bench'] as const
export type SlotKey = (typeof SLOT_KEYS)[number]
export type Slots = Record<SlotKey, string>
export const ROSTER_SIZE = SLOT_KEYS.length

// The bench is absent: it earns no points.
export const STARTER_POSITIONS: [SlotKey, SlotPosition][] = [
  ['rain_1', 'rain'], ['rain_2', 'rain'], ['snow_1', 'snow'], ['snow_2', 'snow'],
  ['temperature_1', 'temperature'], ['temperature_2', 'temperature'], ['flex', 'flex'],
]

export const teamId = (seat: number) => `team-${seat + 1}`

export function cleanName(value: string, what: string): string {
  const name = value.trim()
  if (!name || name.length > 32) throw new AppError(400, 'request/invalid_name', `Enter a ${what} name of 1 to 32 characters.`)
  return name
}

// Every league size leaves about one roster's worth of cities free for swaps: eight
// managers draft 64 of 72. A city with no climate report station can never score, so it
// is in no pool: nobody can draft it or add it. Today every city has one (Cheyenne took
// the place of Jackson, which had none); the rule stays for the next such city.
export function poolCityIds(size: number): string[] {
  return CITIES.filter(c => c.nws_cli_id).slice(0, size * (ROSTER_SIZE + 1)).map(c => c.city_id)
}

// The seat that picks next, or null when the draft is over. Picks follow join order and
// reverse each round.
export function draftTurn(size: number, picksMade: number): number | null {
  if (picksMade >= size * ROSTER_SIZE) return null
  const round = Math.floor(picksMade / size), index = picksMade % size
  return round % 2 ? size - 1 - index : index
}

// [home seat, away seat] for each game of a week, for an even number of seats: seat 0
// stays, the others rotate. With eight teams and seven weeks everyone meets everyone once.
export function pairings(size: number, week: number): [number, number][] {
  const others = size - 1
  const ring = [0, ...Array.from({length: others}, (_, i) => 1 + ((((i + size - week) % others) + others) % others))]
  return ring.slice(0, size / 2).map((seat, i) => [seat, ring[size - 1 - i]!])
}

// A week of a league of any size. An odd league plays the schedule of the next even size
// with an empty last seat: whoever would meet that seat has a bye. An even league is
// exactly pairings().
export function schedule(size: number, week: number): {games: [number, number][]; bye: number | null} {
  if (size % 2 === 0) return {games: pairings(size, week), bye: null}
  const all = pairings(size + 1, week), empty = size
  const withEmpty = all.find(game => game.includes(empty))!
  return {games: all.filter(game => game !== withEmpty), bye: withEmpty.find(seat => seat !== empty)!}
}

export function slotsFromRoster(cityIds: string[]): Slots {
  return Object.fromEntries(SLOT_KEYS.map((key, i) => [key, cityIds[i]!])) as Slots
}

// An invite code is read aloud and typed on a phone: six characters, with no 0/O, 1/I/L.
// 31^6 is about 890 million codes.
const INVITE_ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ'
export const INVITE_CODE_LENGTH = 6
export const newInviteCode = () => Array.from({length: INVITE_CODE_LENGTH}, () => INVITE_ALPHABET[randomInt(INVITE_ALPHABET.length)]).join('')

// What a person typed or pasted, as the code it means: any case, with or without spaces
// or a hyphen. null when it cannot be a code.
export function readInviteCode(typed: string): string | null {
  const code = typed.toUpperCase().replace(/[^A-Z0-9]/g, '')
  return code.length === INVITE_CODE_LENGTH && [...code].every(c => INVITE_ALPHABET.includes(c)) ? code : null
}
