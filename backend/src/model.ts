// Firestore: the shape of every document the server writes, and the one place that knows
// its path. docs/data-model.md describes them for people.
//
// Derived state is not stored. Whether a week is upcoming, live or final, and whether a
// lineup is locked, follow from league.current_week. A team's cities are its lineup.
import type {Firestore, Timestamp} from 'firebase-admin/firestore'
import type {Slots} from './game.ts'
import type {SlotScore} from './scoring.ts'

export function refs(db: Firestore) {
  const leagues = db.collection('leagues')
  return {
    appConfig: db.doc('app_config/mobile'),
    weatherMap: (layer: string) => db.collection('weather_maps').doc(layer),
    city: (id: string) => db.collection('cities').doc(id),
    reading: (cityId: string, date: string) => db.collection('cities').doc(cityId).collection('readings').doc(date),
    readings: db.collectionGroup('readings'),
    user: (uid: string) => db.collection('users').doc(uid),
    profile: (uid: string) => db.collection('profiles').doc(uid),
    events: db.collection('events'),
    inviteCode: (code: string) => db.collection('invite_codes').doc(code),
    joinAttempts: (uid: string) => db.collection('join_attempts').doc(uid),
    leagues,
    league(id: string) {
      const league = leagues.doc(id)
      const week = (n: number) => league.collection('weeks').doc(String(n))
      return {
        league,
        member: (uid: string) => league.collection('members').doc(uid),
        members: league.collection('members'),
        teams: league.collection('teams'),
        team: (teamId: string) => league.collection('teams').doc(teamId),
        week,
        lineups: (n: number) => week(n).collection('lineups'),
        lineup: (n: number, teamId: string) => week(n).collection('lineups').doc(teamId),
        matchups: (n: number) => week(n).collection('matchups'),
        matchup: (n: number, id: string) => week(n).collection('matchups').doc(id),
        standings: league.collection('standings').doc('current'),
      }
    },
  }
}
export type LeagueRefs = ReturnType<ReturnType<typeof refs>['league']>

export type LeagueStatus = 'forming' | 'drafting' | 'active' | 'complete'

export interface LeagueDoc {
  name: string
  size: number
  status: LeagueStatus
  // The sample league: any signed-in account, also an anonymous one, may read it.
  is_sample: boolean
  invite_code: string
  season_start_date: string
  weeks_count: number
  // 0 until the first week begins. Weeks before it are final, it is live and its lineups
  // are locked, and the week after it is the one a person can still change.
  current_week: number
  city_ids: string[]
  draft_picks: {team_id: string; city_id: string}[]
  created_by_uid: string
  created_at: Timestamp
  updated_at: Timestamp
}

// A league as a run holds it: read once, then passed along.
export interface League {
  id: string
  data: LeagueDoc
}

export interface MemberDoc {
  role: 'owner' | 'member'
  team_id: string
  joined_at: Timestamp
  // The last final week whose result this person has looked at, on any phone. Absent = none.
  last_seen_result_week?: number
}

export interface TeamDoc {
  name: string
  owner_uid: string
  seat: number
  updated_at: Timestamp
}

// A team's eight cities for one week, by slot. The lineup of the week after the current
// one is the team's roster: a swap changes it, and week-close copies it forward.
export interface LineupDoc {
  week: number
  team_id: string
  slots: Slots
  updated_by_uid: string | null
  updated_at: Timestamp
}

export const newLineup = (week: number, team_id: string, slots: Slots, updated_by_uid: string | null, now: Date) =>
  ({week, team_id, slots, updated_by_uid, updated_at: now})

export interface MatchupSlot extends SlotScore {
  slot: string
  city_id: string
  // The projection made before the week (src/projection.ts). It never changes.
  projected_points: number | null
  // Where the slot is heading: the projection before the week, the expected final
  // points while it is in play, the points once final.
  expected_points: number | null
}

export interface BenchSlot {
  city_id: string
  projected_points: number | null
}

export interface MatchupDoc {
  week: number
  home_team_id: string
  // null in a bye week: the home team sits out, and only the home fields are filled.
  away_team_id: string | null
  // Only on the bye document of an odd league (its id is `bye`). A real game has no such field.
  bye?: true
  // Whether these scores can still change. The score run writes it.
  status: 'upcoming' | 'live' | 'final'
  home_points: number | null
  away_points: number | null
  home_projected_points: number | null
  away_projected_points: number | null
  // null in a week in play when a starter has no expected points.
  home_expected_points: number | null
  away_expected_points: number | null
  // 1 to 99 while the game is open; 100, 50 or 0 once final. null when it cannot be told.
  home_win_chance: number | null
  home_slots: MatchupSlot[]
  away_slots: MatchupSlot[]
  // The city that sits out, with what it would be projected to score at its best
  // category. It earns nothing and is in no total.
  home_bench: BenchSlot | null
  away_bench: BenchSlot | null
  updated_at: Timestamp
}

export interface StandingsRow {
  team_id: string
  wins: number
  losses: number
  ties: number
  // Includes the points of bye weeks: every team's lineup is scored every week.
  points_for: number
  points_against: number
  // Weeks the team sat out so far. Always 0 in a league of even size.
  byes: number
}
