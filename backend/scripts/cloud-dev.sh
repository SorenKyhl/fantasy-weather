#!/usr/bin/env bash
# Creates and deploys the one cloud project of Fantasy Snowfall (used as dev).
# Called by `make setup-dev` and `make deploy-dev`; read docs/deploy.md first.
#
#   scripts/cloud-dev.sh setup     everything, once: project, APIs, data, service, schedulers
#   scripts/cloud-dev.sh sample    once: the sample league Fisher Hall, played on the emulator and copied over
#   scripts/cloud-dev.sh ios-app   register the iOS app (once) and write GoogleService-Info.plist to PLIST_OUT;
#                                  run it again after Google sign-in is on, for a plist with the client id
#   scripts/cloud-dev.sh debug-account   make (or mark) the email and password account EMAIL as ours; its
#                                  password goes to PASSWORD_OUT, a new file outside the repository
#   scripts/cloud-dev.sh release   a new version of fs-api, the Firestore rules and the reference data
#
# Inputs (environment): PROJECT_ID, BILLING_ACCOUNT (its id), ACCOUNT, REGION.
# Optional: BUDGET_USD (default 25; 0 = no budget alert), MIXPANEL_TOKEN_FILE (once, when a Mixpanel
# project exists; until then fs-api runs with Mixpanel off).
#
# It PRINTS the commands and runs nothing, unless RUN=1 and CONFIRM=<PROJECT_ID> are set.
#
# It does not change this Mac's gcloud setup, which other work depends on. Every gcloud
# call carries --account and --project. It never runs `gcloud config`, `gcloud auth login`
# or the firebase CLI, and never reads the application-default credentials. It refuses the
# account that is active on this Mac, and it stops if the gcloud configuration changed.
set -euo pipefail

MODE=${1:-}
[[ $MODE == setup || $MODE == release || $MODE == sample || $MODE == ios-app || $MODE == debug-account || $MODE == weather-maps ]] || { echo "Usage: $0 <setup|release|sample|ios-app|debug-account|weather-maps>   (see the header of this file)" >&2; exit 2; }
for name in PROJECT_ID BILLING_ACCOUNT ACCOUNT REGION; do
  [[ -n ${!name:-} ]] || { echo "$name is not set." >&2; exit 2; }
done
BUDGET_USD=${BUDGET_USD:-25}
# Who may play with an email and password account: open (anyone who signs up), our_accounts
# (only accounts made by the debug-account mode; the default), off. It takes effect at the next
# release. Anyone with the app's API key can sign up, so open is for a short test only.
PASSWORD_SIGN_IN=${PASSWORD_SIGN_IN:-our_accounts}
[[ $PASSWORD_SIGN_IN == open || $PASSWORD_SIGN_IN == our_accounts || $PASSWORD_SIGN_IN == off ]] || { echo "PASSWORD_SIGN_IN must be open, our_accounts or off." >&2; exit 2; }
SERVICE=fs-api
REPO=fs
API_SA=fs-api@$PROJECT_ID.iam.gserviceaccount.com
BUILD_SA=fs-build@$PROJECT_ID.iam.gserviceaccount.com
SCHEDULER_SA=fs-scheduler@$PROJECT_ID.iam.gserviceaccount.com
# The public weather map pictures (docs/weather-maps.md).
MAPS_BUCKET=$PROJECT_ID-weather-maps
BACKEND=$(cd "$(dirname "$0")/.." && pwd)
VERSION=$(git -C "$BACKEND" rev-parse --short HEAD)
IMAGE=$REGION-docker.pkg.dev/$PROJECT_ID/$REPO/$SERVICE:$VERSION

GCLOUD_DIR=${CLOUDSDK_CONFIG:-$HOME/.config/gcloud}
export CLOUDSDK_CORE_DISABLE_PROMPTS=1
# Nothing here may fall back to the credentials this Mac keeps for other work.
unset GOOGLE_APPLICATION_CREDENTIALS

DRY=1
if [[ ${RUN:-} == 1 ]]; then
  [[ ${CONFIRM:-} == "$PROJECT_ID" ]] || { echo "RUN=1 changes a cloud project. Add CONFIRM=$PROJECT_ID." >&2; exit 2; }
  DRY=
fi

say() { printf '\n# %s\n' "$*"; }
# Prints a command, and runs it unless this is a dry run.
run() { printf '+'; printf ' %q' "$@"; printf '\n'; [[ $DRY ]] || "$@"; }
# True when a read-only lookup succeeds. A dry run looks nothing up, so everything is "missing".
exists() { [[ -z $DRY ]] && "$@" > /dev/null 2>&1; }
g() { run gcloud --account "$ACCOUNT" --project "$PROJECT_ID" "$@"; }
gq() { gcloud --account "$ACCOUNT" --project "$PROJECT_ID" "$@"; }
# Runs a Node step with the access token of ACCOUNT, which is never printed.
with_token() {
  printf '+ GOOGLE_OAUTH_ACCESS_TOKEN=<token of %s>' "$ACCOUNT"; printf ' %q' "$@"; printf '\n'
  [[ -z $DRY ]] || return 0
  # Fetched first, so that a failure stops here and the step never runs without a token.
  local token; token=$(gq auth print-access-token)
  [[ -n $token ]] || { echo "gcloud gave no access token for $ACCOUNT." >&2; exit 1; }
  GOOGLE_OAUTH_ACCESS_TOKEN=$token "$@"
}
# The names a list command gives. Unlike exists(), a failed lookup stops the script: these
# answers decide something that must not be guessed.
names() { gq "$@" --format 'value(name)'; }
fingerprint() { { cat "$GCLOUD_DIR/active_config" "$GCLOUD_DIR"/configurations/* "$GCLOUD_DIR/application_default_credentials.json" 2> /dev/null || true; } | shasum | cut -d' ' -f1; }

# ---- Guards -----------------------------------------------------------------------------
ACTIVE=$(sed -n 's/^account *= *//p' "$GCLOUD_DIR/configurations/config_$(cat "$GCLOUD_DIR/active_config" 2> /dev/null)" 2> /dev/null || true)
[[ $ACCOUNT != "$ACTIVE" ]] || { echo "ACCOUNT is the account that is active in gcloud on this Mac (the work account). This project must use another one." >&2; exit 2; }
BEFORE=$(fingerprint)
trap '[[ $(fingerprint) == "$BEFORE" ]] || { echo "STOP: the gcloud configuration in $GCLOUD_DIR changed while this script ran. Tell Michael." >&2; exit 3; }' EXIT

if [[ $DRY ]]; then
  echo "DRY RUN: nothing below is run. No gcloud or network call is made."
else
  # The image is named after the commit, so it must hold exactly that commit.
  [[ -z $(git -C "$BACKEND" status --porcelain -- .) ]] || { echo "backend/ has changes that are not committed. Commit first: the image is named $VERSION." >&2; exit 2; }
  [[ -n $(gq auth list --filter "account:$ACCOUNT" --format 'value(account)') ]] || { echo "gcloud has no credentials for $ACCOUNT. Only Michael can add them. Stop and tell him." >&2; exit 2; }
fi
echo "project=$PROJECT_ID region=$REGION account=$ACCOUNT billing=$BILLING_ACCOUNT version=$VERSION budget_usd=$BUDGET_USD password_sign_in=$PASSWORD_SIGN_IN"

# ---- Steps ------------------------------------------------------------------------------
project_and_apis() {
  say "1. The project, its billing account and its APIs"
  exists gq projects describe "$PROJECT_ID" || g projects create "$PROJECT_ID" --name "Fantasy Snowfall dev"
  g billing projects link "$PROJECT_ID" --billing-account "$BILLING_ACCOUNT"
  g services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
    firestore.googleapis.com firebase.googleapis.com firebaserules.googleapis.com identitytoolkit.googleapis.com \
    cloudscheduler.googleapis.com secretmanager.googleapis.com logging.googleapis.com \
    iam.googleapis.com iamcredentials.googleapis.com billingbudgets.googleapis.com
  local budgets=
  [[ $DRY || $BUDGET_USD == 0 ]] || budgets=$(names billing budgets list --billing-account "$BILLING_ACCOUNT" --billing-project "$PROJECT_ID" --filter 'displayName="Fantasy Snowfall dev"')
  if [[ $BUDGET_USD != 0 && -z $budgets ]]; then
    g billing budgets create --billing-account "$BILLING_ACCOUNT" --billing-project "$PROJECT_ID" --display-name "Fantasy Snowfall dev" \
      --budget-amount "${BUDGET_USD}USD" --filter-projects "projects/$PROJECT_ID" \
      --threshold-rule percent=0.5 --threshold-rule percent=0.9 --threshold-rule percent=1.0
  fi
}

firebase_and_firestore() {
  say "2. Firebase, the default Firestore database, and sign-in (anonymous, email and password)"
  with_token node "$BACKEND/scripts/cloud-rest.mjs" add-firebase "$PROJECT_ID"
  exists gq firestore databases describe --database '(default)' || g firestore databases create --database '(default)' --location "$REGION" --type firestore-native
  # Google sign-in is the one console step: docs/deploy.md, "After setup".
  with_token node "$BACKEND/scripts/cloud-rest.mjs" sign-in "$PROJECT_ID"
}

grant() { g projects add-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:$1" --role "$2" --condition None --format none; }

accounts_secret_registry() {
  say "3. Three service accounts, the image registry (and the Mixpanel secret, if a token file is given)"
  exists gq iam service-accounts describe "$API_SA" || g iam service-accounts create fs-api --display-name "fs-api runtime"
  exists gq iam service-accounts describe "$BUILD_SA" || g iam service-accounts create fs-build --display-name "Builds the fs-api image"
  exists gq iam service-accounts describe "$SCHEDULER_SA" || g iam service-accounts create fs-scheduler --display-name "Cloud Scheduler caller of fs-api"
  for role in roles/datastore.user roles/logging.logWriter; do grant "$API_SA" "$role"; done
  for role in roles/cloudbuild.builds.builder roles/logging.logWriter; do grant "$BUILD_SA" "$role"; done
  # fs-scheduler gets no role: fs-api is public and checks the scheduler's OIDC token itself.

  # Without MIXPANEL_TOKEN_FILE no secret is made, and fs-api runs with Mixpanel off.
  if [[ -n ${MIXPANEL_TOKEN_FILE:-} ]]; then
    [[ -s $MIXPANEL_TOKEN_FILE ]] || { echo "MIXPANEL_TOKEN_FILE=$MIXPANEL_TOKEN_FILE is missing or empty." >&2; exit 2; }
    exists gq secrets describe mixpanel-token || g secrets create mixpanel-token --replication-policy automatic --data-file "$MIXPANEL_TOKEN_FILE"
    g secrets add-iam-policy-binding mixpanel-token --member "serviceAccount:$API_SA" --role roles/secretmanager.secretAccessor --format none
  fi

  if ! exists gq artifacts repositories describe "$REPO" --location "$REGION"; then
    g artifacts repositories create "$REPO" --location "$REGION" --repository-format docker --description "fs-api images"
  fi
}

weather_maps_bucket() {
  say "The bucket of public weather map pictures: gs://$MAPS_BUCKET"
  exists gq storage buckets describe "gs://$MAPS_BUCKET" || g storage buckets create "gs://$MAPS_BUCKET" --location "$REGION" --uniform-bucket-level-access
  # The run deletes the pictures it replaces. This rule only sweeps what a failed delete left:
  # a week is far past any picture's use, and the current picture of a dead feed is no loss by then.
  local rule; rule=$(mktemp)
  echo '{"rule": [{"action": {"type": "Delete"}, "condition": {"age": 7}}]}' > "$rule"
  g storage buckets update "gs://$MAPS_BUCKET" --lifecycle-file "$rule"
  rm -f "$rule"
  # Anyone may download a picture: it is public NOAA data and the app fetches it without sign-in.
  g storage buckets add-iam-policy-binding "gs://$MAPS_BUCKET" --member allUsers --role roles/storage.objectViewer --format none
  # fs-api writes and deletes pictures in this bucket and in no other.
  g storage buckets add-iam-policy-binding "gs://$MAPS_BUCKET" --member "serviceAccount:$API_SA" --role roles/storage.objectAdmin --format none
}

weather_maps_scheduler() {
  say "The weather maps job, every 5 minutes"
  local verb=create
  exists gq scheduler jobs describe fs-weather-maps-dev --location "$REGION" && verb=update
  g scheduler jobs "$verb" http fs-weather-maps-dev --location "$REGION" --schedule "*/5 * * * *" --time-zone America/Chicago \
    --attempt-deadline 300s --uri "$SERVICE_URL/internal/weather-maps" --http-method POST \
    --oidc-service-account-email "$SCHEDULER_SA" --oidc-token-audience "$SERVICE_URL"
}

release() {
  say "Build $IMAGE and deploy it to Cloud Run"
  g builds submit "$BACKEND" --region "$REGION" --config "$BACKEND/cloudbuild.yaml" --substitutions "_IMAGE=$IMAGE"
  # The service checks that a scheduler token was made for its own URL, and the URL exists
  # only after the first deploy. So the first deploy has a placeholder, corrected just below.
  local url
  # Mixpanel is on when the secret exists. A dry run cannot look, so it goes by the token file.
  local -a mixpanel=(--clear-secrets)
  local secret=${MIXPANEL_TOKEN_FILE:-}
  [[ $DRY ]] || secret=$(names secrets list --filter 'name~/secrets/mixpanel-token$')
  [[ -z $secret ]] || mixpanel=(--set-secrets MIXPANEL_TOKEN=mixpanel-token:latest)
  url=$([[ $DRY ]] || gq run services describe "$SERVICE" --region "$REGION" --format 'value(status.url)' 2> /dev/null || true)
  g run deploy "$SERVICE" --region "$REGION" --image "$IMAGE" --service-account "$API_SA" --allow-unauthenticated \
    --min-instances 0 --max-instances 2 --memory 512Mi --cpu 1 --timeout 300 \
    --set-env-vars "RUNTIME_ENV=dev,GCLOUD_PROJECT=$PROJECT_ID,INGEST_SOURCE=live,PASSWORD_SIGN_IN=$PASSWORD_SIGN_IN,SCHEDULER_AUDIENCE=${url:-https://placeholder.invalid},SCHEDULER_SERVICE_ACCOUNT=$SCHEDULER_SA,WEATHER_MAPS_BUCKET=$MAPS_BUCKET" \
    "${mixpanel[@]}"
  if [[ $DRY ]]; then
    SERVICE_URL="<SERVICE_URL>"
    echo "+ SERVICE_URL=\$(gcloud run services describe $SERVICE --region $REGION --format 'value(status.url)')"
    echo "+ gcloud run services update $SERVICE --region $REGION --update-env-vars SCHEDULER_AUDIENCE=\$SERVICE_URL   (first deploy only)"
  else
    SERVICE_URL=$(gq run services describe "$SERVICE" --region "$REGION" --format 'value(status.url)')
    [[ $url == "$SERVICE_URL" ]] || g run services update "$SERVICE" --region "$REGION" --update-env-vars "SCHEDULER_AUDIENCE=$SERVICE_URL"
  fi

  say "Firestore rules and indexes"
  with_token node "$BACKEND/scripts/cloud-rest.mjs" rules "$PROJECT_ID"

  say "The 72 cities and app_config/mobile (the kill switch of an existing app_config/mobile is left alone)"
  (cd "$BACKEND" && with_token env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST "GCLOUD_PROJECT=$PROJECT_ID" npm run -s seed:reference)

  say "Check: the service answers, and the scheduler routes are closed to the public"
  if [[ $DRY ]]; then
    echo "+ curl $SERVICE_URL/health                     expect 200"
    echo "+ curl -X POST $SERVICE_URL/internal/score      expect 401"
  else
    [[ $(curl -s -o /dev/null -w '%{http_code}' "$SERVICE_URL/health") == 200 ]] || { echo "/health did not answer 200" >&2; exit 1; }
    [[ $(curl -s -o /dev/null -w '%{http_code}' -X POST "$SERVICE_URL/internal/score") == 401 ]] || { echo "/internal/score is not closed (expected 401)" >&2; exit 1; }
    echo "ok: $SERVICE_URL"
  fi
}

schedulers() {
  say "5. Three hourly Cloud Scheduler jobs (week-close :00, ingest :05, score :20)"
  local job minute verb
  for job in week-close:0 ingest:5 score:20; do
    minute=${job#*:} job=${job%:*} verb=create
    exists gq scheduler jobs describe "fs-$job-dev" --location "$REGION" && verb=update
    g scheduler jobs "$verb" http "fs-$job-dev" --location "$REGION" --schedule "$minute * * * *" --time-zone America/Chicago \
      --attempt-deadline 300s --uri "$SERVICE_URL/internal/$job" --http-method POST \
      --oidc-service-account-email "$SCHEDULER_SA" --oidc-token-audience "$SERVICE_URL"
  done
  weather_maps_scheduler
  say "Check: one ingest run, started by hand"
  g scheduler jobs run fs-ingest-dev --location "$REGION"
  echo "Then: docs/deploy.md, \"After setup\" (the log line to look for, and the Google sign-in step)."
}

sample_league() {
  say "Play Fisher Hall on fresh emulators of its own (ports of make test), and write it to a file"
  local file=$BACKEND/.local/sample-league.json
  mkdir -p "$BACKEND/.local"
  # These run on this Mac only, so a dry run runs them too. Nothing here reaches the cloud.
  (cd "$BACKEND" && env RUNTIME_ENV=emulator GCLOUD_PROJECT=demo-fantasy-snowfall FIRESTORE_EMULATOR_HOST=127.0.0.1:8288 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9299 \
    INGEST_SOURCE=fixtures EVENT_SINK_PATH=.local/sample-events.jsonl PORT=8090 \
    npx firebase --project demo-fantasy-snowfall --config firebase.test.json emulators:exec --only auth,firestore \
    "npm run -s seed > /dev/null && npm run -s sample -- export $file" | grep -E 'Exported|rror')
  say "Copy it to $PROJECT_ID (refused if the league is already there)"
  (cd "$BACKEND" && with_token env -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST "GCLOUD_PROJECT=$PROJECT_ID" npm run -s sample -- import "$file")
}

if [[ $MODE == setup ]]; then
  project_and_apis
  firebase_and_firestore
  accounts_secret_registry
  weather_maps_bucket
  say "4. First release"
  release
  schedulers
elif [[ $MODE == weather-maps ]]; then
  # For a project that was set up before the weather maps existed. Release first: the job
  # calls a route of the new code. Safe to repeat.
  weather_maps_bucket
  if [[ $DRY ]]; then SERVICE_URL="<SERVICE_URL>"; else SERVICE_URL=$(gq run services describe "$SERVICE" --region "$REGION" --format 'value(status.url)'); fi
  weather_maps_scheduler
  say "Check: one run, started by hand"
  g scheduler jobs run fs-weather-maps-dev --location "$REGION"
elif [[ $MODE == ios-app ]]; then
  [[ -n ${PLIST_OUT:-} ]] || { echo "PLIST_OUT is not set: the file to write, outside the repository." >&2; exit 2; }
  [[ $PLIST_OUT != "$(git -C "$BACKEND" rev-parse --show-toplevel)"/* ]] || { echo "PLIST_OUT must be outside the repository." >&2; exit 2; }
  say "The iOS app ${IOS_BUNDLE_ID:=com.mcmackmedia.fantasysnowfall} and its GoogleService-Info.plist"
  with_token node "$BACKEND/scripts/cloud-rest.mjs" ios-app "$PROJECT_ID" "$IOS_BUNDLE_ID" "Fantasy Snowfall" "$PLIST_OUT"
elif [[ $MODE == debug-account ]]; then
  [[ -n ${EMAIL:-} && -n ${PASSWORD_OUT:-} ]] || { echo "EMAIL and PASSWORD_OUT (a file outside the repository) must be set." >&2; exit 2; }
  [[ $PASSWORD_OUT != "$(git -C "$BACKEND" rev-parse --show-toplevel)"/* ]] || { echo "PASSWORD_OUT must be outside the repository." >&2; exit 2; }
  say "The debug account $EMAIL, marked as ours"
  with_token node "$BACKEND/scripts/cloud-rest.mjs" debug-account "$PROJECT_ID" "$EMAIL" "$PASSWORD_OUT"
elif [[ $MODE == sample ]]; then
  sample_league
else
  release
fi
