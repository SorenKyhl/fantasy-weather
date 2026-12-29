// The week-close run (Cloud Scheduler: every hour). For each active
// league it moves the league on to every week whose Monday noon has passed: the week
// before becomes final, the new week's lineups are locked from then, and each team gets
// next week's lineup to edit. It works from the clock and the league's own state, so a
// late or repeated run does the same thing once, and every run between two Monday noons
// changes nothing.

import type {Deps} from './deps.ts'
import {newLineup, refs} from './model.ts'
import type {League, LeagueDoc, LineupDoc} from './model.ts'
import {eachLeague, run} from './run.ts'
import {scoreLeagues} from './score.ts'
import {seasonEnd, weeksStarted} from './time.ts'

interface Step {
  closed_week: number
  opened_week: number | null
  league: LeagueDoc
}

// One step for one league. Returns what it did, or null when the league is up to date.
async function advance(deps: Deps, leagueId: string, now: Date): Promise<Step | null> {
  const r = refs(deps.db).league(leagueId)
  return deps.db.runTransaction(async tx => {
    const league = (await tx.get(r.league)).data() as LeagueDoc
    if (league.status !== 'active') return null
    const current = league.current_week
    if (current < weeksStarted(league.season_start_date, league.weeks_count, now)) {
      const opened = current + 1
      const lineups = (await tx.get(r.lineups(opened))).docs.map(d => d.data() as LineupDoc)
      if (lineups.length !== league.size) throw Error(`League ${leagueId} week ${opened} has ${lineups.length} lineups for ${league.size} teams`)
      // Each lineup carries over as the starting point for the week after.
      if (opened < league.weeks_count) for (const {team_id, slots} of lineups) tx.create(r.lineup(opened + 1, team_id), newLineup(opened + 1, team_id, slots, null, now))
      tx.update(r.league, {current_week: opened, updated_at: now})
      return {closed_week: current, opened_week: opened, league: {...league, current_week: opened}}
    }
    if (current === league.weeks_count && now >= seasonEnd(league.season_start_date, league.weeks_count)) {
      tx.update(r.league, {status: 'complete', updated_at: now})
      return {closed_week: current, opened_week: null, league: {...league, status: 'complete'}}
    }
    return null
  })
}

export function runWeekClose(deps: Deps, request_id: string) {
  return run(deps, 'server.week_close.completed', request_id, async () => {
    const now = deps.now()
    const leagues = (await refs(deps.db).leagues.where('status', '==', 'active').get()).docs.map(doc => ({id: doc.id, data: doc.data() as LeagueDoc}))
    const summary = {leagues_checked: leagues.length, leagues_changed: 0, leagues_failed: 0, weeks_closed: 0, weeks_opened: 0}
    const changed = new Map<string, League>()
    const stuck = await eachLeague(deps, 'week_close.league.failed', request_id, leagues, async ({id}) => {
      for (let step = await advance(deps, id, now); step; step = await advance(deps, id, now)) {
        changed.set(id, {id, data: step.league})
        if (step.closed_week > 0) summary.weeks_closed++
        if (step.opened_week) summary.weeks_opened++
        await deps.track('server.week.closed', {request_id, league_id: id, week: step.closed_week}, {closed_week: step.closed_week, opened_week: step.opened_week})
      }
    })
    // Final scores and standings for what just closed.
    const unscored = (await scoreLeagues(deps, [...changed.values()], request_id)).failed
    return {...summary, leagues_changed: changed.size, leagues_failed: new Set([...stuck, ...unscored]).size}
  })
}
