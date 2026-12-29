// Firestore security rules, on the emulator. The app reads Firestore directly, so these
// rules are the only thing between one person's phone and another league's data, and
// between a client and the scores. Each test names the harm it prevents.
import {test, before, after} from 'node:test'
import {readFileSync} from 'node:fs'
import {assertFails, assertSucceeds, initializeTestEnvironment} from '@firebase/rules-unit-testing'
import type {RulesTestEnvironment} from '@firebase/rules-unit-testing'
import {collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where} from 'firebase/firestore'
import {clearEmulators} from './support.ts'

let env: RulesTestEnvironment
const [host, port] = process.env.FIRESTORE_EMULATOR_HOST!.split(':') as [string, string]

before(async () => {
  await clearEmulators()
  env = await initializeTestEnvironment({
    projectId: 'demo-fantasy-snowfall',
    firestore: {host, port: Number(port), rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8')},
  })
  await env.withSecurityRulesDisabled(async admin => {
    const db = admin.firestore()
    for (const [id, is_sample] of [['fisher-hall', true], ['private', false]] as const) {
      await setDoc(doc(db, `leagues/${id}`), {name: id, is_sample, invite_code: 'secret'})
      await setDoc(doc(db, `leagues/${id}/teams/team-1`), {name: 'Lake Effect Mob', owner_uid: 'ann', seat: 0, city_ids: ['buffalo']})
      await setDoc(doc(db, `leagues/${id}/teams/team-2`), {name: 'Dew Point Dynasty', owner_uid: 'bob', seat: 1, city_ids: ['miami']})
      await setDoc(doc(db, `leagues/${id}/members/ann`), {role: 'owner', team_id: 'team-1'})
      await setDoc(doc(db, `leagues/${id}/weeks/1`), {week: 1})
      await setDoc(doc(db, `leagues/${id}/weeks/1/lineups/team-1`), {slots: {}})
      await setDoc(doc(db, `leagues/${id}/weeks/1/matchups/m1`), {home_points: 1})
      await setDoc(doc(db, `leagues/${id}/standings/current`), {rows: []})
      await setDoc(doc(db, `leagues/${id}/swaps/s1`), {team_id: 'team-1'})
    }
    await setDoc(doc(db, 'users/ann'), {display_name: 'Ann', leagues: {private: {role: 'owner', team_id: 'team-1'}}})
    await setDoc(doc(db, 'users/bob'), {display_name: 'Bob', leagues: {}})
    await setDoc(doc(db, 'cities/buffalo'), {name: 'Buffalo'})
    await setDoc(doc(db, 'cities/buffalo/readings/2026-12-07'), {snow_in: 1})
    await setDoc(doc(db, 'app_config/mobile'), {minimum_build: 1, kill_switch: false})
    await setDoc(doc(db, 'events/e0'), {event: 'server.score.completed'})
  })
})
after(() => env.cleanup())

const ann = () => env.authenticatedContext('ann').firestore() // member and owner of both leagues
const stranger = () => env.authenticatedContext('zed').firestore() // signed in, member of nothing
const anonymous = () => env.authenticatedContext('anon', {firebase: {sign_in_provider: 'anonymous'}}).firestore()
const nobody = () => env.unauthenticatedContext().firestore()

const LEAGUE_PATHS = ['', '/teams/team-1', '/weeks/1', '/weeks/1/lineups/team-1', '/weeks/1/matchups/m1', '/standings/current']

test('the app can read its config before anyone signs in, so the kill switch always works', async () => {
  await assertSucceeds(getDoc(doc(nobody(), 'app_config/mobile')))
  await assertFails(setDoc(doc(ann(), 'app_config/mobile'), {kill_switch: true}))
})

test('without sign-in nothing else is readable', async () => {
  await assertFails(getDoc(doc(nobody(), 'cities/buffalo')))
  await assertFails(getDoc(doc(nobody(), 'leagues/fisher-hall')))
})

test('an anonymous account can look at the sample league, and at no other league', async () => {
  for (const path of LEAGUE_PATHS) {
    await assertSucceeds(getDoc(doc(anonymous(), 'leagues/fisher-hall' + path)))
    await assertFails(getDoc(doc(anonymous(), 'leagues/private' + path)))
  }
  await assertSucceeds(getDoc(doc(anonymous(), 'cities/buffalo/readings/2026-12-07')))
  // Who is in a league, and its swaps, are for its members only, also in the sample.
  await assertFails(getDoc(doc(anonymous(), 'leagues/fisher-hall/members/ann')))
  await assertFails(getDoc(doc(anonymous(), 'leagues/fisher-hall/swaps/s1')))
})

test('a member reads their league; a signed-in stranger does not', async () => {
  for (const path of [...LEAGUE_PATHS, '/members/ann', '/swaps/s1']) {
    await assertSucceeds(getDoc(doc(ann(), 'leagues/private' + path)))
    await assertFails(getDoc(doc(stranger(), 'leagues/private' + path)))
  }
})

test('leagues cannot be listed, except the sample ones: invite codes stay private', async () => {
  await assertFails(getDocs(collection(stranger(), 'leagues')))
  await assertSucceeds(getDocs(query(collection(stranger(), 'leagues'), where('is_sample', '==', true))))
})

test('no client writes scores, lineups, standings, readings, memberships or leagues', async () => {
  // These go through fs-api, which checks the lock time and the roster. A direct write
  // would let a person change a locked lineup or their own score.
  const db = ann()
  await assertFails(updateDoc(doc(db, 'leagues/private'), {current_week: 3}))
  await assertFails(setDoc(doc(db, 'leagues/private/weeks/1/lineups/team-1'), {slots: {flex: 'miami'}}))
  await assertFails(updateDoc(doc(db, 'leagues/private/weeks/1/matchups/m1'), {home_points: 999}))
  await assertFails(setDoc(doc(db, 'leagues/private/standings/current'), {rows: []}))
  await assertFails(setDoc(doc(db, 'cities/buffalo/readings/2026-12-08'), {snow_in: 40}))
  await assertFails(setDoc(doc(db, 'leagues/private/members/zed'), {role: 'owner'}))
  await assertFails(setDoc(doc(stranger(), 'leagues/private/members/zed'), {role: 'member', team_id: 'team-2'}))
  await assertFails(setDoc(doc(db, 'leagues/new'), {name: 'New'}))
  await assertFails(deleteDoc(doc(db, 'leagues/private/teams/team-1')))
})

test('a person renames their own team, and changes nothing else on it', async () => {
  const mine = doc(ann(), 'leagues/private/teams/team-1')
  await assertSucceeds(updateDoc(mine, {name: 'Snow Day', updated_at: serverTimestamp()}))
  await assertFails(updateDoc(mine, {name: ''}))
  await assertFails(updateDoc(mine, {name: 'x'.repeat(33)}))
  await assertFails(updateDoc(mine, {city_ids: ['buffalo', 'miami']})) // a roster change is a swap, through the API
  await assertFails(updateDoc(mine, {owner_uid: 'zed'}))
  await assertFails(updateDoc(doc(ann(), 'leagues/private/teams/team-2'), {name: 'Not mine'}))
})

test('a person reads and renames only themself, and cannot add a league to their own index', async () => {
  await assertSucceeds(getDoc(doc(ann(), 'users/ann')))
  await assertFails(getDoc(doc(ann(), 'users/bob')))
  await assertSucceeds(updateDoc(doc(ann(), 'users/ann'), {display_name: 'Ann M'}))
  await assertFails(updateDoc(doc(ann(), 'users/bob'), {display_name: 'Hacked'}))
  // The leagues map decides which leagues the app opens. Only fs-api writes it.
  await assertFails(updateDoc(doc(ann(), 'users/ann'), {'leagues.other': {role: 'owner', team_id: 'team-1'}}))
  await assertFails(setDoc(doc(stranger(), 'users/zed'), {display_name: 'Zed', leagues: {private: {role: 'owner'}}}))
})

const clientEvent = (over: object = {}) => ({
  event: 'client.lineup.saved', source: 'client', user_id: 'ann', session_id: 's1', league_id: 'private', week: 2,
  platform: 'ios', app_version: '1.0.0', properties: {slot: 'flex'}, created_at: serverTimestamp(), ...over,
})

test('the app appends its own client events, and an anonymous account can too', async () => {
  await assertSucceeds(setDoc(doc(ann(), 'events/e1'), clientEvent()))
  await assertSucceeds(setDoc(doc(anonymous(), 'events/e2'), clientEvent({user_id: 'anon', event: 'client.page.viewed'})))
})

test('an event cannot be forged, read back, changed or removed from a client', async () => {
  // The event log is evidence. A client that could write server.* events or another
  // user's events, or erase events, would make it worthless.
  await assertFails(setDoc(doc(ann(), 'events/e3'), clientEvent({event: 'server.score.completed'})))
  await assertFails(setDoc(doc(ann(), 'events/e4'), clientEvent({source: 'server'})))
  await assertFails(setDoc(doc(ann(), 'events/e5'), clientEvent({user_id: 'bob'})))
  await assertFails(setDoc(doc(ann(), 'events/e6'), clientEvent({event: 'page viewed'})))
  await assertFails(setDoc(doc(ann(), 'events/e7'), clientEvent({extra: 1})))
  await assertFails(setDoc(doc(ann(), 'events/e8'), clientEvent({created_at: new Date('2020-01-01')})))
  await assertFails(setDoc(doc(nobody(), 'events/e9'), clientEvent()))
  await assertFails(getDoc(doc(ann(), 'events/e1')))
  await assertFails(updateDoc(doc(ann(), 'events/e1'), {event: 'client.other.thing'}))
  await assertFails(deleteDoc(doc(ann(), 'events/e0')))
})
