# Runbook

Everything here runs on this Mac against the Firebase emulators. Nothing reaches a cloud project.

## What you need

- Node 24 or later.
- Java 17 or later, for the emulators. The repo pins `firebase-tools` 13, the last major version that runs on Java 17. Version 14 and later need Java 21.
- Nothing global. `make` installs the project's own packages with `npm ci`.

## Run it

From `backend/`:

```
make dev        # emulators + API in the background, then the Fisher Hall seed
make dev-stop   # stops both, by the pids make dev saved
```

`make dev` prints where things are:

| Thing | Where |
| --- | --- |
| API | http://127.0.0.1:8090 |
| Firestore emulator | 127.0.0.1:8188 |
| Auth emulator | 127.0.0.1:9199 |
| API log (JSON lines) | `.local/api.log` |
| Emulator log | `.local/emulators.log` |
| Seed log (JSON lines) | `.local/seed.log` |
| Events, the stand-in for Mixpanel | `.local/mixpanel.jsonl` |

`make test` starts its own emulators on other ports (8288, 9299; `firebase.test.json`), so the tests run while `make dev` is up.

The emulators keep data in memory. `make dev-stop` discards it, and the next `make dev` seeds again.

Ports 3000 and 4317 belong to other work on this machine. `make dev` uses 8090.

## Test it

```
make test          # lint, typecheck, unit tests, then the emulator tests on fresh emulators
make play-week     # only the scripted full week, with every log line printed
```

`make test` starts its own emulators on the same ports, so run `make dev-stop` first.

## The seeded league

Fisher Hall (`leagues/fisher-hall`) is eight teams, played through the API's own services to **Sunday 27 December 2026, day 6 of week 4**. That is the moment the app's bundled sample shows: Lake Effect Mob 106.9, Dew Point Dynasty 104.6, week still live.

Sign in on the Auth emulator with any of these, password `fisher-hall`:

`soren@`, `michael@`, `nick@`, `brent@`, `jack@`, `rohit@`, `jordan@`, `patrick@` `fisher-hall.test`

Soren owns Lake Effect Mob (`team-1`). Jack owns Dew Point Dynasty (`team-5`). Team names, rosters and seats are those of the app's bundled sample (`app/assets/ui/sample-league.json`).

The records and the order of the standings are those of that sample too. Some point totals differ, for two reasons in the prototype's data: it takes weeks 1 and 2 from NOAA's weekly archive (a tenth here and there), and it has no daily report for Fairbanks and Juneau, which score here (Polar Vortex and Heat Dome have more points).

```
TOKEN=$(curl -s -X POST 'http://127.0.0.1:9199/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=emulator' \
  -H 'Content-Type: application/json' \
  -d '{"email":"soren@fisher-hall.test","password":"fisher-hall","returnSecureToken":true}' | python3 -c 'import sys,json;print(json.load(sys.stdin)["idToken"])')
```

**The seed stops in the past.** Today is after week 5's Monday noon, so the API answers `lineup/locked` for Fisher Hall until you move it to today:

```
curl -s -X POST http://127.0.0.1:8090/internal/week-close
curl -s -X POST http://127.0.0.1:8090/internal/weather-maps
```

The weather maps run on the emulator stores the app's own sample pictures (`app/assets/weather/`) in `.local/weather-maps/` and serves them at `/weather-maps/files/...`. `make dev` does not call it: run the line above once. With `INGEST_SOURCE=live` it asks NOAA.

After that, `PUT /leagues/fisher-hall/lineup` edits the week after the current one. The recorded weather ends on 27 December, so later weeks stay `pending` unless you ingest live data (below).

## Run the scheduler jobs by hand

On the emulator the OIDC check is bypassed, and each bypass leaves an `auth.oidc.bypassed` line.

```
curl -s -X POST http://127.0.0.1:8090/internal/ingest
curl -s -X POST http://127.0.0.1:8090/internal/score
curl -s -X POST http://127.0.0.1:8090/internal/week-close
```

Ingest reads recorded reports from `fixtures/cli/` (30 November to 27 December 2026). A day with no recording fails like a failed request. To read the real source in place of the recordings:

```
make dev-stop && INGEST_SOURCE=live make dev
```

That makes one request per day to Iowa Environmental Mesonet, 8 per run.

## Find an error by its ref

A person sends a screenshot with `R-7K2M9QXA` (from the server) or `C-7K2M9QXA` (minted by the app).

**On this Mac:**

```
grep R-7K2M9QXA .local/api.log | python3 -m json.tool      # the log line: code, route, user, league, week, details
grep R-7K2M9QXA .local/mixpanel.jsonl                       # the server.request.failed event
```

The log line has a `request_id` label. Everything else that request did has the same id:

```
grep <request_id> .local/api.log .local/mixpanel.jsonl
```

**In the cloud, later** (Logs Explorer):

```
labels.error_ref="R-7K2M9QXA"
labels.request_id="<request_id>"
labels.league_id="<league_id>" AND labels.week="4"
```

And in Firestore, `events` where `properties.ref == "R-7K2M9QXA"`. In Mixpanel, filter any event on `ref`.

What the line tells you:

- `code` is the stable reason (`lineup/locked`, `draft/not_your_turn`, …). [flutter-contract.md](flutter-contract.md) lists them.
- The details of that reason are on the same line: `locks_at`, `turn_team_id`, `pick_number`, `league_status`, `validation`.
- A 5xx line has `error_stack`.
- `session_id`, `platform`, `app_version` and `app_build` say which app sent the request.

## Find what a person did

Everything a person did, in order, with the server's side between the taps:

```
grep '"user_id":"<uid>"' .local/mixpanel.jsonl             # on this Mac: every event of the person
grep '"session_id":"<session_id>"' .local/mixpanel.jsonl   # one session: taps (client.*) and what the server did (server.*)
```

In the cloud: Mixpanel, the person's profile (search by email or name; the profile's id is the uid), then their activity feed. Client events are in the order of `client_ts` and numbered by `seq`: a gap in `seq` says that the app lost events. In Logs Explorer: `labels.user_id="<uid>"`, or `jsonPayload.session_id="<session_id>"`.

A refusal is there too, for every caller: event `server.request.failed` with `code`, `route` and the details. A failure that did not stop the request or the run is `server.problem.recorded`, with the name of its log line in `name`.

## Find out why a city has no points

1. Open the matchup: `leagues/{id}/weeks/{n}/matchups/{m}`. The slot has `status` and `reason`.
2. `pending` with "Waiting for reports" or "No complete report this week": look at `cities/{city_id}/readings/` for the week's seven dates. A missing date is a missing report.
3. The ingest lines say whether the station reported: `grep ingest.day.read .local/api.log` shows `missing_station_ids` for each day.
4. A reason that names the city ("… has too little snowfall history …") is eligibility, from `data/cities.json`. It is not a fault.

## People acting at the same instant

Two people cannot take the same seat, pick or free city: each action is one Firestore transaction, and a team's document id is its seat. When several act on one league at once, Firestore makes them take turns, and a transaction that loses can be closed. The server tries it again (`api.transaction.retried`), then answers `409 request/busy`. `make stress-join` proves the end state: 50 rounds of 24 people racing for 12 seats, about 10 minutes. On the emulator such a race is slow (a lost transaction waits about 11 s for a lock). A refusal whose log line carries `transaction_runs` came from a later run of the same transaction: the SDK ran it again without a word. If the refusal makes no sense (a league that the same request should have found), the first run was probably written and only its answer was lost; check the data, not the answer.

## Known gaps

- **A city with no report station never scores**, so it is in no draft pool (`poolCityIds`). No city is in that state today: Cheyenne replaced Jackson on December 30. To replace a city: change its row in `data/stations.csv`, put its station's history into the prototype archive, then `node scripts/build-cities.mjs`, add its reports to `fixtures/cli/`, rebuild `fixtures/prototype/`, release, and delete the old `cities/{id}` document.
- **A report that is late for the close is lost for that week.** A final week never changes (architecture.md). If a station's Sunday report is not in by Monday noon Central, that city's slot stays `pending` with no points for that week. `grep ingest.day.read` shows which stations were missing.
- **Fairbanks and Juneau** use the report ids `PFAI` and `PJNU`, added in `scripts/build-cities.mjs`. The prototype's station list has none for them.

## Find out why a weather layer is old

Read `weather_maps/<layer>`: `observed_at` is the weather's time, `last_error` and `failing_since` say whether the feed fails now. In the log, `weather_maps.layer.failed` has the cause and a ref for each failed try, and `weather_maps.layer.read` shows each look (`unchanged` means NOAA had nothing newer: the delay is theirs). The last good picture stays in the bucket while a feed fails.

## Find out why team names are not from the model

Read the events `server.team_name.suggested`: `fallback_reason` says why (`no_key`: the secret `openrouter-api-key` is missing or `fs-api` was not released after it; `timeout`, `error`: see the log line `team_name.model.failed`, whose `error_message` has the model's answer, for example no credit; `rejected`: see `team_name.model.rejected`, whose `model_text` shows what the filter refused). Many `timeout` = the model is too slow for the 1.2 s limit: try another `PUN_MODEL`.

## An invite link opens the browser, not the app

Check in this order. The app build has the domain (iOS: Associated Domains; Android: the intent filter). `curl -i https://fantasy-snowfall-dev.web.app/.well-known/apple-app-site-association` answers 200 with `application/json` and the right app id. On Android, the build's signing key is in `assetlinks.json` ([invite-links.md](invite-links.md)). Apple caches its file for a day or more. A link that is typed or pasted into the browser's address bar never opens the app: tap it in Messages or Notes.

## Find out why a week did not close

`grep 'server.week' .local/api.log`. Each run leaves `server.week_close.completed` with `leagues_checked`, `weeks_closed`, `weeks_opened`. A league moves only when its `status` is `active` and the Monday noon of its next week has passed. The run is safe to repeat: `curl -X POST …/internal/week-close`.

## Rebuild the data files

These read the prototype at the repo root (read only) and write into `backend/`. Run them from `backend/`.

| Command | Writes |
| --- | --- |
| `node scripts/build-cities.mjs` | `data/cities.json`: eligibility and weekly normals from the prototype's archive. |
| `node scripts/build-prototype-expectations.mjs` | `fixtures/prototype/season.json` (what the prototype's scorer gives) and `fixtures/cli-sample/2026-12-27.json`. |
| `node scripts/record-cli-fixtures.mjs <from> <to>` | `fixtures/cli/<date>.json`: recorded climate reports, cut down to our stations. Makes one request per day. |

## Traps

- `make test` and `make dev` use the same ports. Stop one before the other.
- firebase-tools 13 keeps its emulator jars in `~/.cache/firebase/emulators` and removes versions it does not use. Another project on this machine with a newer firebase-tools downloads its jar again on its next run.
- The API reads the clock only through one function. Tests set it. Nothing else may call `new Date()` to decide a lock.
- The tests are in `spec/` and end in `.spec.ts` on purpose. The prototype's `npm test` at the repo root runs every `*.test.*` file and everything under a folder named `test`, and the emulator tests cannot pass there.
