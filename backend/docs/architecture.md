# Architecture

Fantasy Snowfall's backend is one HTTP service, `fs-api`, in front of Firebase Auth and Firestore. Today it runs only on the Firebase emulators on a Mac. No cloud project exists. [deploy.md](deploy.md) lists what Michael must approve before one does.

## The parts

| Part | What it is |
| --- | --- |
| `fs-api` | Node 24, TypeScript, Fastify. One Cloud Run service later. Every authoritative write goes through it. |
| Firebase Auth | Anonymous on first launch, linked to Google when a person creates or joins a league. Email and password only for debugging and agents. |
| Firestore | The default database. The app reads it directly with listeners. [data-model.md](data-model.md) |
| Cloud Storage | One bucket of public weather map pictures, written by the weather maps run. [weather-maps.md](weather-maps.md) |
| Cloud Scheduler | Calls four routes with an OIDC token: ingest, score and week-close, each hourly, and weather maps every 5 minutes. The week turns on Monday at 12:00 America/Chicago; the week-close run does nothing at any other hour. |
| Mixpanel | Receives every event, and a profile for each person. On the emulator a local file stands in for it. |

There are no Cloud Functions, no triggers and no second deploy unit.

## Who writes what

- **The app writes nothing to Firestore.** Its `client.*` events go to `POST /events`, which checks them, caps them for each account and stores them.
- **Everything else goes through `fs-api`:** create and join a league, the draft, next week's lineup, a free-city swap, a rename. Each is one Firestore transaction, so two people cannot both take the last seat, the same pick or the same free city. Each goes through one wrapper, `act()`, which runs the transaction and then records the action, so no action exists without its event and its log line.
- **Only the scheduler runs write** readings, scores, standings and the current week.

The app reads leagues, teams, lineups, matchups, standings, cities and readings straight from Firestore.

**Derived state is not stored.** `leagues/{id}.current_week` is the one source for which week is live and which lineups are locked. A team's cities are its lineup for the week it can still change. Matchups and standings are derived too, but the app cannot compute scores, and every score run rebuilds them from nothing, so they cannot drift.

## Code map

All of it is in `backend/src`.

| File | Job |
| --- | --- |
| `server.ts`, `runtime.ts`, `config.ts` | Start the process. The config stops the process on a missing or contradictory setting. |
| `app.ts` | Routes, sign-in, request ids, the one log line per request, the error contract. |
| `auth.ts` | Who may play (Google, or password where allowed) and the Cloud Scheduler OIDC check. |
| `leagues.ts` | The player actions: create, join, draft, lineup, swap, rename. `act()` wraps each one. |
| `model.ts` | The shape of every document and the one place that knows its path (`refs()`). |
| `run.ts` | What the three scheduler runs share: `run()` records a run, `eachLeague()` keeps one bad league from stopping the rest. |
| `ingest.ts` | Reads NWS daily climate reports and stores raw readings. |
| `weather_maps.ts` | The weather maps run: fetches each NOAA map once, stores the picture, writes `weather_maps/{layer}`. `png.ts` reads and writes the PNGs for the radar conversion. |
| `team_names.ts` | A funny team name for a person: a small model through OpenRouter when there is a key, a built-in generator in every other case ([team-names.md](team-names.md)). |
| `scoring.ts` | The pure scoring function, ported from the prototype. No database, no clock. |
| `projection.ts` | Projected points, expected final points and the win chance, ported from the prototype. Pure. Reads `data/prior-weeks.json` (each city's weekly weather of the last five years). |
| `score.ts` | The score run: lineups + readings → matchups and standings. |
| `week_close.ts` | Moves leagues to the next week at Monday noon Central. |
| `game.ts`, `time.ts` | League rules and the calendar, with no database. |
| `log.ts`, `track.ts`, `errors.ts`, `ids.ts` | Log lines, events, error refs, UUIDv7. |
| `problems.ts`, `profile.ts`, `limit.ts` | A failure that does not end a request or a run, as a log line and an event. The person's profile for the analytics tool. The caps for each account. |
| `seed.ts` | The sample league "Fisher Hall" on the emulator. |

Outside `src`: `backend/hosting/` holds the static invite link host ([invite-links.md](invite-links.md)). No code of `fs-api` runs there.

## A week

A scoring week is Monday to Sunday. The league turns to the next week on **Monday at 12:00 America/Chicago**, after Sunday's reports are in. Server time decides.

- `current_week` on the league is the week being played. Its lineups are locked.
- A person edits only the lineup of `current_week + 1`, until that week's Monday noon.
- Before the season, `current_week` is 0 and week 1 is the one to edit.
- A season starts on a Monday that is still ahead. If the draft ends after that Monday's noon, the season moves to the next Monday, so no week is played on weather known at the draft.

The three scheduler runs:

1. **Ingest** (hourly). Fetches the last 8 days of NWS Daily Climate Reports from Iowa Environmental Mesonet, one request per day, the same source as the prototype's `scripts/update-live.mjs`. It writes a reading only when it changed.
2. **Score** (hourly). For every active league: scores the week in play to date from the stored readings and that week's lineups, makes a closed week final if it is not yet, projects next week from its lineups as they stand, and rebuilds the standings from the final weeks. Each game also gets its projection, its expected finish and the home team's win chance, so both people see one number. It writes a document only when its content changed.
3. **Week-close** (hourly; it acts at the first run after Monday noon). For every active league, for every week whose Monday noon has passed: `current_week` moves on (which makes the week before final and locks the new week's lineups), each team gets a copy of its lineup for the week after, and the league is scored. After week 7 the league becomes `complete`.

**The weather source is the NWS Daily Climate Report, and a final week never changes.** The first scoring after a week closes makes its games final, from the reports in Firestore at that moment. No later run scores that week again: a report that arrives or is corrected afterwards moves nothing, and no other source (such as NOAA's archive, which the prototype switches to after about 8 days) replaces it. So a result a person saw on Monday is the result for good. The cost: a city whose Sunday report is not in by Monday noon Central scores nothing at that position for that week. (Ruling of December 29.)

A league with bad data does not stop a run: the run logs that league with its id and a ref, finishes the others, and then answers 500 so that the scheduler shows the failure.

All three are idempotent. A second run with the same inputs writes nothing, and a late run catches up. `spec/emulator/full-week.spec.ts` proves both.

## Scoring

`scoring.ts` is a port of the prototype's `public/scoring` with its default rules.

- Rain: 1 point per 0.1 in. Snow: 0.5 points per 0.1 in. Temperature: 0.2 points per 0.1 °F away from the city's normal for that ISO week.
- Flex takes the best of the three, once. A tie keeps rain, then snow, then temperature.
- A week in progress is scored to date. A closed week needs all 7 days for rain and snow and 6 for temperature. **A missing report is never a dry day**: the slot stays `pending` with no points.
- A city can start at snow only if it had 5 snowy weeks in the baseline seasons.

Normals and eligibility come from `data/cities.json`, built from the prototype's 20-year archive by `scripts/build-cities.mjs`.

`spec/unit/scoring.spec.ts` feeds the prototype's own inputs to the port and requires the prototype's output for all 72 cities, 4 positions and 4 weeks of the sample season, and for every team total. Week 4 gives Lake Effect Mob 106.9 and Dew Point Dynasty 104.6.

## Records

The rule is Michael's: if a failure cannot be diagnosed from the logs alone, the logging is not enough. [events.md](events.md) lists every name and field.

- **One request line per request**, in Cloud Logging's JSON shape: `api.request.completed` or `api.request.failed`. Labels carry `user_id`, `league_id`, `week`, `request_id` and `error_ref`.
- **One log line and one event per scheduler run**, plus a line per day ingested and per league scored.
- **Every change a person makes** leaves a `server.*` event. Every event goes to both Firestore `/events/{uuidv7}` and the analytics sink, and `track()` writes a log line of the same name first. So a request that changes something leaves its request line and one line per event.
- **Every error** gets a ref `R-XXXXXXXX`. The client receives `{code, userMessage, ref}`. The log line carries the same ref, and so does a `server.request.failed` event, for every caller (up to a cap for each account; a fault of ours is always an event).
- **Every tap and gesture in the app** is a `client.*` event, sent in batches to `POST /events`. Each carries the session, a sequence number, the time of the tap, the screen, the app's version and build, and the phone.
- **The app says who it is on every request** (headers for session, platform, version and build), so a server event sits in the same session as the taps before it.
- **A failure that does not end a request or a run** (a league that a run failed on, a day of weather that did not load, a retried transaction) is a log line and a `server.problem.recorded` event under one ref.
- **Each person has a profile in Mixpanel** under the uid of their events: email, name, sign-in provider, leagues and team names.
- **A test goes through every registered route** and fails when one leaves no event or no log line, on success or on refusal (`spec/emulator/routes.spec.ts`, "every route leaves an event and a log line").
- **Client problems** arrive at `POST /client-problems` with the client's own `C-` ref, and leave a log line and an event under that ref.

## Environments

| | `emulator` | `dev` (later) |
| --- | --- | --- |
| Project id | `demo-fantasy-snowfall` | the one real project |
| Auth, Firestore | emulators on this Mac | cloud |
| Scheduler OIDC check | bypassed, and each bypass is logged | enforced |
| Events | local file | Mixpanel |
| Weather | recorded fixtures (or live, by choice) | live |
| Password sign-in | open | `PASSWORD_SIGN_IN`: `open`, `our_accounts` (only accounts with the claim `debug_account`) or `off`. Unset = off. |

`config.ts` refuses a mix: an emulator run with a real project id or a Mixpanel token does not start, and a dev run with emulator hosts does not start.

## What changed from the proposal

1. **Readings are daily, not hourly.** `cities/{city_id}/readings/{YYYY-MM-DD}`. The game scores NWS daily climate reports. There is no hourly reading to store.
2. **A lineup holds all eight cities, not only starters.** A free-city swap changes the roster from next week on, and the current week must keep scoring its locked lineup. So each week's lineup is a full snapshot.
3. **Week-close does not compute scores itself.** It moves the week and calls the same score run. One code path makes final scores.
4. **Lineups lock when their week begins**, not at week-close of the week before. That is the ruling: a person chooses for next week until Monday noon.
5. **There is no swap record.** A swap rewrites next week's lineup, and an undo is the same swap in reverse.
6. **Standings hold team ids, not names.** A team can be renamed. The app joins the name from `teams`.
7. **The league document holds the draft** (`draft_picks`, `city_ids`). One document makes a pick atomic.
8. **Server events were added** next to the client events: `server.league.created`, `server.draft.picked` and so on. The server knows an action committed even when the app crashes before it tracks.
9. **`client.problem.reported` is a log line name here.** The event the server writes for it is `server.client_problem.received`.
10. **Fields that repeat another document are gone:** `weeks.status`, `lineups.locked_at`, `leagues.team_count`, `teams.city_ids`. See "Derived state is not stored" above.
11. **Renames go through the API**, not the client SDK, so they get the name check, a log line and an event like every other action.
12. **Every city has a daily report.** Cheyenne, WY took the place of Jackson, WY on December 30 (ruling): Jackson's co-op station has no NWS Daily Climate Report and could never score. A city without a report station is still kept out of every draft pool by rule. Fairbanks and Juneau have report ids the prototype's list lacks (`PFAI`, `PJNU`).
