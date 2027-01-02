# What the Flutter app needs from the backend

For lane screens. The app does three things with the backend: it signs in, it **reads Firestore directly**, and it **calls fs-api for every change to a league**. It also writes its own events.

Document shapes are in [data-model.md](data-model.md). Event names are in [events.md](events.md). This page is the rest.

## Run against it

`make dev` in `backend/` gives the simulator everything on the Mac's loopback:

| | |
| --- | --- |
| API | `http://127.0.0.1:8090` |
| Firestore emulator | `127.0.0.1:8188` → `FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8188)` |
| Auth emulator | `127.0.0.1:9199` → `FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9199)` |
| Project id | `demo-fantasy-snowfall` |

**The dev project** (`fantasy-snowfall-dev`, live since December 30, 2026): the API is `https://fs-api-fppwffcgxa-uc.a.run.app`, and the app uses the real Firebase with the project's `GoogleService-Info.plist` (no emulator calls). Anonymous and email/password sign-in are on; Google sign-in waits for a console step by Michael. The health route is `GET /health` (it was `/healthz` until December 30: Cloud Run keeps that path).

A phone on the same Wi-Fi uses the Mac's LAN address in place of `127.0.0.1` for the API. The emulators listen on loopback only.

The seeded league is `fisher-hall`. See [runbook.md](runbook.md) for its accounts.

## Sign-in

1. **First launch:** `signInAnonymously()`. An anonymous account can read the sample league (`leagues/fisher-hall` and below), `cities`, readings and `app_config/mobile`. It can report problems and write events. It cannot create or join a league: the API answers 403 `auth/google_required`.
2. **When the person taps Create or Join:** link the anonymous account to Google (`linkWithCredential`). The uid stays the same.
3. **Debug builds and agents only:** email and password. The API accepts it on the emulator, and in dev only when configured. The release UI never offers it.

Every API call carries `Authorization: Bearer <Firebase ID token>`.

The API does not trust roles in the token. It reads `leagues/{id}/members/{uid}` on each call.

## Reading

Listen to these documents. All are in [data-model.md](data-model.md).

| For | Listen to |
| --- | --- |
| Kill switch, minimum build, the start of an invite link | `app_config/mobile` (readable before sign-in) |
| The person's leagues | `users/{uid}` → `leagues` map. The document does not exist until they create or join one. |
| A league | `leagues/{league_id}` → `current_week`, `status`, `draft_picks` |
| Teams (name, seat, owner) | `leagues/{league_id}/teams` |
| A team's cities | Its lineup for week `current_week + 1` (the roster it can still change). During the draft: its entries in `draft_picks`. In the last week: its lineup for `current_week`. |
| This week's games and scores | `leagues/{league_id}/weeks/{current_week}/matchups` |
| A lineup | `leagues/{league_id}/weeks/{week}/lineups/{team_id}` |
| Standings | `leagues/{league_id}/standings/current` |
| The seven day bars of a city | `cities/{city_id}/readings` where `date` is in the week (`weeks/{n}.start_date` and the six days after) |
| Normals, eligibility | `cities/{city_id}` |

How this maps to `LeagueRepository`:

- `watch()` → a stream that combines the league, its teams, the current week's matchup that has the person's team, and both teams' lineups.
- `setStarting()` → build the new `slots` map and call `PUT /leagues/{id}/lineup`. This edits **next week**, never the week on screen as "live".

**What changes against the bundled sample:**

- The current week's lineup is locked. Start and Bench on the current week must act on next week's lineup (`current_week + 1`), or be shown as locked. Michael's ruling of December 29.
- A matchup slot has `points`, `observed`, `normal`, `value`, `status`, `reason`, `days_reported`, `winner`, and since December 30 `projected_points` and `expected_points`.
- **Projection and win chance come from the server, so both people of a game see one number.** Read them from the matchup document and compute nothing: `home_projected_points`, `away_projected_points`, `home_expected_points`, `away_expected_points`, `home_win_chance` (whole percent; away = 100 − home; null = show no odds). Drop the app's own `winChance` and `marginError` math. `standings/current.margin_error` is there if a screen wants to show it. Field meanings: data-model.md.
- Next week's matchup (`current_week + 1`, `status: upcoming`) holds the projection of next week's lineups. It is rewritten inside `PUT …/lineup`, `POST …/swaps` and the last draft pick, so it is current when those answer (and week 1 has numbers as soon as the draft ends). `home_bench` / `away_bench` = `{city_id, projected_points}` is the city that sits out, with what it would be projected to score at its best category.
- City ids are slugs (`new-orleans`), and team ids are `team-1` … `team-8`.
- Scores can be null. `status: pending` with a `reason` means a report is missing. Never show that as zero.

**State the app derives, because the server does not store it twice:**

- A week `n` is final when `n < current_week`, live when `n == current_week`, and upcoming after that. For a complete league every week is final. `matchups.status` says the same for the scores.
- A lineup is locked when its week is `<= current_week`, or when `weeks/{n}.locks_at` has passed.
- Seats taken is the number of team documents.
- A city is free when it is in `leagues/{id}.city_ids` and in no lineup of week `current_week + 1`.

The app writes nothing to Firestore. Events and renames go through the API.

## Calling fs-api

JSON in, JSON out. A body must match exactly: an unknown field or a wrong type is a 400, never ignored.

### Headers on every call

Send these four on every request to fs-api (one place: the API client). The server puts them on every event and log line of the request, so a server event (`server.lineup.saved`, `server.request.failed`) sits in the same session as the taps before it, and a failure names its build.

| Header | Value | Example |
| --- | --- | --- |
| `X-Session-Id` | The tracker's `session_id` | `019b3a5e-…` |
| `X-Platform` | `ios` or `android` | `ios` |
| `X-App-Version` | The version, without the build | `1.2.0` |
| `X-App-Build` | The build number | `57` |

Each is at most 64 characters of letters, digits, `.`, `_`, `+`, `-`. A value that is not is left out, not refused. A request without them works; its events lack the fields.

| Call | Body | Answer |
| --- | --- | --- |
| `POST /leagues` | `{name, team_name, size, season_start_date?}` · `size` is 2 to 8, odd sizes too · the date is a Monday; default is the next Monday whose noon Central is ahead | 201 `{league_id, team_id, size, season_start_date, invite_code, share_url}` · `share_url` is the invite link ([invite-links.md](invite-links.md)) |
| `POST /leagues/join` | `{invite_code, team_name}` · the code is 6 characters (`leagues/{id}.invite_code`, also in the answer of `POST /leagues`); send what the person typed: any case, spaces and hyphens are accepted | 200 `{league_id, team_id}` |
| `PUT /leagues/{league_id}/size` | `{size}` · 2 to 8 · owner only, while the league is `forming`, never below the people who are in | 200 `{league_id, size, previous_size, teams_joined, teams_moved}` |
| `POST /leagues/{league_id}/draft/start` | none | 200 `{league_id, status: "drafting"}` · owner only, when every seat is taken |
| `POST /leagues/{league_id}/draft/picks` | `{city_id}` | 200 `{league_id, team_id, city_id, pick_number, complete, season_start_date}` |
| `PUT /leagues/{league_id}/lineup` | `{slots: {rain_1, rain_2, snow_1, snow_2, temperature_1, temperature_2, flex, bench}}` · each value a `city_id`, together exactly the team's eight cities | 200 `{league_id, week, team_id}` · `week` is the week that was edited |
| `POST /leagues/{league_id}/swaps` | `{drop_city_id, add_city_id, undo?}` · `undo: true` when this reverses an earlier swap | 200 `{league_id, week, team_id, drop_city_id, add_city_id}` |
| `PUT /leagues/{league_id}/team` | `{name}` · 1–32 characters, not the name of another team in the league | 200 `{league_id, team_id}` |
| `PUT /me` | `{display_name}` · 1–32 characters | 200 `{}` |
| `POST /team-names/suggest` | `{name?, not_these?}` · a funny team name for the field at sign-up; `not_these` on regenerate ([team-names.md](team-names.md)) | 200 `{team_name, source}` |
| `PUT /me/photo` | `{image_base64}` · a JPEG or PNG of at most 40 KB (40,960 bytes), base64 without a `data:` prefix | 200 `{content_type, bytes}` |
| `DELETE /me/photo` | | 200 `{}` |
| `PUT /me/character` | `{character}` · one of snowman, penguin, sun, drop, bolt, bear, cactus, yeti | 200 `{character}` |
| `DELETE /leagues/{id}/membership` | | 200 `{league_id, team_id, league_deleted, new_owner_uid}` |
| `PUT /leagues/{id}/seen` | `{week}` · a week that is final | 200 `{league_id, week, last_seen_result_week}` |
| `POST /client-problems` | `{ref, kind, message, league_id?, screen?, app_version?, platform?, api_error_ref?, detail?}` | 202 `{ref}` |
| `GET /health` | | 200 `{ok: true}` · no token |

Notes:

- **Season start.** If the draft ends after the planned start, the season moves to the next Monday. The answer of the last pick (`complete: true`) carries the final `season_start_date`, and so does the league document. Do not keep the one from the create answer.
- **Draft.** Picks follow seat order and reverse each round. Whose turn it is: with `n = draft_picks.length` and `size`, the round is `n ÷ size` and the seat is `n mod size`, counted from the other end in odd rounds. The pool is `leagues/{id}.city_ids`; a city is free when no entry of `draft_picks` has it. The draft fills slots in order: a team's first pick is `rain_1`, its eighth is `bench`.
- **Lineup.** Always the week after `current_week`. It locks on that week's Monday at 12:00 America/Chicago by the server clock (`weeks/{n}.locks_at`). After the lock the API answers 409 `lineup/locked`.
- **Free-city swap.** Trades one of the team's cities for a city no team holds. A city is free when it is in `leagues/{id}.city_ids` and in no lineup of next week. It applies from next week on: the current week keeps scoring its locked lineup. The added city takes the dropped city's slot.
- **Undo.** There is no undo route and no swap record. To undo, send the same swap with the two cities reversed and `undo: true`. The same rules apply: the city to drop must still be on the team and the city to add must still be free, or the answer is `swap/not_on_team` or `swap/city_taken`. `undo` only names the record (`server.swap.undone`). After the week locks, the locked week keeps the swap and the reverse swap changes the week after.
- **Profile picture.** Crop to a square and shrink to 192 × 192 before upload (JPEG quality about 80 is 5 to 15 KB). The server stores it in `profiles/{uid}`: `{photo: Blob, content_type, updated_at}`. Read that document for the owner of each team (`teams/{id}.owner_uid`); no document = no picture, so show the Google account picture or initials. Listen to it, or cache by `updated_at`. Only accounts that are not anonymous may read a profile: in the anonymous look-around do not ask, and show the sample's characters. A person finishes onboarding without a picture.
- **Character.** `PUT /me/character` stores it in `profiles/{uid}.character`, beside the picture. Show the picture if `photo` is there, else the character, else initials. Removing the picture keeps the character.
- **Seen results.** When the person has looked at a final week's result, send `PUT /leagues/{id}/seen`. Read `leagues/{id}/members/{own uid}.last_seen_result_week` (absent = none): a final week above it is new. It only moves forward, so a late call from another phone is harmless.
- **Problem reports.** A report from any account, an anonymous one too, leaves the log line and an event. The cap is 20 in ten minutes for one account.
- **Debug sign-in.** Email and password is for agents and debugging. In dev it may be limited to accounts that backend made (`make debug-account-dev`); another account then gets `403 auth/google_required` on every route that changes something. Ask lane backend for an account.
- **Change the size (the stepper).** `PUT /leagues/{id}/size` changes `leagues/{id}.size` and `city_ids` under a listener. If a person left and a seat in the middle is free, a smaller size moves the team in the last seat into it: that team gets a new `team_id` (`teams/{team_id}`, `members/{uid}.team_id`, `users/{uid}.leagues[id].team_id`). While a league is `forming`, read `team_id` from the listener and do not keep the one from the join answer.
- **Bye weeks.** A league of odd size has one team that sits out each week. That week's `matchups` collection holds one more document, with the id `bye`: `bye: true`, `home_team_id` is the team, `away_team_id` is null, the `home_*` fields are filled as in a game, `away_slots` is `[]`, every other `away_*` field and `home_win_chance` are null. A real game has no `bye` field. The team sets its lineup as in any week and its points count in `points_for`. Show "Bye week" in place of the opponent, and no win chance. Seven teams: one bye each in seven weeks. Five teams: two teams have two byes. Three teams: byes of 3, 2 and 2. A league of even size never has a `bye` document.
- **Leave a league.** `DELETE /leagues/{id}/membership` works while the league is `forming` (the lobby). The seat is free again and the invite code works for it. If the owner leaves, the member who joined first becomes owner (`new_owner_uid`; their `members` document and `users/{uid}.leagues` entry change, so a listener sees it). The last person to leave removes the league and its code (`league_deleted: true`): expect the league document to disappear under a listener. After the draft starts the answer is `409 league/leave_after_draft`.
- **More than one league.** A person may be in many leagues. Each entry of `users/{uid}.leagues` has `joined_at` (entries made before December 30 have none: treat as oldest). Open the newest, or offer a choice.
- **Renames.** `PUT …/team` and `PUT /me`. The rules refuse a direct write. A person's document is created by the first `PUT /me` if it does not exist yet.
- **Client problems.** Mint the ref in the app: `C-` and 8 characters from `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`. Show the same ref to the person. `message` is at most 2000 characters and `detail` 8000. An anonymous account may call it.

## Errors

Every failure answers with a 4xx or 5xx and this body:

```json
{"code": "lineup/locked", "userMessage": "Week 5 is locked.", "ref": "R-7K2M9QXA"}
```

- `code` is stable. Branch on it.
- `userMessage` is a sentence that can be shown as it is.
- `ref` is what support asks for. Show it small on the error surface, and put it in the `client.api.failed` event.

| Code | Status | Meaning |
| --- | --- | --- |
| `auth/missing_token` | 401 | No `Authorization` header. |
| `auth/invalid_token` | 401 | Expired or bad ID token. Refresh it and retry once. |
| `auth/google_required` | 403 | Anonymous account, or a provider that is not allowed. Start the Google link flow. |
| `auth/invalid_scheduler_token`, `auth/not_scheduler` | 401, 403 | Scheduler routes only. The app never sees these. |
| `request/invalid` | 400, or another 4xx such as 413 or 415 | The body does not match the table above, is too large, or is not JSON. A bug in the app. |
| `request/invalid_name` | 400 | A league, team or display name is empty or longer than 32 characters. |
| `request/not_found` | 404 | No such route. |
| `league/invalid_size` | 400 | Size is not a whole number from 2 to 8. |
| `league/owner_only` | 403 | Only the owner changes the size. |
| `league/size_locked` | 409 | The draft has started: the size is fixed. |
| `league/size_below_joined` | 409 | Fewer seats than people who are in. `userMessage` says how many are in. |
| `league/invalid_start` | 400 | `season_start_date` is not a Monday, or its noon Central has passed. |
| `league/exists` | 409 | Seed only. |
| `league/not_found` | 404 | |
| `league/not_member` | 403 | The person is not in this league. |
| `league/invite_not_found` | 404 | No league has that code. Each one counts toward `league/too_many_attempts`. |
| `league/already_member` | 409 | |
| `league/full` | 409 | No open seat, or the draft has started. |
| `league/team_name_taken` | 409 | Another team in the league has the name (any letter case). |
| `draft/owner_only` | 403 | |
| `draft/already_started` | 409 | |
| `draft/league_not_full` | 409 | |
| `draft/not_open` | 409 | Not started, or over. |
| `draft/not_your_turn` | 409 | |
| `league/too_many_attempts` | 429 | Five wrong invite codes from this account in ten minutes. The next join works when the oldest is ten minutes old. |
| `profile/invalid_character` | 400 | Not one of the eight characters. |
| `seen/week_not_final` | 400 | That week is not final yet. |
| `photo/invalid_type` | 400 | The bytes are not a JPEG or a PNG. |
| `photo/too_large` | 413 | More than 40 KB. Shrink it and send again. |
| `league/too_many_leagues` | 409 | The person is in 5 leagues already (made or joined). Leaving one makes room. |
| `photo/too_many` | 429 | More than 10 picture changes in ten minutes. |
| `team_name/too_many` | 429 | More than 20 team name ideas in ten minutes. Keep the name that is in the field and show no error. |
| `events/too_many` | 429 | More than 3,000 events in ten minutes from one account. Keep the batch and send it again after 60 seconds. |
| `problem/too_many` | 429 | More than 20 problem reports in ten minutes from one account. Drop the report; do not retry in a loop. |
| `league/leave_after_draft` | 409 | The draft has started; a team is part of the schedule. |
| `request/busy` | 409 | Several people changed the same league at the same instant and Firestore gave up, also after the server's own three tries. Nothing was written. Send the same request again. |
| `draft/city_unavailable` | 409 | Taken, or not in this league's pool. |
| `lineup/league_not_active` | 409 | The draft is not finished, or the season is over. |
| `lineup/season_over` | 409 | The current week is the last. |
| `lineup/locked` | 409 | Monday noon Central has passed and the week-close run has not yet opened the next week. Also for a swap. |
| `lineup/not_your_roster` | 400 | The slots are not exactly the team's eight cities. |
| `swap/not_on_team` | 409 | |
| `swap/city_taken` | 409 | A team holds it, or it is not in the pool. |
| `ingest/source_unavailable` | 502 | Scheduler routes only. |
| `weather_maps/source_unavailable` | 502 | Scheduler routes only. |
| `weather_maps/not_found` | 404 | A picture URL of the emulator that names no stored picture. |
| `run/leagues_failed` | 500 | Scheduler routes only. |
| `server/internal` | 500 | A fault on our side. The ref finds it. |

`spec/unit/docs.spec.ts` fails when the code has a code that this table does not list.

## The tracker

One interface. The screens call only this. The tracker sends every event to `POST /events`; the server stores it in Firestore `/events`, sends it to Mixpanel and writes the log line. The app needs no Mixpanel key.

```dart
abstract class Tracker {
  /// A user action. [event] is `client.<feature>.<action>`, from docs/events.md.
  /// [properties] is flat: String, num or bool values only.
  void track(String event, {String? leagueId, int? week, Map<String, Object> properties = const {}});

  /// Call when an account exists (anonymous or Google), and again after the Google link.
  void identify(String uid);

  /// Call on sign-out. Starts a new session id.
  void reset();
}

/// Sends batches to POST /events.
class ApiTracker implements Tracker { … }

/// For tests and for running without Firebase: keeps events in memory.
class DebugTracker implements Tracker { final List<TrackedEvent> events = []; … }
```

`POST /events`, signed in (an anonymous account too), answers 202 `{stored, duplicates}`:

```json
{"events": [{
  "event_id": "019b3a5e-…",          // a UUIDv7 that the app makes; the same id sent again is stored once
  "event": "client.lineup.saved",     // ^client\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$, at most 100 characters
  "session_id": "…",                  // one id per app launch, new after reset(); at most 64
  "league_id": "…",                   // optional, at most 64
  "week": 5,                          // optional, an integer
  "seq": 41,                          // rises by one for each event of a session; a gap says events were lost
  "client_ts": 1798675200123,         // when the app made the event, milliseconds since 1970 UTC
  "screen": "week+city",              // where the person was; at most 64
  "platform": "ios",                  // at most 32; default: the X-Platform header
  "app_version": "1.2.0",             // the version alone; at most 32; default: the X-App-Version header
  "app_build": "57",                  // at most 32; default: the X-App-Build header
  "os_version": "26.2",               // at most 32
  "device_model": "iPhone17,1",       // at most 64
  "account": "google",                // anonymous, google or password
  "looking": false,                   // a look around the sample league
  "past": false,                      // the week on screen has ended (week is that week)
  "properties": {"slot": "flex"}      // at most 30 keys of at most 64 characters; text (at most 1,000), numbers, true/false
}]}
```

- 1 to 20 events in a batch. Only `event_id`, `event`, `session_id` and `properties` are required: send the others on every event when the app knows them. Leave a field out; do not send null. Any other field is refused (`400 request/invalid`), and one bad event refuses the whole batch.
- Collect events and send a batch every few seconds, when 20 wait, and when the app goes to the background. Keep a batch until the 202 arrives, and send it again with the same ids after a failure: nothing is stored twice.
- The cap counts events, not batches: 3,000 in ten minutes for one account (five a second without a pause), then `429 events/too_many`. A refused batch is not counted: keep it and send it again after 60 seconds. The refusal is an event and a log line with `events_dropped`.
- `client_ts` becomes the event's time in Mixpanel, so order and gaps inside a batch survive. An old `client_ts` (a queue kept on disk across a kill) is never refused: older than five days or in the future, Mixpanel gets the receive time, and the event keeps `client_ts` as a property.
- The server sets its own time (`created_at`, and `received_at` in Mixpanel) and the `user_id`. The app cannot read events back.
- The server keeps a Mixpanel profile for each account, by uid: email, name, sign-in provider, created time, league ids and team names. The app does nothing for it.

A direct write to Firestore `/events` is refused since December 30 (the rules allow no client access there).

Rules for the screens:

- `client.page.viewed` once per screen, from the shell, not from each widget.
- `identify` on sign-in, `reset` on sign-out.
- A failed `track()` must never break a screen. Catch it and report it as a client problem.
- Track the action **after** the API confirms it (`client.lineup.saved` on the 200), and `client.api.failed` with the `ref` on a failure.

## When something goes wrong in the app

1. An API call fails → show `userMessage`, keep `ref`, `track('client.api.failed', {ref, code, status, route})`.
2. The app itself fails (an exception, a listener error, no answer from the API) → mint a `C-` ref, show it, `track('client.problem.reported', {ref, kind})`, and `POST /client-problems` with the same ref, the message, and the stack in `detail`. Put the server's `R-` ref in `api_error_ref` when there is one.

Either way, one ref finds the log line and the events. [runbook.md](runbook.md) shows how.
