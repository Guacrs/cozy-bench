#!/usr/bin/env bash
# Sets up the key that signs the arm64 release APK.
#
# With the repository secrets ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD
# and ANDROID_KEYSTORE_ALIAS set, every build is signed with the same key, so a
# new APK installs over the old one and keeps saved progress.
#
# Without them, a throwaway key is generated as before. That APK still works,
# but it cannot update an install signed by a different run.
set -euo pipefail

mkdir -p build
KEYSTORE="$PWD/build/release.keystore"

if [[ -n "${KEYSTORE_B64:-}" ]]; then
  if [[ -z "${KEYSTORE_PASSWORD:-}" || -z "${KEYSTORE_ALIAS:-}" ]]; then
    echo "ANDROID_KEYSTORE_BASE64 is set, so ANDROID_KEYSTORE_PASSWORD and ANDROID_KEYSTORE_ALIAS must be set too."
    exit 1
  fi
  printf '%s' "$KEYSTORE_B64" | tr -d '[:space:]' | base64 -d > "$KEYSTORE"
  keytool -list -keystore "$KEYSTORE" -storepass "$KEYSTORE_PASSWORD" -alias "$KEYSTORE_ALIAS" >/dev/null
  echo "Signing with the saved release key (alias $KEYSTORE_ALIAS)."
else
  KEYSTORE_ALIAS="cozybenchtest"
  KEYSTORE_PASSWORD="cozy-bench-test"
  keytool -genkeypair -alias "$KEYSTORE_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
    -keystore "$KEYSTORE" -storepass "$KEYSTORE_PASSWORD" -keypass "$KEYSTORE_PASSWORD" \
    -dname "CN=Cozy Bench Test, OU=CI, O=Guacrs, L=NA, ST=NA, C=US"
  echo "::warning title=Throwaway signing key::Add the ANDROID_KEYSTORE_* secrets so each APK can update the last one without an uninstall."
fi

{
  echo "GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$KEYSTORE"
  echo "GODOT_ANDROID_KEYSTORE_RELEASE_USER=$KEYSTORE_ALIAS"
  echo "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$KEYSTORE_PASSWORD"
} >> "${GITHUB_ENV:-/dev/null}"
