#!/usr/bin/env bash
# Builds the Google Play release bundle with every required dart-define.
# Usage: scripts/build_play.sh   (reads release.env next to pubspec.yaml)
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f release.env ] || { echo "Missing release.env (copy release.env.example and fill it in)." >&2; exit 1; }
set -a; . ./release.env; set +a

fail=0
need() { if [ -z "${!1:-}" ]; then echo "release.env: $1 is empty" >&2; fail=1; fi; }
need API_URL
need GOOGLE_SERVER_CLIENT_ID
[ -f android/key.properties ] || { echo "Missing android/key.properties (upload key): Play rejects debug-signed bundles." >&2; fail=1; }
case "${GOOGLE_SERVER_CLIENT_ID:-}" in *.apps.googleusercontent.com|"") ;; *) echo "GOOGLE_SERVER_CLIENT_ID does not look like an OAuth client id." >&2; fail=1;; esac
if [ -z "${ADMOB_ANDROID_APP_ID:-}" ]; then echo "WARNING: ADMOB_ANDROID_APP_ID is empty: using Google's TEST app id. Set the real one before ads are switched on." >&2; fi
case "${ADMOB_ANDROID_APP_ID:-}" in ca-app-pub-*~*|"") ;; *) echo "ADMOB_ANDROID_APP_ID must look like ca-app-pub-XXXX~YYYY." >&2; fail=1;; esac
[ "$fail" = 0 ] || exit 1

flutter build appbundle --release \
  --dart-define=STORE=play \
  --dart-define=API_URL="$API_URL" \
  --dart-define=GOOGLE_SERVER_CLIENT_ID="$GOOGLE_SERVER_CLIENT_ID" \
  --dart-define=FACEBOOK_APP_ID="${FACEBOOK_APP_ID:-}" \
  --dart-define=FACEBOOK_CLIENT_TOKEN="${FACEBOOK_CLIENT_TOKEN:-}" \
  --dart-define=ADMOB_ANDROID_APP_ID="${ADMOB_ANDROID_APP_ID:-}"

echo "Bundle: build/app/outputs/bundle/release/app-release.aab"
