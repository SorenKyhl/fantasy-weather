# Events and log lines

Two records, two jobs.

- **Events** say what happened in the game and the app. Each goes to both Mixpanel and Firestore `/events/{uuidv7}`. (With no Mixpanel token, events go to Firestore and the log, and the start line `api.mixpanel.off` says so.) On the emulator a local file (`.local/mixpanel.jsonl`) stands in for Mixpanel.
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
- A line of a request from the app also has `session_id`, `platform`, `app_version` and `app_build`, from the headers in [flutter-contract.md](flutter-contract.md).

## What is recorded, in one table

| What happens | Event | Log line |
| --- | --- | --- |
| A tap, a gesture, a page, anything in the app | The `client.*` event, through `POST /events` | A line with the event's name |
| A player action that the API accepts | `server.<feature>.<action>` | That event's line, and `api.request.completed` |
| Any request that the API refuses, signed in or not (4xx) | `server.request.failed` with the code, the ref and the details (up to a cap for each account) | `api.request.failed` WARNING, always |
| A fault of ours in a request (5xx) | `server.request.failed`, always | `api.request.failed` ERROR with the stack |
| A scheduler run | `server.ingest.completed`, `server.score.completed`, `server.week_close.completed`, `server.week.closed` | The same, and `api.request.completed` |
| A failure inside a request or a run that does not end it | `server.problem.recorded` with the name of the log line and its ref | The line of that name |
| A problem the app caught | `client.problem.reported` and `server.client_problem.received` | `client.problem.reported` WARNING |
| An event that could not be written | None: this is the failure of the event path itself | `track.failed` ERROR |

Sign-in itself happens between the app and Firebase, not in this API: its record is the app's `client.auth.*` events. The first API call with a bad or missing token is a `server.request.failed`.

## Shape of an event

See `events/{event_id}` in [data-model.md](data-model.md). Names are `<surface>.<feature>.<action>`, lower case with underscores, and the surface is `client` or `server`. The server tracker refuses a name that is not `server.*`. The rules refuse a client event that is not `client.*`.

## Log lines

These are the lines that are not events. Each event in the next section has a line of its own name too.

| Name | Severity | When | Fields (besides the labels it knows) |
| --- | --- | --- | --- |
| `api.server.started` | INFO | The process listens. | `port`, `runtime_env`, `project_id`, `ingest_source` |
| `api.server.failed` | ERROR | The process could not start (a bad setting, a taken port). Has its own `error_ref`. Then it exits. | `error_message`, `error_stack` |
| `projection.refresh.failed` | ERROR | After a draft end, a lineup save or a swap, next week's projection could not be rewritten. The change itself was saved and answered 200; the hourly score run writes the projection. Has its own `error_ref`, and an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `api.transaction.retried` | WARNING | A player action lost a race for the same league (Firestore gave up on its transaction; nothing was written) and is tried again, up to 3 times. After that the answer is `409 request/busy`. Many of these for one league = people acting at the same instant. Also an event `server.problem.recorded`. | `action` (the event the action would record), `attempt`, `error_message` |
| `api.mixpanel.off` | WARNING | At start in dev when `MIXPANEL_TOKEN` is not set. Events go to Firestore `/events` and to the log only, until a Mixpanel project exists. | `reason` |
| `api.process.crashed` | ERROR | An error that no request caught (`uncaughtException`, `unhandledRejection`). Has its own `error_ref`. Then the process exits and Cloud Run starts a new one. | `origin`, `error_message`, `error_stack` |
| `api.request.completed` | INFO | Every request that succeeded. One line. | `method`, `route`, `path`, `status`, `duration_ms`, `sign_in_provider` |
| `api.request.failed` | WARNING for 4xx, ERROR for 5xx | Every request that failed. One line, in place of the one above. | The same, plus `code`, `error_message`, `error_cause` (the message of the underlying error, for example why a token was refused), label `error_ref`, the details of that error (for example `turn_team_id`, `pick_number`, `locks_at`, `league_status`, `validation`), and `error_stack` for 5xx |
| `auth.oidc.bypassed` | WARNING | A scheduler route ran on the emulator without the OIDC check. | `reason`, `project_id` |
| `client.problem.reported` | WARNING | The app reported a problem. Label `error_ref` is the client's `C-` ref. | `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref`, `detail` |
| `ingest.day.read` | INFO | Ingest read one day. | `date`, `stations_read`, `stations_missing`, `missing_station_ids` (comma-separated), `readings_written`, `readings_unchanged` |
| `ingest.day.failed` | ERROR | The source failed for one day. Has its own `error_ref`. Also an event `server.problem.recorded`. | `date`, `source`, `error_message`, `error_stack` |
| `score.league.completed` | INFO | One league was scored. Labels `league_id`, `week`. | `weeks_scored`, `documents_written`, `documents_unchanged` |
| `score.league.failed` | ERROR | One league could not be scored. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. A week-close run can write it too: it scores the leagues it moved. Also an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `score.league.skipped` | WARNING | Week-close moved the league while the run was scoring it, so the run did not write its stale scores. The next run scores it. Also an event `server.problem.recorded`. | `reason` |
| `week_close.league.failed` | ERROR | One league could not be moved on. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. Also an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `track.failed` | ERROR | An event could not be written to Firestore or to the sink, or a profile could not be sent to the sink (`event: profile`). The action it describes stays committed. Has its own `error_ref`. | `event`, `event_id`, `target` (`firestore` \| `sink`), `error_message`, `error_stack` |
| `profile.refreshed` | INFO | The person's Mixpanel profile was sent: once an hour for each account, and after a rename, a join, a new league, a leave or a team rename. | `leagues_count` |
| `profile.refresh.failed` | ERROR | The profile could not be built (the account or its leagues could not be read). The request goes on. Has its own `error_ref`, and an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `seed.completed`, `seed.skipped` | INFO | The seed ran, or found the league already there. | `duration_ms`, `reason` |

When every day of an ingest run fails, the run answers 502 `ingest/source_unavailable` and leaves no `server.ingest.completed`. Its `api.request.failed` line carries the summary fields, and there is one `ingest.day.failed` line per day.

## Server events

Every one carries `request_id`, and has an INFO log line of the same name with the same context and properties. An event of a request from the app also carries `session_id`, `platform`, `app_version` and `app_build`. `user_id`, `league_id` and `week` are set where the table says.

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
| `server.request.failed` | A request failed: any 4xx, for any caller (Google, password, anonymous, no sign-in, a bad token), and any 5xx. Cap: 60 refusals in ten minutes for one account, and 300 for all callers with no sign-in together, become events; after that the `api.request.failed` line is the only record. A 5xx is always an event. Not an event: a body that is not JSON or too large for a route with no sign-in step. | what the request knew, and the week the error names | `ref`, `code`, `status`, `method`, `route`, `sign_in_provider` (null with no sign-in), and the flat details of the log line (for example `locks_at`, `teams_joined`, `turn_team_id`, `validation`, `events_dropped`) |
| `server.problem.recorded` | Something failed and the request or the run went on: see the log lines `api.transaction.retried`, `projection.refresh.failed`, `profile.refresh.failed`, `score.league.failed`, `score.league.skipped`, `week_close.league.failed`, `ingest.day.failed`. | what the line knows | `name` (the log line's name), `ref` (the line's `error_ref`), `severity` (`warn` or `error`), `error_message`, and the line's flat fields (`date`, `source`, `attempt`, `action`, `reason`) |
| `server.client_problem.received` | The app reported a problem. | user, league if sent | `ref` (the `C-` ref), `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref` |
| `server.ingest.completed` | An ingest run ended. | | `source`, `from_date`, `to_date`, `days_requested`, `days_failed`, `stations_expected`, `stations_read`, `stations_missing`, `readings_written`, `readings_unchanged`, `duration_ms` |
| `server.score.completed` | A score run ended. | | `leagues_scored`, `leagues_failed`, `weeks_scored`, `documents_written`, `documents_unchanged`, `duration_ms` |
| `server.week.closed` | One league moved on one week. | league, week (the week that closed; 0 when week 1 opens) | `closed_week`, `opened_week` |
| `server.week_close.completed` | A week-close run ended. | | `leagues_checked`, `leagues_changed`, `leagues_failed`, `weeks_closed`, `weeks_opened`, `duration_ms` |

## Client events

The app sends these to `POST /events`. The server stores each in Firestore `/events` (`source: client`), sends it to Mixpanel and writes a log line with the event's name and its `event_id`. The tracker interface is in [flutter-contract.md](flutter-contract.md). Every client event carries `user_id`, `session_id`, `seq`, `client_ts`, `screen`, `platform`, `app_version`, `app_build`, `os_version`, `device_model`, `account`, `looking` and, inside a league, `league_id`, `week` and `past`. Lane screens keeps this table in step with the app's code.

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

A failed API call leaves, under one ref: the server's `api.request.failed` line, the server's `server.request.failed` event with its line, and the app's `client.api.failed` event.

A problem the app catches leaves, under its `C-` ref: the app's `client.problem.reported` event, the server's `client.problem.reported` log line (WARNING, with the full `detail`), and the server's `server.client_problem.received` event with its line.

## The person's profile in Mixpanel

Events say what happened; the profile says who. The server sends it under the uid (the `distinct_id` of the person's events): `$email`, `$name`, `sign_in_provider` (`google.com`, `password` or `anonymous`), `$created` (the first time the API saw the person; set once), `leagues_count`, `league_ids`, `team_names`. It is sent once an hour for each account that calls the API, and at once after a rename, a join, a new league, a leave or a team rename. Email, name and provider come from the verified sign-in token: `fs-api` has no right to read accounts. Never in a profile or an event: an auth token, a password, an invite code, a picture.
