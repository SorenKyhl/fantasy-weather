#!/bin/bash
# Prints the --dart-define flags for a build against the dev project, from
# a GoogleService-Info.plist that is NOT in the repository.
#
#   flutter build ios --release $(test/game/tool/dev-defines.sh PLIST [ACCOUNT_FILE])
#
# ACCOUNT_FILE (optional) has "email: …" and "password: …" lines: the test
# account that the sign-in page offers while Google sign-in is not on.
set -euo pipefail
plist=${1:?Give the path of GoogleService-Info.plist}
read() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
echo -n "--dart-define=BACKEND=dev"
echo -n " --dart-define=FIREBASE_API_KEY=$(read API_KEY)"
echo -n " --dart-define=FIREBASE_APP_ID=$(read GOOGLE_APP_ID)"
echo -n " --dart-define=FIREBASE_SENDER_ID=$(read GCM_SENDER_ID)"
echo -n " --dart-define=FIREBASE_PROJECT_ID=$(read PROJECT_ID)"
echo -n " --dart-define=FIREBASE_BUNDLE_ID=$(read BUNDLE_ID)"
# Google sign-in is on when the plist has a client id.
if client=$(read CLIENT_ID 2>/dev/null); then
  echo -n " --dart-define=GOOGLE_CLIENT_ID=$client"
fi
if [[ -n ${2:-} ]]; then
  echo -n " --dart-define=BACKEND_EMAIL=$(awk '/^email:/ {print $2}' "$2")"
  echo -n " --dart-define=BACKEND_PASSWORD=$(awk '/^password:/ {print $2}' "$2")"
fi
echo
