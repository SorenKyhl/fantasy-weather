// The person's profile in the analytics tool, under the same id (the uid) as their events:
// who they are and what they play. Michael's ruling of December 30: email and name may be
// there. Never a token, a password or an invite code.

import type {Deps} from './deps.ts'
import {refs} from './model.ts'
import {recordProblem} from './problems.ts'

export async function refreshProfile(deps: Deps, uid: string, request_id: string): Promise<void> {
  try {
    const [account, user] = await Promise.all([deps.auth.getUser(uid), refs(deps.db).user(uid).get()])
    const leagues = Object.entries((user.data()?.leagues ?? {}) as Record<string, {team_id: string}>)
    const teams = await Promise.all(leagues.map(([id, {team_id}]) => refs(deps.db).league(id).team(team_id).get()))
    const name = (user.data()?.display_name as string | undefined) || account.displayName
    await deps.sendProfile(uid, request_id, {
      set: {
        ...(account.email && {$email: account.email}), ...(name && {$name: name}),
        sign_in_provider: account.providerData[0]?.providerId ?? 'anonymous',
        leagues_count: leagues.length, league_ids: leagues.map(([id]) => id),
        team_names: teams.flatMap(t => t.exists ? [t.data()!.name as string] : []),
      },
      set_once: {$created: new Date(account.metadata.creationTime).toISOString()},
    })
    deps.log.info('profile.refreshed', {request_id, user_id: uid, leagues_count: leagues.length})
  } catch (error) {
    await recordProblem(deps, 'error', 'profile.refresh.failed', {request_id, user_id: uid}, {error})
  }
}
