# Events and log lines

Two records, two jobs.

- **Events** say what happened in the game and the app. Each goes to both Mixpanel and Firestore `/events/{uuidv7}`. (The dev project has no Mixpanel token yet: there, events go to Firestore and the log, and the start line `api.mixpanel.off` says so.) On the emulator a local file (`.local/mixpanel.jsonl`) stands in for Mixpanel.
- **Log lines** say what the server did, one JSON line each on stdout, in the shape Cloud Logging parses.

**Every server event is also a log line.** `track()` writes an INFO line with the event's name, its context as labels and its properties as fields, before it writes the event. So the log alone holds everything the events hold. The player actions go through one wrapper (`act()` in `src/leagues.ts`) and the scheduler runs through another (`run()` in `src/run.ts`), and each wrapper calls `track()`: an action or a run cannot exist without its record.

`spec/unit/docs.spec.ts` fails when the code has an event or log name that this page does not list.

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

See `events/{event_id}` in [data-model.md](data-model.md). Names are `<surface>.<feature>.<action>`, lower case with underscores, and the surface is `client` or `server`. The server tracker refuses a name that is not `server.*`. The rules refuse a client event that is not `client.*`.

## Log lines

These are the lines that are not events. Each event in the next section has a line of its own name too.

| Name | Severity | When | Fields (besides the labels it knows) |
| --- | --- | --- | --- |
| `api.server.started` | INFO | The process listens. | `port`, `runtime_env`, `project_id`, `ingest_source` |
| `api.server.failed` | ERROR | The process could not start (a bad setting, a taken port). Has its own `error_ref`. Then it exits. | `error_message`, `error_stack` |
| `projection.refresh.failed` | ERROR | After a draft end, a lineup save or a swap, next week's projection could not be rewritten. The change itself was saved and answered 200; the hourly score run writes the projection. Has its own `error_ref`. | `error_message`, `error_stack` |
| `api.transaction.retried` | WARNING | A player action lost a race for the same league (Firestore gave up on its transaction; nothing was written) and is tried again, up to 3 times. After that the answer is `409 request/busy`. Many of these for one league = people acting at the same instant. | `event`, `attempt`, `error_message` |
| `api.mixpanel.off` | WARNING | At start in dev when `MIXPANEL_TOKEN` is not set. Events go to Firestore `/events` and to the log only, until a Mixpanel project exists. | `reason` |
| `api.process.crashed` | ERROR | An error that no request caught (`uncaughtException`, `unhandledRejection`). Has its own `error_ref`. Then the process exits and Cloud Run starts a new one. | `origin`, `error_message`, `error_stack` |
| `api.request.completed` | INFO | Every request that succeeded. One line. | `method`, `route`, `path`, `status`, `duration_ms`, `sign_in_provider` |
| `api.request.failed` | WARNING for 4xx, ERROR for 5xx | Every request that failed. One line, in place of the one above. | The same, plus `code`, `error_message`, `error_cause` (the message of the underlying error, for example why a token was refused), label `error_ref`, the details of that error (for example `turn_team_id`, `pick_number`, `locks_at`, `league_status`, `validation`), and `error_stack` for 5xx |
| `auth.oidc.bypassed` | WARNING | A scheduler route ran on the emulator without the OIDC check. | `reason`, `project_id` |
| `client.problem.reported` | WARNING | The app reported a problem. Label `error_ref` is the client's `C-` ref. | `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref`, `detail` |
| `ingest.day.read` | INFO | Ingest read one day. | `date`, `stations_read`, `stations_missing`, `missing_station_ids` (comma-separated), `readings_written`, `readings_unchanged` |
| `ingest.day.failed` | ERROR | The source failed for one day. Has its own `error_ref`. | `date`, `source`, `error_message`, `error_stack` |
| `score.league.completed` | INFO | One league was scored. Labels `league_id`, `week`. | `weeks_scored`, `documents_written`, `documents_unchanged` |
| `score.league.failed` | ERROR | One league could not be scored. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. A week-close run can write it too: it scores the leagues it moved. | `error_message`, `error_stack` |
| `score.league.skipped` | WARNING | Week-close moved the league while the run was scoring it, so the run did not write its stale scores. The next run scores it. | `reason` |
| `week_close.league.failed` | ERROR | One league could not be moved on. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. | `error_message`, `error_stack` |
| `track.failed` | ERROR | An event could not be written to Firestore or to the sink. The action it describes stays committed. Has its own `error_ref`. | `event`, `event_id`, `target` (`firestore` \| `sink`), `error_message`, `error_stack` |
| `seed.completed`, `seed.skipped` | INFO | The seed ran, or found the league already there. | `duration_ms`, `reason` |

When every day of an ingest run fails, the run answers 502 `ingest/source_unavailable` and leaves no `server.ingest.completed`. Its `api.request.failed` line carries the summary fields, and there is one `ingest.day.failed` line per day.

## Server events

Every one carries `request_id`, and has an INFO log line of the same name with the same context and properties. `user_id`, `league_id` and `week` are set where the table says.

For a player action, the properties are what the route answers (without `league_id` and `week`, which are context). The answer and the record cannot differ.

| Event | When | Context | Properties |
| --- | --- | --- | --- |
| `server.league.created` | A league was created. | user, league | `team_id`, `size`, `season_start_date`. Not the invite code. |
| `server.league.joined` | A person took a seat. | user, league | `team_id` |
| `server.draft.started` | The owner started the draft. | user, league | `status` |
| `server.draft.picked` | A pick was made. | user, league | `team_id`, `city_id`, `pick_number`, `complete`, `season_start_date` |
| `server.draft.completed` | The last pick was made; the season exists. | user, league | `picks`, `season_start_date` |
| `server.lineup.saved` | Next week's lineup was saved. | user, league, week | `team_id` |
| `server.swap.made` | A free-city swap. | user, league, week | `team_id`, `drop_city_id`, `add_city_id` |
| `server.swap.undone` | A swap the app sent as an undo: the earlier swap in reverse. | user, league, week | `team_id`, `drop_city_id`, `add_city_id` |
| `server.team.renamed` | A person renamed their team. | user, league | `team_id`. Not the name. |
| `server.user.renamed` | A person set their display name. | user | None. Not the name. |
| `server.user.photo_set` | A person set their profile picture. | user | `content_type`, `bytes`. Never the picture. |
| `server.league.left` | A person left a league before its draft. | user, league | `team_id`, `league_deleted`, `new_owner_uid` (null unless the owner left and others stay). |
| `server.user.character_set` | A person chose their character. | user | `character`. |
| `server.result.seen` | A person looked at a final week's result. | user, league, week | `last_seen_result_week`. |
| `server.user.photo_removed` | A person removed their profile picture. | user | None. |
| `server.request.failed` | A request failed, and the caller was signed in with Google or a password, or the fault was ours (5xx). A 4xx for a caller with no valid sign-in, or with an anonymous account, leaves its `api.request.failed` line only: anyone can send those, at any rate. So does a body that is not JSON or is too large, which fails before sign-in is checked. | what the request knew, and the week the error names | `ref`, `code`, `status`, `method`, `route` |
| `server.client_problem.received` | The app reported a problem. | user, league if sent | `ref` (the `C-` ref), `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref` |
| `server.ingest.completed` | An ingest run ended. | | `source`, `from_date`, `to_date`, `days_requested`, `days_failed`, `stations_expected`, `stations_read`, `stations_missing`, `readings_written`, `readings_unchanged`, `duration_ms` |
| `server.score.completed` | A score run ended. | | `leagues_scored`, `leagues_failed`, `weeks_scored`, `documents_written`, `documents_unchanged`, `duration_ms` |
| `server.week.closed` | One league moved on one week. | league, week (the week that closed; 0 when week 1 opens) | `closed_week`, `opened_week` |
| `server.week_close.completed` | A week-close run ended. | | `leagues_checked`, `leagues_changed`, `leagues_failed`, `weeks_closed`, `weeks_opened`, `duration_ms` |

## Client events

The app sends these to `POST /events`. The server stores each in Firestore `/events` (`source: client`), sends it to Mixpanel and writes a log line with the event's name and its `event_id`. (Until the cut-over the app may still write them to Firestore itself; those have no log line.) The tracker interface is in [flutter-contract.md](flutter-contract.md). Every client event carries `user_id`, `session_id`, `platform`, `app_version` and, inside a league, `league_id` and `week`.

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
| `client.swap.made` | A swap succeeded. | `drop_city_id`, `add_city_id` |
| `client.swap.undone` | Undo succeeded. | `drop_city_id`, `add_city_id` |
| `client.team.renamed` | Rename team succeeded. | |
| `client.user.renamed` | Set display name succeeded. | |
| `client.globe.opened` | The full globe opened. | |
| `client.weather_effect.shown` | A weather effect played. | `effect`, `city_id` |
| `client.api.failed` | An API call failed. | `ref` (the server's `R-` ref, or the client's own `C-` ref when there was no answer), `code`, `status`, `route` |
| `client.problem.reported` | The app caught a problem and sent it to `POST /client-problems`. | `ref` (the `C-` ref), `kind` |

A failed API call by a signed-in person leaves, under one ref: the server's `api.request.failed` line, the server's `server.request.failed` event with its line, and the app's `client.api.failed` event.

A problem the app catches leaves, under its `C-` ref: the app's `client.problem.reported` event, the server's `client.problem.reported` log line (WARNING, with the full `detail`), and the server's `server.client_problem.received` event with its line.
