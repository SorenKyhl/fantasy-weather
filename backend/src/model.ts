// Firestore document shapes. docs/data-model.md describes them for people.
import type {Timestamp} from 'firebase-admin/firestore'
import type {Slots} from './game.ts'
import type {SlotScore} from './scoring.ts'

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
  // 0 until the first week begins. The lineup of this week is locked.
  current_week: number
  team_count: number
  city_ids: string[]
  draft_picks: {team_id: string; city_id: string}[]
  created_by_uid: string
  created_at: Timestamp
  updated_at: Timestamp
}

export interface MemberDoc {
  role: 'owner' | 'member'
  team_id: string
  joined_at: Timestamp
}

export interface TeamDoc {
  name: string
  owner_uid: string
  seat: number
  city_ids: string[]
  updated_at: Timestamp
}

export interface WeekDoc {
  week: number
  start_date: string
  locks_at: Timestamp
  ends_at: Timestamp
  status: 'upcoming' | 'live' | 'final'
}

export interface LineupDoc {
  week: number
  team_id: string
  slots: Slots
  locked_at: Timestamp | null
  updated_by_uid: string | null
  updated_at: Timestamp
}

export interface MatchupSlot extends SlotScore {
  slot: string
  city_id: string
}

export interface MatchupDoc {
  week: number
  home_team_id: string
  away_team_id: string
  status: 'upcoming' | 'live' | 'final'
  home_points: number | null
  away_points: number | null
  home_slots: MatchupSlot[]
  away_slots: MatchupSlot[]
  updated_at: Timestamp
}

export interface SwapDoc {
  team_id: string
  week: number
  dropped_city_id: string
  added_city_id: string
  created_by_uid: string
  created_at: Timestamp
  undone_at: Timestamp | null
}

export interface StandingsRow {
  team_id: string
  wins: number
  losses: number
  ties: number
  points_for: number
  points_against: number
}
