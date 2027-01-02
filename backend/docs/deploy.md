# Deploy to dev

**The dev project exists.** `make setup-dev` ran on December 30, 2026 and made `fantasy-snowfall-dev`. The service is at `https://fs-api-fppwffcgxa-uc.a.run.app`. The script is safe to repeat: it creates only what is missing.

There is one environment: one project, used as dev, with the default Firestore database.

## The one interface

```
cd backend
make setup-dev  PROJECT_ID=fantasy-snowfall-dev BILLING_ACCOUNT=<id> ACCOUNT=<google account> REGION=us-central1
make deploy-dev PROJECT_ID=fantasy-snowfall-dev BILLING_ACCOUNT=<id> ACCOUNT=<google account> REGION=us-central1
```

- `setup-dev` creates the project and everything in it, once, including the first release.
- `deploy-dev` releases a new version of `fs-api`, the Firestore rules, the indexes and the reference data (the 72 cities and the scoring rates in `app_config/mobile`).
- `ios-app-dev PLIST_OUT=<file outside the repo>` registers the iOS app `com.mcmackmedia.fantasysnowfall` once and writes its `GoogleService-Info.plist`. Run it again after Google sign-in is on: the new file then holds the client id.
- `sample-dev` plays Fisher Hall on emulators of its own and copies the league to the project, once. It copies no manager: no account, member or user document, so nobody can change the league. The hourly runs then score it and move it on like any league.
- `debug-account-dev EMAIL=<address> PASSWORD_OUT=<new file outside the repo>` makes an email and password account, or takes the one that exists, and marks it as ours (claim `debug_account`).
- **All of them print their cloud commands and run none.** To run them, add `RUN=1 CONFIRM=<project id>`.
- Both call `scripts/cloud-dev.sh`. Optional inputs: `BUDGET_USD` (default 25, 0 = none) and `MIXPANEL_TOKEN_FILE`.

## What protects the rest of this Mac

Other work on this Mac depends on the active gcloud account and on the application-default credentials. The script:

- puts `--account` and `--project` on every gcloud command;
- never runs `gcloud config`, `gcloud auth login`, `gcloud auth application-default` or the firebase CLI (the firebase CLI on this Mac is logged in as the work account);
- does the Firebase steps with REST calls (`scripts/cloud-rest.mjs`) and the access token of `ACCOUNT`, which it never prints;
- refuses to start if `ACCOUNT` is the account that is active in gcloud;
- fingerprints the gcloud configuration and the application-default credentials at the start, and stops with an error if they differ at the end.

## Before setup: what only Michael can give

| # | Needed | Status |
| --- | --- | --- |
| 1 | `ACCOUNT` with credentials in gcloud, and the billing account id | Done. |
| 2 | A Mixpanel project token, in a file outside the repo (`MIXPANEL_TOKEN_FILE=/path`) | Given on December 30 (dev). Without it no secret is made and `fs-api` runs with Mixpanel off: events go to Firestore and the log, and the start line `api.mixpanel.off` says so. Run `make setup-dev` again with the file to turn it on. `fs-api` sends events to `api.mixpanel.com/track` and people's profiles (email, name, leagues) to `api.mixpanel.com/engage`: a project with EU residency needs the `api-eu` host, which the code does not use now. |
| 3 | The support email for the Google sign-in screen | Open: the console step after setup. |

The iOS app is registered (`make ios-app-dev`, December 30). Its plist is fetched to a file outside the repository.

## What setup creates

| # | Resource | Name | Can it be undone? |
| --- | --- | --- | --- |
| 1 | GCP project, linked to the billing account | `fantasy-snowfall-dev` | Delete the project (30 days to restore). The id can never be used again. |
| 2 | Budget alert on the billing account, for this project only | "Fantasy Snowfall dev", 25 USD a month, mail at 50, 90 and 100 % | Yes. It warns; it does not stop spending. |
| 3 | 13 APIs enabled | Cloud Run, Cloud Build, Artifact Registry, Firestore, Firebase Management, Firebase Rules, Identity Toolkit, Cloud Scheduler, Secret Manager, Cloud Logging, IAM, IAM Credentials, Billing Budgets | Yes |
| 4 | Firebase added to the project | | No |
| 5 | Firestore database, Native mode | `(default)` in `us-central1` | The location is fixed for good. |
| 6 | Sign-in turned on: anonymous, email and password | | **No.** This moves the project to "Firebase Authentication with Identity Platform". |
| 7 | 3 service accounts | `fs-api` (runs the service: Firestore user, log writer, reads one secret), `fs-build` (builds the image), `fs-scheduler` (no role; the scheduler signs its calls as it) | Yes |
| 8 | Secret (only when a Mixpanel token is given) | `mixpanel-token` | Yes |
| 9 | Docker repository | `fs` in Artifact Registry | Yes |
| 10 | Cloud Run service, public, 0 to 2 instances, 512 MiB | `fs-api` | Yes |
| 11 | Storage bucket for build sources (Cloud Build makes it) | `fantasy-snowfall-dev_cloudbuild` | Yes |
| 12 | Firestore rules, one field index, 72 `cities` documents, `app_config/mobile` | | Yes |
| 13 | 3 Cloud Scheduler jobs, hourly | `fs-week-close-dev` (:00), `fs-ingest-dev` (:05), `fs-score-dev` (:20) | Yes |
| 14 | Storage bucket of weather map pictures (approved December 31) | `fantasy-snowfall-dev-weather-maps`, `us-central1`. **Public read** for everyone (`allUsers`: object viewer) on this bucket only; `fs-api` is object admin on this bucket only; objects older than 7 days are deleted | Yes |
| 15 | A fourth Cloud Scheduler job, every 5 minutes | `fs-weather-maps-dev` → `POST /internal/weather-maps` | Yes |
| 16 | Firebase Hosting, default site (approved January 2): the invite link host, static files of `backend/hosting/` only | `https://fantasy-snowfall-dev.web.app` · API `firebasehosting.googleapis.com` | Yes (`make hosting-dev`) |
| 17 | Secret (only when an OpenRouter key is given): the key of the model that writes team names, readable by `fs-api` only | `openrouter-api-key` | Not yet: waits for Michael's key (`make pun-key-dev`) |

Two role bindings that Google adds by itself were removed on December 30, after an IAM read-out: `roles/editor` on the default compute service account, and the builder role on the old Cloud Build account (`<project number>@cloudbuild.gserviceaccount.com`). Nothing of ours runs as either. In a new project, remove them after `setup-dev`:

```
gcloud --account <account> --project <project id> projects remove-iam-policy-binding <project id> --member=serviceAccount:<project number>-compute@developer.gserviceaccount.com --role=roles/editor --condition=None
gcloud --account <account> --project <project id> projects remove-iam-policy-binding <project id> --member=serviceAccount:<project number>@cloudbuild.gserviceaccount.com --role=roles/cloudbuild.builds.builder --condition=None
```

A release was run after the removal to prove that it needs neither.

The API keys (December 30): the iOS key accepts only calls that name the bundle id `com.mcmackmedia.fantasysnowfall` (the app does so by itself; a script must send the header `X-Ios-Bundle-Identifier`), and it keeps the Firebase list of APIs. The Browser key that Firebase made was deleted after 7 days with no request: no web app exists. In a new project:

```
gcloud --account <account> --project <project id> services api-keys list
gcloud --account <account> --project <project id> services api-keys update <iOS key name> --allowed-bundle-ids=com.mcmackmedia.fantasysnowfall --api-target=service=<each service the key lists>
gcloud --account <account> --project <project id> services api-keys delete <Browser key name>
```

A bundle id restriction is a header, which a script can send. It stops casual use of the key; the rules and `PASSWORD_SIGN_IN` are the real gates.

`fs-api` is public because the app calls it. It checks a Firebase ID token on every player route, and on the three `/internal/*` routes it checks the scheduler's OIDC token itself: signed by Google, audience = the service URL, email = `fs-scheduler@…`.

Nothing is created in Mixpanel. No custom domain, no VPC, no load balancer, no always-on instance.

## Monthly cost estimate

For a dev project with a handful of leagues. Free allowances are Google's published ones on December 30, 2026.

| Service | Use each month | Free allowance | Estimate |
| --- | --- | --- | --- |
| Cloud Run | About 2,200 scheduler calls of a few seconds, plus players. Scales to zero. | 2 million requests, 180,000 vCPU-seconds (per billing account) | $0 |
| Firestore | Ingest compares 568 readings an hour: about 14,000 reads a day. Writes only on change. | 50,000 reads and 20,000 writes a day, 1 GiB | $0 |
| Cloud Scheduler | 3 jobs | 3 jobs **per billing account** | $0, or $0.30 if the billing account has other jobs |
| Artifact Registry | About 0.1 GiB for each release kept | 0.5 GiB | $0 at first, then $0.10 per GiB. Old images are not removed. |
| Cloud Build | 2 to 3 minutes a release | 2,500 minutes | $0 |
| Secret Manager | 1 secret version | 6 versions | $0 |
| Cloud Logging | A few MiB a day | 50 GiB | $0 |
| Sign-in (Identity Platform) | A few people | 50,000 monthly users | $0 |
| **Total** | | | **Under $1. The budget alert is at $25.** |

What would raise it: a traffic spike on the public service (capped at 2 instances), or many leagues (Firestore reads grow with leagues times hours).

## After setup

1. **Google sign-in, in the Firebase console** (the one step with no API here, because the console creates the OAuth client): Authentication → Sign-in method → Google → enable, with the support email.
2. Look for the first ingest in Logs Explorer: `jsonPayload.message="server.ingest.completed"`. `stations_read` should be 72.
3. Run `make ios-app-dev PLIST_OUT=<file>` again: the plist then holds the Google client id. The Flutter app needs that file and the service URL. That is lane screens' work, in `app/`.

Fisher Hall is in the project since December 30 (`make sample-dev`): `leagues/fisher-hall`, `is_sample: true`, readable by every signed-in account, also an anonymous one. It has no managers in the cloud, so nobody can change it. The hourly runs score it and move it on; its season ends on January 18, 2027, and then it stays as a finished league.

## The schedule

The weather maps job runs every 5 minutes on its own (`make weather-maps-dev` adds the bucket and the job to a project that was set up before December 31; release first). It is described in [weather-maps.md](weather-maps.md). The bucket is public on purpose: a URL can be downloaded by anyone, and each download is traffic we pay for, so the budget alert is the guard. A load balancer or CDN is not approved and not built.

Week-close runs at :00, ingest at :05 and score at :20, each hour. All three are safe to run twice.

**Week-close runs every hour, and the week still turns only on Monday at 12:00 America/Chicago.** The run works from the clock: at every other hour it finds nothing to do and writes nothing. The 12:00 run uses the 11:05 ingest. If a run fails, the next hour's run catches up, so one failed call costs an hour and not a week. (Ruling of December 29.)

## Rules the script keeps

- A dry run calls nothing: it passes with gcloud absent from the PATH.
- A real run refuses to start when `backend/` has changes that are not committed, because the image is named after the commit.
- Mixpanel is on exactly when the secret `mixpanel-token` exists. The script looks it up with a list call and stops if the lookup fails; it never guesses "missing". To change the token later, add a secret version by hand.
- The reference seed refuses to run against the cloud without the token of `ACCOUNT`, so it cannot fall back to this Mac's default credentials.
- Each release leaves one more Firestore ruleset. Old ones are free and are not removed.

## What the first run taught

- A permission on a new project can take a minute to work. The budget step failed once with `USER_PROJECT_DENIED` and passed on the next run.
- Cloud Run's front end keeps the path `/healthz` and answers 404 itself. The health route is `/health`.
- A scheduler job started by hand in a new project took about two minutes to make its first call.
- Email and password sign-in is on but has not been tried in the cloud: that needs the web API key of a Firebase app, which the console step for the iOS app creates.

## Invite links and team names

- `make hosting-dev …` publishes `backend/hosting/` and checks the three addresses that matter. Run it after any change there. It is not part of `make deploy-dev`.
- `make pun-key-dev OPENROUTER_KEY_FILE=<file outside the repo> …` stores the key as the secret `openrouter-api-key` (a new version if the secret exists). Then `make deploy-dev …`: the release gives `fs-api` the secret exactly when it exists, like Mixpanel. The key must be a personal one with a spend limit, never a work key.
- `INVITE_URL_BASE` (default `https://<project>.web.app/j/`) and `PUN_MODEL` (default `google/gemini-2.5-flash-lite`) are optional variables of `make deploy-dev`. A custom domain later: add the domain to the Hosting site, add it to the app's associated domains, release with the new `INVITE_URL_BASE`.

## Not covered

These are in the PSG patterns and are not built here. Each needs a decision first.

- **Alerts.** 5xx and failed scheduler runs to Slack, and Cloud Monitoring uptime checks. The log lines to alert on exist: `severity>=ERROR`, and a missing `server.ingest.completed` for two hours.
- **CI.** GitHub Actions with workload identity, deploy on merge. Today the Makefile is run by hand.
- **Crashlytics** in the Flutter app.
- **A prod project.** Only when Michael asks.
- **Event retention.** `/events` grows without limit. A TTL policy on `created_at` would cap it.

## Email and password sign-in: who may play

Anyone who has the app's API key can sign up with an email and a password while that provider is on. Identity Platform has no switch that stops sign-up for one provider: `client.permissions.disabledUserSignup` stops every new account, also the anonymous first launch and a first Google sign-in. So the switch is ours, one setting of the service:

| `PASSWORD_SIGN_IN` | Who may create or join a league with an email and password account |
| --- | --- |
| `open` | Anyone who signs up. For a short test only. |
| `our_accounts` | The script's default, and the value in dev since December 30. Only accounts made or marked by `make debug-account-dev`. Other accounts get `403 auth/google_required`, and the log line says `password_sign_in` and `debug_account`. |
| `off` | Nobody. The value for a release, with the provider turned off in the console as well. |

A new debug account: `make debug-account-dev … EMAIL=<address> PASSWORD_OUT=<file>`. An account that was marked after it signed in must sign in again once, because the mark is in the token.

What stays possible for an account that is not ours: it exists in the project, and it reads what an anonymous account reads (the sample league, cities, reports), plus one profile at a time if it knows the uid. It cannot list profiles and cannot read a league.
