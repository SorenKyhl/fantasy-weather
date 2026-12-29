// The week-close run (Cloud Scheduler: Monday 12:00 America/Chicago). For each active
// league it moves the league on to every week whose Monday noon has passed: the week
// before becomes final, the new week's lineups lock, and each team gets next week's lineup
// to edit. It works from the clock and the league's own state, so a late or repeated
// run does the same thing once.

import type {Deps} from './deps.ts'
import {AppError} from './errors.ts'
import {newErrorRef} from './ids.ts'
import {leagueRefs} from './leagues.ts'
import type {LeagueDoc, LineupDoc} from './model.ts'
import {loadReadings, scoreLeague} from './score.ts'
import {addDays, seasonEnd, weekStartDate, weeksStarted} from './time.ts'

// One step for one league. Returns what it did, or null when the league is up to date.
async function advance(deps: Deps, leagueId: string, now: Date): Promise<{closed_week: number; opened_week: number | null} | null> {
  const r = leagueRefs(deps.db, leagueId)
  return deps.db.runTransaction(async tx => {
    const league = (await tx.get(r.league)).data() as LeagueDoc
    if (league.status !== 'active') return null
    const current = league.current_week
    if (current < weeksStarted(league.season_start_date, league.weeks_count, now)) {
      const opened = current + 1
      const lineups = (await tx.get(r.week(opened).collection('lineups'))).docs
      if (lineups.length !== league.size) throw Error(`League ${leagueId} week ${opened} has ${lineups.length} lineups for ${league.size} teams`)
      if (current > 0) tx.update(r.week(current), {status: 'final'})
      tx.update(r.week(opened), {status: 'live'})
      for (const doc of lineups) {
        tx.update(doc.ref, {locked_at: now})
        // The lineup carries over as the starting point for the week after.
        if (opened < league.weeks_count) {
          const lineup = doc.data() as LineupDoc
          tx.create(r.lineup(opened + 1, doc.id), {week: opened + 1, team_id: lineup.team_id, slots: lineup.slots, locked_at: null, updated_by_uid: null, updated_at: now})
        }
      }
      tx.update(r.league, {current_week: opened, updated_at: now})
      return {closed_week: current, opened_week: opened}
    }
    if (current === league.weeks_count && now >= seasonEnd(league.season_start_date, league.weeks_count)) {
      tx.update(r.week(current), {status: 'final'})
      tx.update(r.league, {status: 'complete', updated_at: now})
      return {closed_week: current, opened_week: null}
    }
    return null
  })
}

export async function runWeekClose(deps: Deps, request_id: string) {
  const started = Date.now()
  const now = deps.now()
  const leagues = await deps.db.collection('leagues').where('status', '==', 'active').get()
  const summary = {leagues_checked: leagues.size, leagues_changed: 0, leagues_failed: 0, weeks_closed: 0, weeks_opened: 0, duration_ms: 0}
  for (const league of leagues.docs) {
    // One league with bad data must not hold every league after it in last week.
    try {
      let changed = false
      for (let step = await advance(deps, league.id, now); step; step = await advance(deps, league.id, now)) {
        changed = true
        if (step.closed_week > 0) summary.weeks_closed++
        if (step.opened_week) summary.weeks_opened++
        const context = {request_id, league_id: league.id, week: step.closed_week}
        deps.log.info('server.week.closed', {...context, opened_week: step.opened_week})
        await deps.track('server.week.closed', context, {closed_week: step.closed_week, opened_week: step.opened_week})
      }
      if (!changed) continue
      summary.leagues_changed++
      // Final scores and standings for what just closed.
      const fresh = await league.ref.get() as FirebaseFirestore.QueryDocumentSnapshot
      const data = fresh.data() as LeagueDoc
      const readings = await loadReadings(deps.db, data.season_start_date, addDays(weekStartDate(data.season_start_date, data.current_week), 6))
      await scoreLeague(deps, fresh, readings, request_id)
    } catch (error) {
      summary.leagues_failed++
      deps.log.error('week_close.league.failed', {request_id, league_id: league.id, error_ref: newErrorRef(), error})
    }
  }
  summary.duration_ms = Date.now() - started
  deps.log.info('server.week_close.completed', {request_id, ...summary})
  await deps.track('server.week_close.completed', {request_id}, summary)
  if (summary.leagues_failed) throw new AppError(500, 'week_close/leagues_failed', 'Something went wrong on our side.', summary)
  return summary
}
