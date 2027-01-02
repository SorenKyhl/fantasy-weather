// The team name a person is offered at sign-up. It is the first funny thing the app says
// to them, and it carries their name: it must always come. The league is adults who roast
// each other, so a crude joke is wanted; a slur, hate, a threat or anything about minors
// never is.
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {TEAM_NAME_MAX, acceptable, fallbackName} from '../../src/team_names.ts'

// Every candidate the generator can give, by choosing each in turn.
function everyName(name: string | null, notThese: string[] = []): string[] {
  const all: string[] = []
  for (let i = 0; i < 100; i++) {
    let count = 0
    const one = fallbackName(name, notThese, n => { count = n; return i % n })
    if (i >= count) break
    all.push(one)
  }
  return all
}

test('the built-in generator plays on the name, with a weather word for its first letter', () => {
  const names = everyName('Michael McRoskey')
  for (const expected of ["Michael's Monsoon", 'Hurricane Michael', 'Partly Michael', 'Chance of McRoskey', 'Moist McRoskey', "Michael's 8 Inches", 'Snow Problem'])
    assert.ok(names.includes(expected), `${expected} is missing from ${names.join(', ')}`)
  // The app's field takes 20 characters: a pattern that is longer with a name is left out.
  assert.ok(!everyName('Max Featherstonehaugh').some(n => n.includes('Featherstone')))
  for (const name of names) assert.ok(name.length <= TEAM_NAME_MAX, name)
})

test('a person with no name, or a name we cannot print, still gets a pun', () => {
  for (const name of [null, '', '12345', '🙂']) {
    const names = everyName(name)
    assert.equal(names.length, 24, String(name))
    assert.ok(names.includes('Flake News') && names.includes('Big Dew Energy'))
  }
  // Symbols in a name never reach the team name.
  for (const name of everyName('<b>Ann</b> O\'Neil; DROP')) assert.match(name, /^[\p{L}\p{N} '&!-]+$/u)
})

test('regenerate never repeats a name the person passed over', () => {
  const first = everyName('Ann Lee')
  const passed = first.slice(0, 20)
  const next = everyName('Ann Lee', passed.map(n => n.toUpperCase() + ' '))
  assert.equal(next.length, first.length - 20)
  assert.deepEqual(next.filter(n => passed.includes(n)), [])
})

test('a name that is too long, has odd characters or a word we do not show is refused', () => {
  assert.equal(acceptable('  "Snow Problem."  '), 'Snow Problem') // models like quotes and a full stop
  assert.equal(acceptable('Ice Ice\nMaybe'), 'Ice Ice Maybe')
  assert.equal(acceptable('Jake’s Wet Front ❄️'), "Jake's Wet Front")
  for (const bad of ['', 'ab', 'x'.repeat(TEAM_NAME_MAX + 1), 'Snow <script>', 'Visit http://x.io', 'Nazi Blizzard', 'Retard Rain', 'KILL the Sun', 'Teen Wet Front', 'Kids Love Hail', 'Rape Culture Rain', 'Hitler Did Hail'])
    assert.equal(acceptable(bad), null, bad)
  // Crude is the point, and whole words only: a real name must pass.
  for (const fine of ['Dick Cold Front', 'Holy Shit Storm', 'Jake-Off In A Gale', 'Chris Hails Satan', 'Killian Squalls', 'Skillful Squalls', "Nor'easter & Sons", 'Go Sleet!'])
    assert.equal(acceptable(fine), fine)
  // A person whose own name holds a blocked word gets a pun without the name.
  assert.deepEqual(everyName('Adolf Hitler').filter(n => /adolf|hitler/i.test(n)).length, 6) // only the patterns with the first name
  assert.deepEqual(everyName('Hitler').length, 24)
})
