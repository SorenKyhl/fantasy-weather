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
| A scheduler run | `server.ingest.completed`, `server.score.completed`, `server.week_close.completed`, `server.week.closed`, `server.weather_maps.completed` | The same, and `api.request.completed` |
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
| `api.team_names.model_off` | WARNING | At start in dev when `OPENROUTER_API_KEY` is not set. Team name ideas come from the built-in generator. | `reason` |
| `team_name.model.failed` | WARNING | The model that writes team names did not answer in 1.2 s, or answered with an error. The person got a name from the built-in generator. Has its own `error_ref`, and an event `server.problem.recorded`. | `model`, `reason` (`timeout` or `error`), `duration_ms`, `error_message` |
| `team_name.model.rejected` | WARNING | The model answered, and the filter refused the text (too long, odd characters, a blocked word, or a name the person passed over). The person got a name from the built-in generator. Has its own `error_ref`, and an event `server.problem.recorded`. | `model`, `model_text` (first 80 characters), `duration_ms` |
| `api.process.crashed` | ERROR | An error that no request caught (`uncaughtException`, `unhandledRejection`). Has its own `error_ref`. Then the process exits and Cloud Run starts a new one. | `origin`, `error_message`, `error_stack` |
| `api.request.completed` | INFO | Every request that succeeded. One line. | `method`, `route`, `path`, `status`, `duration_ms`, `sign_in_provider` |
| `api.request.failed` | WARNING for 4xx, ERROR for 5xx | Every request that failed. One line, in place of the one above. | The same, plus `code`, `error_message`, `error_cause` (the message of the underlying error, for example why a token was refused), label `error_ref`, the details of that error (for example `turn_team_id`, `pick_number`, `locks_at`, `league_status`, `validation`), and `error_stack` for 5xx |
| `auth.oidc.bypassed` | WARNING | A scheduler route ran on the emulator without the OIDC check. | `reason`, `project_id` |
| `client.problem.reported` | WARNING | The app reported a problem. Label `error_ref` is the client's `C-` ref. | `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref`, `detail` |
| `ingest.day.read` | INFO | Ingest read one day. | `date`, `stations_read`, `stations_missing`, `missing_station_ids` (comma-separated), `readings_written`, `readings_unchanged` |
| `ingest.day.failed` | ERROR | The source failed for one day. Has its own `error_ref`. Also an event `server.problem.recorded`. | `date`, `source`, `error_message`, `error_stack` |
| `weather_maps.layer.read` | INFO | The weather maps run looked at one layer. | `layer`, `outcome` (`written` or `unchanged`), `observed_at`, `duration_ms`; when written: `bytes`, `source_bytes` (NOAA's file), `sha256`, `path` |
| `weather_maps.layer.failed` | ERROR | One layer's source failed or sent no usable picture; the last good picture stays. Has its own `error_ref`. Also an event `server.problem.recorded`. | `layer`, `source`, `duration_ms`, `error_message`, `error_stack` |
| `score.league.completed` | INFO | One league was scored. Labels `league_id`, `week`. | `weeks_scored`, `documents_written`, `documents_unchanged` |
| `score.league.failed` | ERROR | One league could not be scored. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. A week-close run can write it too: it scores the leagues it moved. Also an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `score.league.skipped` | WARNING | Week-close moved the league while the run was scoring it, so the run did not write its stale scores. The next run scores it. Also an event `server.problem.recorded`. | `reason` |
| `week_close.league.failed` | ERROR | One league could not be moved on. The run goes on with the others and then answers 500 `run/leagues_failed`. Labels `league_id`, `week`, its own `error_ref`. Also an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `track.failed` | ERROR | An event could not be written to Firestore or to the sink, or a profile could not be sent to the sink (`event: profile`). The action it describes stays committed. Has its own `error_ref`. | `event`, `event_id`, `target` (`firestore` \| `sink`), `error_message`, `error_stack` |
| `profile.refreshed` | INFO | The person's Mixpanel profile was sent: once an hour for each account, and after a rename, a join, a new league, a leave or a team rename. | `leagues_count` |
| `profile.refresh.failed` | ERROR | The profile could not be built (the account or its leagues could not be read). The request goes on. Has its own `error_ref`, and an event `server.problem.recorded`. | `error_message`, `error_stack` |
| `seed.completed`, `seed.skipped` | INFO | The seed ran, or found the league already there. | `duration_ms`, `reason` |

When every day of an ingest run fails, the run answers 502 `ingest/source_unavailable` and leaves no `server.ingest.completed`. Its `api.request.failed` line carries the summary fields, and there is one `ingest.day.failed` line per day. The weather maps run does the same when every due layer fails: 502 `weather_maps/source_unavailable`, the summary on its `api.request.failed` line, one `weather_maps.layer.failed` line per layer.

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
| `server.league.resized` | The owner changed how many people play, before the draft. | user, league | `size`, `previous_size`, `teams_joined`, `teams_moved` (teams that moved to a lower seat, and so got a new `team_id`). |
| `server.league.left` | A person left a league before its draft. | user, league | `team_id`, `league_deleted`, `new_owner_uid` (null unless the owner left and others stay). |
| `server.user.character_set` | A person chose their character. | user | `character`. |
| `server.result.seen` | A person looked at a final week's result. | user, league, week | `last_seen_result_week`. |
| `server.user.photo_removed` | A person removed their profile picture. | user | None. |
| `server.request.failed` | A request failed: any 4xx, for any caller (Google, password, anonymous, no sign-in, a bad token), and any 5xx. Cap: 60 refusals in ten minutes for one account, and 300 for all callers with no sign-in together, become events; after that the `api.request.failed` line is the only record. A 5xx is always an event. Not an event: a body that is not JSON or too large for a route with no sign-in step. | what the request knew, and the week the error names | `ref`, `code`, `status`, `method`, `route`, `sign_in_provider` (null with no sign-in), and the flat details of the log line (for example `locks_at`, `teams_joined`, `turn_team_id`, `validation`, `events_dropped`) |
| `server.team_name.suggested` | A person was offered a team name ([team-names.md](team-names.md)). | user | `team_name`, `source` (`model` or `fallback`), `fallback_reason` (`no_key`, `timeout`, `error`, `rejected`, or null), `model`, `regenerate` (the person asked for another), `duration_ms` |
| `server.problem.recorded` | Something failed and the request or the run went on: see the log lines `api.transaction.retried`, `projection.refresh.failed`, `profile.refresh.failed`, `score.league.failed`, `score.league.skipped`, `week_close.league.failed`, `ingest.day.failed`, `weather_maps.layer.failed`, `team_name.model.failed`, `team_name.model.rejected`. | what the line knows | `name` (the log line's name), `ref` (the line's `error_ref`), `severity` (`warn` or `error`), `error_message`, and the line's flat fields (`date`, `source`, `attempt`, `action`, `reason`, `layer`, `model`, `model_text`, `duration_ms`) |
| `server.client_problem.received` | The app reported a problem. | user, league if sent | `ref` (the `C-` ref), `kind`, `problem_message`, `screen`, `app_version`, `platform`, `api_error_ref` |
| `server.ingest.completed` | An ingest run ended. | | `source`, `from_date`, `to_date`, `days_requested`, `days_failed`, `stations_expected`, `stations_read`, `stations_missing`, `readings_written`, `readings_unchanged`, `duration_ms` |
| `server.weather_maps.completed` | A weather maps run ended (every 5 minutes). | | `source`, `layers_due`, `layers_written`, `layers_unchanged`, `layers_failed`, `bytes_written`, `duration_ms` |
| `server.score.completed` | A score run ended. | | `leagues_scored`, `leagues_failed`, `weeks_scored`, `documents_written`, `documents_unchanged`, `duration_ms` |
| `server.week.closed` | One league moved on one week. | league, week (the week that closed; 0 when week 1 opens) | `closed_week`, `opened_week` |
| `server.week_close.completed` | A week-close run ended. | | `leagues_checked`, `leagues_changed`, `leagues_failed`, `weeks_closed`, `weeks_opened`, `duration_ms` |

## Client events

The app sends these to `POST /events`. The server stores each in Firestore `/events` (`source: client`), sends it to Mixpanel and writes a log line with the event's name and its `event_id`. The tracker interface is in [flutter-contract.md](flutter-contract.md). Every client event carries `user_id`, `session_id`, `seq`, `client_ts`, `screen`, `platform`, `app_version`, `app_build`, `os_version`, `device_model`, `account`, `looking` and, inside a league, `league_id`, `week` and `past`. Lane screens keeps this table in step with the app's code.

| Event | When | Properties |
| --- | --- | --- |
| `client.ui.tapped` | A finger tapped a control. One for each tap, from the one tap door of the app. | `control` (see Controls below), and what the control adds (`city_id`, `size`, `chosen_week`, `closed`) |
| `client.ui.held` | A finger stayed on a control and lifted. | `control`, `ms`, `metric`, `days_seen` |
| `client.ui.pinched` | Fingers moved and zoomed a picture and lifted. One when they lift, none while they move. | `control`, `dx`, `dy`, `scale` (1 is no zoom), `ms` |
| `client.ui.dragged` | A finger dragged a sheet or a caption and lifted. One at finger-up, none while it moves. | `control`, `dx`, `dy`, `ms`, `outcome` (a detent, `stayed`, `closed`, `next`, `previous`, `none`) |
| `client.ui.scrolled` | A list came to rest at another place. One at the end of a scroll, none while it moves. | `control`, `from`, `to` (points), `percent` |
| `client.ui.touched` | A finger came down while a moment had the screen: the moment ends at once, and the touch goes on to the control under it. | `control` |
| `client.moment.started` | A moment of the cast started: an authored 3D take over the globe. `staged` is true when the page gave it the whole screen. | `moment` (`league_created`, `friend_arrived`, `your_turn`, `pick`, `lineup_changed`, or the cue of a take that plays in place), `cue`, `staged` |
| `client.moment.hit` | A take made its contact, on the frame that shows it. The haptic plays here, and only when `matched` is true: the slot and the cue are of the moment that has the screen, or of a take that a page plays in place. A contact that came late (after its moment ended, after a skip, for a cleared slot) has `matched` false, gets no haptic and is not in the moment's `hits`. | `cue`, `slot`, `index`, `ms`, `reduced`, `matched`, `moment` (when matched), `after` and `after_ms` (when not matched: the moment that ended last, and how long before) |
| `client.moment.finished` | A moment ended, or could not take the screen (`shown` false). | `moment`, `shown`, `how` (`ended`, `skipped`, `replaced`, `failed`), `ms`, `hits`, `why` (`no_cues`, `globe_not_ready`, `globe_recovering`, `reduce_motion`, `no_model`) |
| `client.field.edited` | A text field was edited: when the cursor leaves it, when the keyboard's action sends it, and when its page goes on. The text itself only for a name that the league sees (name, team name, league name), never a code. | `field`, `length`, `changed`, `by` (`blur`, `submit`, `leave`), `value` |
| `client.form.refused` | The app refused what was typed, before any call. | `field`, `reason` (`empty`, `too_long`, `too_short` for an invite code), `length` |
| `client.app.foregrounded` | The app is on the screen: at the start (`cold`) and each time it comes back. After 30 minutes away it starts a new `session_id`. | `away_ms`, `cold`, `reduce_motion` |
| `client.app.backgrounded` | The app left the screen. | `foreground_ms` |
| `client.telemetry.dropped` | The app had to drop events. | `count`, `reason` (`queue_full`, `other_account`, `signed_out`, `refused`, or `fields_cut` when an event had more than 30 properties: then `count` is the number of fields that were cut) |
| `client.auth.signed_in` | An account exists for this launch (anonymous or Google), and again for the anonymous account after a sign-out (`after: sign_out`). | `provider`, `is_new`, `after` |
| `client.auth.google_started` | "Continue with Google" was tapped. | |
| `client.auth.google_cancelled` | The person closed Google's sheet. | |
| `client.auth.google_linked` | The anonymous account was linked to Google. | |
| `client.auth.signed_out` | | |
| `client.start.retried` | "Try again" on the page with no connection. | `attempt` |
| `client.page.viewed` | Once per screen, at shell level. | `page`, `caused_by` (`remote` when the backend moved the person) |
| `client.sample.opened` | A look around the sample league started. | `from` (`welcome`, `sign_in`) |
| `client.sample.left` | "Start or join a league" in a look around. | |
| `client.character.chosen` | One of the characters was tapped. | `character`, `replaced_photo` |
| `client.photo.access` | "Choose a photo" asked the system for the photo library, and the system answered. | `access` (`all`, `limited`, `denied`), `count` (photos the app may see) |
| `client.photo.picker_opened` | The system's own photo picker opened: the library is denied or empty, or "All photos" with limited access. | `source` (`system`) |
| `client.photo.cropped` | "Use photo": the person placed the photo in the round window. | `zoom`, `moved`, `source` (`library`, `system`) |
| `client.photo.chosen` | The photo is the person's picture now. | `bytes`, `source` |
| `client.photo.cancelled` | The photo page or the system's picker closed with no photo. | `stage` (`asking`, `grid`, `crop`, `system`) |
| `client.photo.failed` | The picker, the file or the crop failed. | `reason` (`picker`, `file`, `crop`), `ref` |
| `client.user.renamed` | Set display name succeeded. | |
| `client.league.created` | Create league succeeded. | `size` |
| `client.league.joined` | Join succeeded. | |
| `client.league.leave_asked` | "Leave league" opened the delete question. | `deletes` |
| `client.league.left` | Leave league succeeded, or the league was gone already when the app asked (`already_gone`). | `league_deleted`, `already_gone` |
| `client.league.lost` | The league went away under the person: back to the start. | `reason` (`deleted`, `unreadable`), `ref` |
| `client.invite.copied` | Copy on the invite code. | |
| `client.invite.link_opened` | An invite link opened the app or came while it runs. Never the link or its code. | `cold`, `signed_in`, `valid` (the link had a whole code), `in_league` (the person is in a league: the link does nothing) |
| `client.team_name.suggested` | The team name field took a suggested name. | `source` (`local`: the app's list, `server`), `ms`, `regenerated` |
| `client.invite.pasted` | "Paste code" on the invite code page took the clipboard. Never the text. | `length` (characters of a code found), `full` |
| `client.invite.share_opened` | Share on the invite code. | |
| `client.invite.share_closed` | The share sheet closed. | `completed`, `activity` (`copy`, `save`, `print`, `messages`, `mail`, `airdrop`, `other`) |
| `client.invite.share_failed` | The share sheet did not open. | `code` |
| `client.draft.started` | | |
| `client.draft.picked` | | `city_id`, `pick_number` |
| `client.draft.celebrated` | "Choose my 7" on the page after the draft. | |
| `client.action.failed` | An action failed outside the API (the sign-in sheet, the phone), and a line says so. | `page`, `kind` |
| `client.city.opened` | A city card opened. | `city_id`, `from` (`bar`, `label`, `list`, `duel`) |
| `client.city.closed` | A city card closed. | `city_id`, `by` (`back`, `drag`, `globe`, `system_back`, `tab`, `week`), `open_ms` |
| `client.duel.opened` | A pair of cities shows alone on the globe. | `row`, `city_id`, `other_city_id`, `from` |
| `client.duel.stepped` | The caption was swiped to another pair. | `row`, `city_id`, `other_city_id`, `step` |
| `client.duel.closed` | Back to the list. | `by` (`pull`, `scores`, `pinch`, `system_back`, `tab`, `week`) |
| `client.filter.changed` | The weather filter changed. | `metric`, `before` |
| `client.guess.toggled` | The app's guess opened, moved or closed. | `open`, `side` (`mine`, `theirs`), `by` (`tap`, `scrim`, `week_menu`) |
| `client.week_menu.opened` | The week menu opened. | `menu` (`system`, `app`) |
| `client.week_menu.closed` | The week menu closed with no choice. The system menu says so only where its native code reports it. | `menu` |
| `client.week.selected` | A week was chosen in the menu. | `chosen_week`, `before`, `chosen_past`, `changed` |
| `client.sheet.resized` | A person moved the rows sheet to another height. | `detent`, `from`, `by` (`drag`, `handle`) |
| `client.lineup.city_picked` | First tap on one of my cities, or the tap that drops the pick. | `city_id`, `slot`, `picked` |
| `client.lineup.refused` | A lineup change was refused, by the app or by the server. | `city_id`, `other_city_id`, `reason`, `ref` |
| `client.lineup.saved` | Save lineup succeeded. | `changed_slots` |
| `client.lineup.suggestion_used` | A suggested start was accepted. | `city_id`, `slot` |
| `client.swap.started` | Add on a free city: the swap sheet opened. | `add_city_id`, `from` (`free`, `all`) |
| `client.swap.cancelled` | The swap sheet closed with no swap. The tap before it says how (`swap.cancel`, `swap.scrim`). | `add_city_id` |
| `client.swap.made` | A swap succeeded. | `drop_city_id`, `add_city_id` |
| `client.swap.undone` | Undo succeeded. | `drop_city_id`, `add_city_id` |
| `client.result.share_opened` | Share on the result. | `result_week`, `result` |
| `client.result.share_closed` | The share sheet closed. | `ms`, `completed`, `activity` |
| `client.result.share_failed` | The share sheet did not open. | `code` |
| `client.globe.ready` | The globe drew its first frame. Once for each launch. | `ms_from_launch` |
| `client.globe.failed` | The globe did not start, and its error text shows. | `message` |
| `client.api.failed` | An API call failed. After 10 of one route and code in a minute, one more event says how many others there were. | `ref` (the server's `R-` ref, or the client's own `C-` ref when there was no answer), `code`, `status`, `route`, `repeated` |
| `client.problem.reported` | The app caught a problem and sent it to `POST /client-problems`. | `ref` (the `C-` ref), `kind` |

### What every client event carries

One place in the app stamps each event (`ApiTracker.track`), at the top level of the event, beside `event_id` and `session_id`. No call site sets these.

| Field | Meaning |
| --- | --- |
| `seq` | Rises by one for each event of a `session_id`. A gap says that events were lost. |
| `client_ts` | Milliseconds since 1970 UTC, when the app made the event. The app keeps events on the phone across a kill, so it can be old. |
| `screen` | Where the person was: `welcome`, `rules`, `sign_in`, `you`, `start`, `join`, `lobby`, `draft`, `draft_done`, `stalled`, `week`, `cities`, `league`, a page as `league.settings` or `cities.free`, with `+city` or `+duel` when a card or a pair is open. |
| `platform`, `app_version`, `app_build`, `os_version`, `device_model` | From the native device channel. |
| `account` | `anonymous`, `google` or `password`. |
| `looking` | True in a look around the sample league. |
| `league_id`, `week`, `past` | Inside a league: the league, the week on screen, and true when that week has ended. |

### From the native globe

The native globe view makes these and the app passes them on unchanged (`GlobeController.onTelemetry`, see `app/docs/globe-channel.md`). A test in the app fails when a name here is not in the native code.

| Event | When | Properties |
| --- | --- | --- |
| `client.globe.gpu_reset` | The GPU was reset under the globe. | `reason`, `pass`, `gpu_code`, `simulated`, `attempt`, `roster_size`, `bars`, `foreground_cast`, `motion`, `active`, `thermal` |
| `client.globe.renderer_recovered` | The globe draws again after a reset. | `attempt`, `duration_ms`, `simulated` |
| `client.globe.renderer_failed` | The globe could not draw again. | `reason`, `pass`, `gpu_code`, `simulated` |
| `client.globe.gesture` | One virtual camera summary at final finger-up or cancel. | `kind`, `target`, `city_id` (optional), `duration_ms`, `fingers`, `start_lat`, `start_lon`, `start_zoom`, `start_tilt`, `start_bearing`, `end_lat`, `end_lon`, `end_zoom`, `end_tilt`, `end_bearing`, `rubber_band`, `cancelled`, `duel`, `pinch_exit`, `coast`, `panned`, `pinched`, `tilted`, `rotated`, `explored`, `limit_feedback`, `radar_changed` |
| `client.globe.flight` | The camera starts, finishes or cancels a flight. | `phase`, `source`, `duration_ms`, `city_id` (optional) |
| `client.globe.duel` | A pair enters, settles, exits or clears. | `phase`, `source`, `left_id`, `right_id` |
| `client.globe.sheet_active` | The combined sheet movement flag changes. | `active` |
| `client.globe.weather_shown` | A local effect appears at a city. | `city_id`, `effect` |
| `client.globe.cast` | The renderer starts, finishes, cancels or rejects a cast action. | `action`, `phase`, `model`, `clip` (optional), `cue` (optional), `move` (optional), `duration_ms` (optional) |
| `client.globe.load_failed` | A map tile or weather feed failed. | `source`, `reason`, `count` |
| `client.globe.quality_changed` | The rendering quality changes. | `mode`, `from`, `to`, `requested_hz`, `thermal` |
| `client.globe.thermal_changed` | The thermal state changes. | `from`, `to` |
| `client.globe.rate_changed` | The requested display rate changes, including idle and wake. | `from_hz`, `to_hz`, `reason`, `thermal`, `low_power`, `active` |
| `client.globe.frame_budget` | Frame timing during active use, at most once every 10 seconds. | `duration_ms`, `frames`, `over_budget`, `missed`, `requested_hz`, `gpu_ms`, `max_ms`, `thermal` |

Lane globe adds each new `client.globe.*` row here in the push that adds the native code for it. `/events` already takes what such an event carries: text, decimal numbers and true/false, 30 keys at most; a number must be finite, and a key with no value is left out, never null. A periodic summary (frame timing) comes at most once every 10 seconds and not while the globe rests, so it stays far below the account's cap of 3,000 events in ten minutes.

### Controls

The `control` of `client.ui.tapped`, `client.ui.held`, `client.ui.dragged`, `client.ui.pinched` and `client.ui.scrolled`. A test in the app (`app/test/game/design_rules_test.dart`) fails when this list and the code differ.

| Control | What it is |
| --- | --- |
| `welcome.start`, `welcome.join`, `welcome.look_around` | The three ways on from the welcome. |
| `stalled.retry` | "Try again" with no connection. |
| `step.back` | Back on a step of the way in. `screen` says which. |
| `rules.continue` | |
| `rules.gauge` | A gauge on the rules page: it fills by one point again. `metric`. |
| `sign_in.google`, `sign_in.look_around`, `sign_in.test_account` | The last one is in dev builds only. |
| `you.photo`, `you.choose_photo`, `you.character`, `you.name`, `you.team`, `you.team_again`, `you.continue` | "Who's playing?" `you.team_again` asks for another team name. |
| `photo.close`, `photo.grid`, `photo.tile`, `photo.all_photos`, `photo.crop`, `photo.use`, `photo.another` | The photo page. `photo.tile` has `index`, never the photo. `photo.crop` is the move and zoom (`client.ui.pinched`). |
| `start.league_name`, `start.name_idea`, `start.players_info`, `start.size`, `start.create` | `start.name_idea` (`index`) puts a suggested league name in the field. `start.size` is the minus and the plus of the count (`step`, `to`). |
| `join.code`, `join.join`, `join.paste` | The six boxes of the invite code, Join, and "Paste code". |
| `lobby.start_draft`, `lobby.leave`, `lobby.delete`, `lobby.delete_cancel`, `invite.copy`, `invite.share` | The lobby. |
| `draft.city`, `draft.pick`, `draft.done` | The draft board. |
| `draft_done.choose` | "Choose my 7". |
| `tab.<tab>` | `tab.week`, `tab.cities`, `tab.league`. |
| `week.row`, `week.city`, `week.handle`, `week.rows_sheet` | A row (opens a pair), a city name in a row, the handle, a drag of the rows sheet. |
| `week.score_mine`, `week.score_theirs`, `week.guess_scrim` | The scores and the app's guess. |
| `week.week_chip`, `week_menu.week`, `week_menu.outside` | The app's own week menu. The system menu takes its own touches: see `client.week_menu.opened` and `client.week.selected`. |
| `filter.<metric>` | `filter.all`, `filter.snow`, `filter.rain`, `filter.temperature`. |
| `duel.caption`, `duel.city`, `duel.scores` | A drag of the caption, a city name in it, its scores. |
| `globe.label` | A city label over the globe. |
| `city.back`, `city.sheet`, `city.slot_tag`, `city.day_bars` | The city card: Back, a drag of the card, the place tag, a hold on the day bars. |
| `cities.city`, `cities.use_best`, `cities.undo`, `cities.free` | My cities. |
| `free.add`, `swap.out`, `swap.confirm`, `swap.cancel`, `swap.scrim` | Free cities and the swap sheet. |
| `page.back`, `page.link`, `page.list`, `step.list` | Back on a page, the link in its title row, a scroll of a list of the game, and a scroll of a list on the way in (the draft). `screen` says which page. |
| `league.result`, `league.scoring`, `league.settings` | League. |
| `result.back`, `result.share`, `result.choose_cities` | The result page. |
| `settings.<row>` | A row of Settings, by its label: `settings.sign_out`, `settings.how_scoring_works`. |
| `system.back` | The system's Back (Android). `closed` says what it closed: `city`, `duel`, `page`, `step`, or `app` when it left the app. |
| `tools.back_to_game`, `tools.readout` | Review tools. |
| `moment.skip` | A touch that ends a moment of the cast. |
| `gallery.example` | Every control of the component gallery. |

A failed API call leaves, under one ref: the server's `api.request.failed` line, the server's `server.request.failed` event with its line, and the app's `client.api.failed` event.

A problem the app catches leaves, under its `C-` ref: the app's `client.problem.reported` event, the server's `client.problem.reported` log line (WARNING, with the full `detail`), and the server's `server.client_problem.received` event with its line.

## The person's profile in Mixpanel

Events say what happened; the profile says who. The server sends it under the uid (the `distinct_id` of the person's events): `$email`, `$name`, `sign_in_provider` (`google.com`, `password` or `anonymous`), `$created` (the first time the API saw the person; set once), `leagues_count`, `league_ids`, `team_names`. It is sent once an hour for each account that calls the API, and at once after a rename, a join, a new league, a leave or a team rename. Email, name and provider come from the verified sign-in token: `fs-api` has no right to read accounts. Never in a profile or an event: an auth token, a password, an invite code, a picture.
