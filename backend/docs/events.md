# Events and log lines

Two records, two jobs.

- **Events** say what happened in the game and the app. Each goes to both Mixpanel and Firestore `/events/{uuidv7}`. On the emulator a local file (`.local/mixpanel.jsonl`) stands in for Mixpanel.
- **Log lines** say what the server did, one JSON line each on stdout, in the shape Cloud Logging parses.

`test/unit/docs.test.ts` fails when the code has an event or log name that this page does not list.

## Shape of a log line

```json
{
  "severity": "WARNING",
  "message": "api.request.failed",
  "timestamp": "2026-12-07T18:00:00.123Z",
  "method": "PUT", "route": "/leagues/:league_id/lineup", "status": 409, "duration_ms": 41,
  "code": "lineup/locked", "locks_at": "2026-12-07T18:00:00.000Z",
  "logging.googleapis.com/labels": {
    "service_name": "fs-api", "source": "server",
    "user_id": "…", "league_id": "…", "week": "1", "request_id": "…", "error_ref": "R-7K2M9QXA"
  }
}
```

- `message` is the dotted name from the tables below.
- The ids a person searches by are **labels**: `user_id`, `league_id`, `week`, `request_id`, `error_ref`. A label is present when the line knows it. Label values are strings.
- Everything else is a flat field.

## Shape of an event

See `events/{event_id}` in [data-model.md](data-model.md). Names are `<surface>.<feature>.<action>`, lower case with underscores, and the surface is `client` or `server`. The server tracker refuses any other name. The rules refuse a client event that is not `client.*`.

## Log lines

| Name | Severity | When | Fields (besides the labels it knows) |
| --- | --- | --- | --- |
| `api.server.started` | INFO | The process listens. | `port`, `runtime_env`, `project_id`, `ingest_source` |
| `api.server.failed` | ERROR | The process could not start (a bad setting, a taken port). Has its own `error_ref`. Then it exits. | `error_message`, `error_stack` |
| `api.request.completed` | INFO | Every request that succeeded. One line. | `method`, `route`, `path`, `status`, `duration_ms`, `sign_in_provider` |
| `api.request.failed` | WARNING for 4xx, ERROR for 5xx | Every request that failed. One line, in place of the one above. | The same, plus `code`, `error_message`, `error_cause` (the message of the underlying error, for example why a token was refused), label `error_ref`, the details of that error (for example `turn_team_id`, `pick_number`, `locks_at`, `league_status`, `validation`), and `error_stack` for 5xx |
| `auth.oidc.bypassed` | WARNING | A scheduler route ran on the emulator without the OIDC check. | `reason`, `project_id` |
| `client.problem.reported` | WARNING | The app reported a problem. Label `error_ref` is the client's `C-` ref. | `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref`, `detail` |
| `ingest.day.read` | INFO | Ingest read one day. | `date`, `stations_read`, `stations_missing`, `missing_station_ids` (comma-separated), `readings_written`, `readings_unchanged` |
| `ingest.day.failed` | ERROR | The source failed for one day. Has its own `error_ref`. | `date`, `source`, `error_message`, `error_stack` |
| `server.ingest.completed` | INFO | An ingest run ended. | `source`, `from_date`, `to_date`, `days_requested`, `days_failed`, `stations_expected`, `stations_read`, `stations_missing`, `readings_written`, `readings_unchanged`, `duration_ms` |
| `score.league.completed` | INFO | One league was scored. Labels `league_id`, `week`. | `weeks_scored`, `documents_written`, `documents_unchanged` |
| `score.league.failed` | ERROR | One league could not be scored. The run goes on with the others and then answers 500 `score/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. | `error_message`, `error_stack` |
| `score.league.skipped` | WARNING | Week-close moved the league while the run was scoring it, so the run did not write its stale scores. The next run scores it. | `reason` |
| `server.score.completed` | INFO | A score run ended. | `leagues_scored`, `leagues_failed`, `weeks_scored`, `documents_written`, `documents_unchanged`, `duration_ms` |
| `server.week.closed` | INFO | One league moved on one week. Label `week` is the week that closed (0 when week 1 opens). | `opened_week` |
| `week_close.league.failed` | ERROR | One league could not be moved on or scored. The run goes on with the others and then answers 500 `week_close/leagues_failed`. Label `league_id`, its own `error_ref`. | `error_message`, `error_stack` |
| `server.week_close.completed` | INFO | A week-close run ended. | `leagues_checked`, `leagues_changed`, `leagues_failed`, `weeks_closed`, `weeks_opened`, `duration_ms` |
| `track.failed` | ERROR | An event could not be written to Firestore or to the sink. The action it describes stays committed. Has its own `error_ref`. | `event`, `event_id`, `target` (`firestore` \| `sink`), `error_message`, `error_stack` |
| `seed.completed`, `seed.skipped` | INFO | The seed ran, or found the league already there. | `duration_ms`, `reason` |

When every day of an ingest run fails, the run answers 502 `ingest/source_unavailable`. Its `api.request.failed` line carries the summary fields, and there is one `ingest.day.failed` line per day.

## Server events

Every one carries `request_id`. `user_id`, `league_id` and `week` are set where the table says.

| Event | When | Context | Properties |
| --- | --- | --- | --- |
| `server.league.created` | A league was created. | user, league | `size`, `season_start_date` |
| `server.league.joined` | A person took a seat. | user, league | `team_id` |
| `server.draft.started` | The owner started the draft. | user, league | |
| `server.draft.picked` | A pick was made. | user, league | `team_id`, `city_id`, `pick_number` |
| `server.draft.completed` | The last pick was made; the season exists. | user, league | `picks`, `season_start_date` |
| `server.lineup.saved` | Next week's lineup was saved. | user, league, week | `team_id` |
| `server.free_city.swapped` | A free-city swap. | user, league, week | `swap_id`, `team_id`, `dropped_city_id`, `added_city_id` |
| `server.swap.undone` | A swap was undone. | user, league, week | `swap_id`, `team_id` |
| `server.request.failed` | Any request failed. | what the request knew, and the week the error names | `ref`, `code`, `status`, `method`, `route` |
| `server.client_problem.received` | The app reported a problem. | user, league if sent | `ref` (the `C-` ref), `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref` |
| `server.ingest.completed` | An ingest run ended. | | The fields of the log line. |
| `server.score.completed` | A score run ended. | | The fields of the log line. |
| `server.week.closed` | One league moved on one week. | league, week (closed) | `closed_week`, `opened_week` |
| `server.week_close.completed` | A week-close run ended. | | The fields of the log line. |

## Client events

The app writes these itself, to Mixpanel and to Firestore `/events`. The tracker interface is in [flutter-contract.md](flutter-contract.md). Every client event carries `user_id`, `session_id`, `platform`, `app_version` and, inside a league, `league_id` and `week`.

| Event | When | Properties |
| --- | --- | --- |
| `client.auth.signed_in` | An account exists for this launch (anonymous or Google). | `provider`, `is_new` |
| `client.auth.google_linked` | The anonymous account was linked to Google. | |
| `client.auth.signed_out` | | |
| `client.page.viewed` | Once per screen, at shell level. | `page` |
| `client.league.created` | Create league succeeded. | `size` |
| `client.league.joined` | Join succeeded. | |
| `client.draft.started` | | |
| `client.draft.picked` | | `city_id`, `pick_number` |
| `client.week.scores_opened` | The matchup was opened. | `matchup_id` |
| `client.city.opened` | A city card opened. | `city_id`, `from` (`bar`, `label`, `list`) |
| `client.sheet.resized` | The sheet settled at a new height. | `detent` |
| `client.lineup.saved` | Save lineup succeeded. | `changed_slots` |
| `client.lineup.suggestion_used` | A suggested start was accepted. | `city_id`, `slot` |
| `client.free_city.swapped` | A swap succeeded. | `swap_id`, `dropped_city_id`, `added_city_id` |
| `client.swap.undone` | Undo succeeded. | `swap_id` |
| `client.globe.opened` | The full globe opened. | |
| `client.weather_effect.shown` | A weather effect played. | `effect`, `city_id` |
| `client.api.failed` | An API call failed. | `ref` (the server's `R-` ref, or the client's own `C-` ref when there was no answer), `code`, `status`, `route` |
| `client.problem.reported` | The app caught a problem and sent it to `POST /client-problems`. | `ref` (the `C-` ref), `kind` |

A failed API call leaves, under one ref: the server's `api.request.failed` line, the server's `server.request.failed` event, and the app's `client.api.failed` event.

A problem the app catches leaves, under its `C-` ref: the app's `client.problem.reported` event, the server's `client.problem.reported` log line, and the server's `server.client_problem.received` event.
