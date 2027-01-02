# Data model

Firestore, default database. Field names are snake_case. `*_at` is a Timestamp, `*_date` is an ISO date string (`YYYY-MM-DD`), a unit is part of a number's name (`snow_in`, `high_f`). Append-only logs use UUIDv7 ids, which sort by creation time.

**Derived state is not stored.** Whether a week is upcoming, live or final, whether a lineup is locked, how many seats are taken and which cities a team holds all follow from other documents. Each has one source, named below.

"Who writes" is `api` (fs-api through the Admin SDK), `run` (a scheduler run), `seed`, or `app` (the client SDK, allowed by `firestore.rules`).

## Tree

```
app_config/mobile
weather_maps/{layer}
cities/{city_id}
  readings/{YYYY-MM-DD}
users/{uid}
profiles/{uid}
leagues/{league_id}
  members/{uid}
  teams/{team_id}
  weeks/{week}
    lineups/{team_id}
    matchups/{matchup_id}
  standings/current
invite_codes/{code}
join_attempts/{uid}
events/{event_id}
```

## app_config/mobile

Readable before sign-in. Written by the seed, and by hand in the console later.

| Field | Type | Meaning |
| --- | --- | --- |
| `minimum_build` | number | The app asks for an update below this build. |
| `kill_switch` | bool | The app shows a maintenance screen when true. |
| `scoring_rates` | map | `{rain: {points: 1, per: 0.1}, snow: {points: 0.5, per: 0.1}, temperature: {points: 0.2, per: 0.1}}`: `points` for every `per` inches, or °F away from normal. The same for every league. Written by the reference seed from `src/scoring.ts`, so the app's rate text cannot go stale. |
| `invite_url_base` | string | What an invite link starts with, for example `https://fantasy-snowfall-dev.web.app/j/`. The link of a league is this plus its `invite_code` ([invite-links.md](invite-links.md)). Written by the reference seed from the setting `INVITE_URL_BASE`. |
| `updated_at` | Timestamp | |

## weather_maps/{layer}

`radar`, `goes`, `clouds`, `lightning`, `wind`: which stored picture is the newest for each of the globe's weather layers. Written by the weather maps run, read by every app with one listener, also before sign-in. The fields, the encodings and the app's duties are in [weather-maps.md](weather-maps.md). The pictures are in Cloud Storage, not in Firestore.

## cities/{city_id}

72 cities. `city_id` is the name as a slug: `new-orleans`, `st-louis`. Written by the seed from `data/cities.json`. fs-api itself reads the JSON file, not these documents.

| Field | Type | Meaning |
| --- | --- | --- |
| `name`, `state`, `region` | string | "Buffalo", "NY", "Lakes" |
| `pool_index` | number | Order in the draft pool (0–71). |
| `station_id` | string | NOAA GHCN station, the source of the normals. |
| `nws_cli_id` | string \| null | NWS climate report station (`KBUF`). null = no station: the city gets no readings and is in no draft pool. No city has null today. |
| `latitude_deg`, `longitude_deg` | number | |
| `eligible` | map | `{rain, snow, temperature}` → bool. 17 cities cannot start at snow. |
| `ineligible_reason` | map | A sentence for each `false` above. |
| `normals` | map | `rain_in`, `snow_in`, `temperature_f`: arrays of 53, index = ISO week − 1. null = too little history. Rain and snow are the median week; temperature is the mean, unrounded, because points count tenths of a degree from it. |

### cities/{city_id}/readings/{YYYY-MM-DD}

One NWS daily climate report. Written by ingest only. Raw: no score is stored here.

| Field | Type | Meaning |
| --- | --- | --- |
| `city_id`, `date` | string | |
| `high_f`, `low_f` | number \| null | |
| `precip_in`, `snow_in` | number \| null | A trace is 0. null = the report did not give it. |
| `source` | string | `nws_cli` |
| `report_id` | string \| null | The NWS product the values came from. |
| `ingested_at` | Timestamp | When the reading last changed. |

A missing document means no report for that day. Scoring never reads that as zero.

## users/{uid}

| Field | Type | Who writes |
| --- | --- | --- |
| `display_name` | string, 1–32 | api (`PUT /me`) |
| `leagues` | map `{league_id: {role, team_id, joined_at}}` | api. This is the list of the person's leagues. An entry goes when the person leaves the league. |
| `created_at`, `updated_at` | Timestamp | api |

The document is created by the API when the person first creates or joins a league, or sets a display name. A person reads only their own.

## profiles/{uid}

What league mates see of a person: a picture, a character, or both. Written by api (`PUT /me/photo`, `DELETE /me/photo`, `PUT /me/character`). Read by every signed-in account that is not anonymous. It is its own document so that `users/{uid}` stays private. No Cloud Storage: an avatar is a few KB.

| Field | Type | Meaning |
| --- | --- | --- |
| `photo` | bytes | A JPEG or PNG, at most 40 KB. The app sends 192 × 192. Absent = no picture. |
| `content_type` | string | `image/jpeg` or `image/png`, from the first bytes. Absent with `photo`. |
| `character` | string | snowman, penguin, sun, drop, bolt, bear, cactus or yeti. Absent = none chosen. |
| `updated_at` | Timestamp | |

## leagues/{league_id}

Written by api and run. Read by members, and by any signed-in account when `is_sample` is true.

| Field | Type | Meaning |
| --- | --- | --- |
| `name` | string | |
| `size` | number | 2 to 8 teams. The owner can change it while the league is `forming` (`PUT /leagues/{id}/size`). An odd size gives one team a bye each week. |
| `status` | string | `forming` → `drafting` → `active` → `complete` |
| `is_sample` | bool | True only for Fisher Hall. |
| `invite_code` | string | 6 characters from `23456789ABCDEFGHJKMNPQRSTUVWXYZ` (no 0/O, no 1/I/L), unique. Anyone signed in with Google who has it can take an open seat. Show it as it is; the join route accepts any case, spaces and hyphens. |
| `season_start_date` | string | A Monday. It moves to the next Monday if the draft ends after its noon. |
| `weeks_count` | number | 7 |
| `current_week` | number | 0 before the season. **The source for the state of every week:** a week below it is final, the week equal to it is live and its lineups are locked, the week after it is the one a person can still change (until its `locks_at`), and later weeks are upcoming. |
| `city_ids` | string[] | The draft pool: the first `size × 9` cities that have a report station (`nws_cli_id`), so about one roster's worth stays free. |
| `draft_picks` | `{team_id, city_id}[]` | In pick order. During the draft, a team's cities are its picks here. |
| `created_by_uid` | string | |
| `created_at`, `updated_at` | Timestamp | |

### members/{uid}

`role` (`owner` \| `member`), `team_id`, `joined_at`, and `last_seen_result_week` (the last final week whose result the person looked at; absent = none; written by `PUT …/seen`). The API reads this document inside each transaction, so access follows it at once. Members only.

### teams/{team_id}

`team_id` is `team-1` … `team-8` by seat.

| Field | Type | Who writes |
| --- | --- | --- |
| `name` | string, 1–32 | api (join, `PUT …/team`). Unique in the league, whatever the letter case. |
| `owner_uid` | string | api |
| `seat` | number | api. Join order, 0-based. Decides draft order and the schedule. |
| `updated_at` | Timestamp | |

Seats taken = the number of team documents. A team's cities are not here: they are its lineup (below).

### weeks/{week}

Documents `1` … `7`, created when the draft completes.

| Field | Type | Meaning |
| --- | --- | --- |
| `week` | number | |
| `start_date` | string | The Monday. Scoring days are this date and the six after. |
| `locks_at` | Timestamp | Monday 12:00 America/Chicago. The week begins and its lineups lock. |
| `ends_at` | Timestamp | The next Monday noon. |

A week document never changes. Its state follows from `leagues/{id}.current_week`.

### weeks/{week}/lineups/{team_id}

The team's eight cities for that week. Written by api (draft completion, save, swap) and by week-close (copy forward).

**The lineup of week `current_week + 1` is the team's roster.** A swap changes it, a save reorders it, and a city is free when it is in the league's `city_ids` and in no lineup of that week. The lineup of `current_week` and of every earlier week is locked: no route writes it.

| Field | Type | Meaning |
| --- | --- | --- |
| `week`, `team_id` | | |
| `slots` | map | `rain_1`, `rain_2`, `snow_1`, `snow_2`, `temperature_1`, `temperature_2`, `flex`, `bench` → `city_id` |
| `updated_by_uid` | string \| null | null when the system made it (draft order, copy forward). |
| `updated_at` | Timestamp | |

Week 1's lineup is the draft order. When week *n* begins, each team's lineup for *n* is copied to *n + 1* as the starting point.

### weeks/{week}/matchups/{matchup_id}

`m1` … `m4`. A game that became final before December 30, 2026 has no projection fields (absent, not null): a final game is never rewritten. Created with the season, filled by the score run: the weeks so far, and next week (`upcoming`) with its projection. The end of the draft, a lineup save and a swap rewrite next week's projection at once.

| Field | Type | Meaning |
| --- | --- | --- |
| `week`, `home_team_id`, `away_team_id` | | `away_team_id` is null on a bye document. |
| `bye` | true, or absent | Only in a league of odd size, on the document with the id `bye`: the home team sits out this week. Its `home_*` fields are filled as in a game (the lineup is scored), `away_slots` is `[]`, and every other `away_*` field and `home_win_chance` are null. A real game (`m1`, `m2`, …) has no such field. |
| `status` | string | `upcoming`, `live` (scored to date), `final`. Says whether these scores can still change. The score run writes it with the scores. Once `final`, the document is never written again. |
| `home_points`, `away_points` | number \| null | Sum of the seven starters that have points. |
| `home_projected_points`, `away_projected_points` | number \| null | Sum of the starters' `projected_points`. Fixed once the week begins, because the lineup is locked. |
| `home_expected_points`, `away_expected_points` | number \| null | Where the game is heading. Upcoming: the projection. Live: the sum of the starters' `expected_points`, null if a starter has none. Final: the points. |
| `home_win_chance` | number \| null | Whole percent. 1 to 99 while the game is open, from the expected margin and the league's `margin_error`; it hardens as days are reported. 100, 50 or 0 once final. null when a side has no expected points. The away team's chance is 100 minus this. |
| `home_slots`, `away_slots` | array of 7 | One entry per starter, below. Empty until the draft ends. |
| `home_bench`, `away_bench` | map \| null | `{city_id, projected_points}`: the city that sits out, with the projection of its best category. It earns nothing and is in no total. null until the draft ends. |
| `updated_at` | Timestamp | Changes only when the content changed. |

A slot entry:

| Field | Type | Meaning |
| --- | --- | --- |
| `slot` | string | `rain_1` … `flex` |
| `city_id` | string | |
| `position` | string | `rain`, `snow`, `temperature`, `flex` |
| `winner` | string \| null | For flex: the category that counted. |
| `status` | string | `pending` (waiting for reports), `live`, `final` |
| `points` | number \| null | |
| `observed` | number \| null | The week's inches, or mean °F. |
| `value` | number \| null | What the points count: inches, or °F from normal. |
| `normal` | number \| null | |
| `signed_deviation_f` | number \| null | Temperature only: observed − normal. |
| `days_reported` | number | |
| `projected_points` | number \| null | The mean of the city's points at this position in the same week of the three years before. It never changes. null when no such year has points. |
| `expected_points` | number \| null | Live: the expected final points, from the reports so far plus each prior year's weather for the days not yet reported (the points so far when the city has no prior year). Upcoming: the projection. Final: the points. Not a weather forecast. |
| `reason` | string \| null | Why there are no points, as a sentence. |

### standings/current

Rebuilt by the score run from closed weeks only.

| Field | Type | Meaning |
| --- | --- | --- |
| `through_week` | number | The last closed week. |
| `margin_error` | number | How far projected margins were from real ones in this league's final games (root mean square, points). 30 until a final game has a projection. It sets the width of the win chance. |
| `rows` | array | `{team_id, wins, losses, ties, points_for, points_against, byes}`, best first: the share of games won (wins / games played), then the share tied, then points for. With equal games played (every league of even size) that is wins, then ties, then points for. `byes` is the number of weeks the team sat out; a bye week's points are in `points_for`. |
| `updated_at` | Timestamp | |

## invite_codes/{code}

One document for each invite code, so that a code is unique and a join finds its league with one read. Written by api when a league is made. No client read.

| Field | Type | Meaning |
| --- | --- | --- |
| `league_id` | string | |
| `created_at` | Timestamp | |

## join_attempts/{uid}

The wrong invite codes an account sent in the last ten minutes. Five, and the next join is refused with `league/too_many_attempts` until the oldest is ten minutes old. Written by api. No client read.

| Field | Type | Meaning |
| --- | --- | --- |
| `failed_at` | Timestamp[] | |

## events/{event_id}

Append-only. UUIDv7. Nobody reads it through the client SDK.

| Field | Type | Meaning |
| --- | --- | --- |
| `event` | string | `client.<feature>.<action>` or `server.<feature>.<action>` |
| `source` | string | `client` or `server` |
| `user_id` | string \| null | Always set on client events. |
| `session_id` | string \| null | The app's session. On a client event from its body; on a server event from the `X-Session-Id` header of the request. Null for a scheduler run. |
| `league_id`, `week` | string, number \| null | |
| `request_id` | string \| null | Server only. Joins the event to its log lines. |
| `platform`, `app_version`, `app_build` | string | Which app sent the event or the request (headers `X-Platform`, `X-App-Version`, `X-App-Build`). Left out when unknown. |
| `seq`, `client_ts`, `screen`, `os_version`, `device_model`, `account`, `looking`, `past` | number, number, string, string, string, string, boolean, boolean | Client only, each left out when the app did not send it. See [flutter-contract.md](flutter-contract.md). |
| `properties` | map | Flat: strings, numbers, booleans. |
| `created_at` | Timestamp | Server time. For a client event: when the batch arrived. |

## Indexes

`firestore.indexes.json` has one entry. The score run reads every city's readings for a date range in one collection-group query (`collectionGroup('readings').where('date', …)`), and Firestore needs a collection-group index on `readings.date` for that. JSON has no comments, so the reason is written here.

Every other query is a single-field equality (`leagues.status`) and uses the automatic indexes.

## Rules

`firestore.rules` is default deny. `spec/emulator/rules.spec.ts` covers it. In short:

- `app_config`, `weather_maps`: anyone reads. No client write.
- `cities`, `readings`: signed-in accounts read.
- `users/{uid}`: the person reads their own. No client write.
- `profiles/{uid}`: signed-in accounts that are not anonymous get one document by uid. No list. No client write.
- `invite_codes`, `join_attempts`: no client access.
- `leagues` and below: members read. Any signed-in account reads a sample league, except its `members`. A list query must filter on `is_sample == true`. No client write.
- `events`: no client access. The app sends events to `POST /events`.
