// The person's profile in the analytics tool, under the same id (the uid) as their events:
// who they are and what they play. Michael's ruling of December 30: email and name may be
// there. Never a token, a password or an invite code.

import type {Deps} from './deps.ts'
import {refs} from './model.ts'
import {recordProblem} from './problems.ts'

// What the verified sign-in token says about the person. The API has no right to read
// accounts, and needs none for this.
export interface Person {
  uid: string
  email: string | null
  name: string | null
  sign_in_provider: string
}

export async function refreshProfile(deps: Deps, {uid, email, name: tokenName, sign_in_provider}: Person, request_id: string): Promise<void> {
  try {
    const user = await refs(deps.db).user(uid).get()
    const leagues = Object.entries((user.data()?.leagues ?? {}) as Record<string, {team_id: string}>)
    const teams = await Promise.all(leagues.map(([id, {team_id}]) => refs(deps.db).league(id).team(team_id).get()))
    const name = (user.data()?.display_name as string | undefined) || tokenName
    await deps.sendProfile(uid, request_id, {
      set: {
        ...(email && {$email: email}), ...(name && {$name: name}), sign_in_provider,
        leagues_count: leagues.length, league_ids: leagues.map(([id]) => id),
        team_names: teams.flatMap(t => t.exists ? [t.data()!.name as string] : []),
      },
      // The first time the API saw the person: set once, so later sends do not move it.
      set_once: {$created: deps.now().toISOString()},
    })
    deps.log.info('profile.refreshed', {request_id, user_id: uid, leagues_count: leagues.length})
  } catch (error) {
    await recordProblem(deps, 'error', 'profile.refresh.failed', {request_id, user_id: uid}, {error})
  }
}
