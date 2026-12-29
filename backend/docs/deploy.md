# Deploy to dev: the steps Michael must approve

**Nothing on this page has been run.** No Firebase, GCP or Mixpanel project exists. No one has run `firebase login`, a `gcloud` write or `firebase deploy`. The commands are written from the documentation and have not been tried, so expect to adjust a flag or two the first time.

There is one environment: one project, used as dev, with the default Firestore database.

## What only Michael can decide or do

| # | Decision | Recommendation |
| --- | --- | --- |
| 1 | The project id and its billing account. | `fantasy-snowfall-dev` |
| 2 | The region. | `us-central1` (Iowa: closest to the Chicago clock and the weather source) |
| 3 | A Mixpanel project and its token. | One project, "Fantasy Snowfall dev" |
| 4 | The support email shown on the Google sign-in screen. | |
| 5 | Whether email and password sign-in stays on in dev, for agents and debugging. | Yes in dev. Never offered in the release UI. |
| 6 | Who is told when a scheduler run fails. | Not built yet. See "Not covered". |

Set these in your shell for the commands below:

```
export PROJECT_DEV=fantasy-snowfall-dev
export REGION=us-central1
```

## 1. Project and APIs

```
gcloud projects create $PROJECT_DEV --name "Fantasy Snowfall dev"
gcloud billing projects link $PROJECT_DEV --billing-account <BILLING_ACCOUNT_ID>
gcloud services enable --project $PROJECT_DEV \
  run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  firestore.googleapis.com identitytoolkit.googleapis.com cloudscheduler.googleapis.com \
  secretmanager.googleapis.com logging.googleapis.com
firebase projects:addfirebase $PROJECT_DEV
```

## 2. Firestore

```
gcloud firestore databases create --project $PROJECT_DEV --location nam5
```

The default database, Native mode. The location cannot be changed later.

## 3. Firebase Auth

In the Firebase console, Authentication → Sign-in method, enable:

- **Anonymous**
- **Google** (needs the support email)
- **Email/Password**, only if decision 5 is yes

Also turn on "Link accounts that use the same email" (the default). The app links the anonymous account to Google.

## 4. Service accounts

```
gcloud iam service-accounts create fs-api --project $PROJECT_DEV --display-name "fs-api runtime"
gcloud iam service-accounts create fs-scheduler --project $PROJECT_DEV --display-name "Cloud Scheduler caller of fs-api"

for role in roles/datastore.user roles/logging.logWriter roles/secretmanager.secretAccessor; do
  gcloud projects add-iam-policy-binding $PROJECT_DEV \
    --member serviceAccount:fs-api@$PROJECT_DEV.iam.gserviceaccount.com --role $role
done
```

`fs-scheduler` needs no role. The service is public, and `fs-api` itself checks the OIDC token on the three `/internal/*` routes: signed by Google, audience = the service URL, email = `fs-scheduler@…`.

## 5. Mixpanel token and the image registry

Create the Mixpanel project in the Mixpanel UI, then:

```
printf '%s' '<MIXPANEL_PROJECT_TOKEN>' | gcloud secrets create mixpanel-token --project $PROJECT_DEV --data-file=-
gcloud artifacts repositories create fs --project $PROJECT_DEV --location $REGION --repository-format docker
```

The token is never in the repo or in a command history file: paste it at the prompt, or read it from a password manager.

## 6. First deploy

The service needs its own URL as the OIDC audience, and the URL exists only after the first deploy. So the first deploy uses a placeholder, and the second sets the real value.

```
cd backend
make deploy-dev PROJECT_DEV=$PROJECT_DEV REGION=$REGION SERVICE_URL=https://placeholder.invalid CONFIRM=$PROJECT_DEV
export SERVICE_URL=$(gcloud run services describe fs-api --project $PROJECT_DEV --region $REGION --format 'value(status.url)')
make deploy-dev PROJECT_DEV=$PROJECT_DEV REGION=$REGION SERVICE_URL=$SERVICE_URL CONFIRM=$PROJECT_DEV
```

`make deploy-dev` builds the image with Cloud Build, deploys `fs-api` to Cloud Run with `RUNTIME_ENV=dev`, and deploys `firestore.rules` and `firestore.indexes.json`. It refuses to run without `PROJECT_DEV`, `SERVICE_URL` and `CONFIRM`.

Check it:

```
curl -s $SERVICE_URL/healthz                       # {"ok":true}
curl -s -X POST $SERVICE_URL/internal/score        # 401 auth/missing_token: the scheduler routes are closed
```

## 7. Reference data

```
make seed-reference-dev PROJECT_DEV=$PROJECT_DEV CONFIRM=$PROJECT_DEV
```

Writes the 72 `cities` documents and `app_config/mobile` (it leaves an existing `app_config/mobile` alone). It uses your own gcloud application-default credentials.

Fisher Hall is not seeded in the cloud. The seed runs on the emulator only. See the open question in the done report.

## 8. Schedulers

```
SA=fs-scheduler@$PROJECT_DEV.iam.gserviceaccount.com

gcloud scheduler jobs create http fs-ingest-dev --project $PROJECT_DEV --location $REGION \
  --schedule "5 * * * *" --time-zone "America/Chicago" --attempt-deadline 300s \
  --uri "$SERVICE_URL/internal/ingest" --http-method POST \
  --oidc-service-account-email $SA --oidc-token-audience "$SERVICE_URL"

gcloud scheduler jobs create http fs-score-dev --project $PROJECT_DEV --location $REGION \
  --schedule "20 * * * *" --time-zone "America/Chicago" --attempt-deadline 300s \
  --uri "$SERVICE_URL/internal/score" --http-method POST \
  --oidc-service-account-email $SA --oidc-token-audience "$SERVICE_URL"

gcloud scheduler jobs create http fs-week-close-dev --project $PROJECT_DEV --location $REGION \
  --schedule "0 12 * * 1" --time-zone "America/Chicago" --attempt-deadline 300s \
  --max-retry-attempts 5 --min-backoff 60s --max-backoff 600s \
  --uri "$SERVICE_URL/internal/week-close" --http-method POST \
  --oidc-service-account-email $SA --oidc-token-audience "$SERVICE_URL"
```

Ingest runs at :05 and score at :20, so each score sees that hour's reports. Week-close at Monday 12:00 uses the 11:05 ingest. All three are safe to run twice.

**Week-close has one scheduled chance a week.** The retry flags cover a failed call for some minutes. If every attempt fails, leagues stay in last week, and every lineup save answers `lineup/locked`, until someone runs the job by hand:

```
gcloud scheduler jobs run fs-week-close-dev --project $PROJECT_DEV --location $REGION
```

The run works from the clock, so a late run catches up. Running the same job every hour (`0 * * * *`) would remove this risk at no cost. That changes the ruling of December 29 (Monday 12:00 only), so it is an open question for Michael in the done report.

Check each once:

```
gcloud scheduler jobs run fs-ingest-dev --project $PROJECT_DEV --location $REGION
```

Then in Logs Explorer: `jsonPayload.message="server.ingest.completed"`. `stations_read` should be 69.

## 9. The app

The Flutter app needs the project's `GoogleService-Info.plist` (Firebase console → Project settings → iOS app) and the service URL. That is lane screens' work, in `app/`.

## Later deploys

```
make deploy-dev PROJECT_DEV=$PROJECT_DEV REGION=$REGION SERVICE_URL=$SERVICE_URL CONFIRM=$PROJECT_DEV
```

## Not covered

These are in the PSG patterns and are not built here. Each needs a decision first.

- **Alerts.** 5xx and failed scheduler runs to Slack, and Cloud Monitoring uptime checks. The log lines to alert on exist: `severity>=ERROR`, and a missing `server.ingest.completed` for two hours.
- **CI.** GitHub Actions with workload identity, deploy on merge. Today the Makefile is run by hand.
- **Crashlytics** in the Flutter app.
- **A prod project.** Only when Michael asks.
- **Event retention.** `/events` grows without limit. A TTL policy on `created_at` would cap it.
