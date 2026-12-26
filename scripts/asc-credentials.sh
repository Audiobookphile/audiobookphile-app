#!/bin/bash
# asc-credentials.sh — install & clean up App Store Connect credentials for
# the release workflows (release-testflight, asc-prepare-release, asc-status,
# asc-submit-review), which previously carried four copy-pasted copies of this
# logic. One mechanism, identical behavior.
#
# Usage:
#   asc-credentials.sh install              decode ASC API key + export env
#   asc-credentials.sh install --with-signing
#                                           also install signing certificate +
#                                           provisioning profile in a throwaway
#                                           keychain (TestFlight/production)
#   asc-credentials.sh cleanup              remove installed .p8 key
#   asc-credentials.sh cleanup --with-signing
#                                           also delete the throwaway keychain
#                                           and restore the default one
#
# Inputs are environment variables wired from workflow `env:` blocks (secret
# names and the KEY_ID/ISSUER fallback literals stay in the workflows):
#   APP_STORE_CONNECT_API_KEY_BASE64   (required)
#   APP_STORE_CONNECT_API_KEY_ID       (has a workflow-side fallback)
#   APP_STORE_CONNECT_API_ISSUER_ID    (has a workflow-side fallback)
#   BUILD_CERTIFICATE_BASE64, BUILD_PROVISION_PROFILE_BASE64,
#   P12_PASSWORD, KEYCHAIN_PASSWORD    (only used by --with-signing)
#
# Outputs: ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID are exported via
# $GITHUB_ENV (additionally KEYCHAIN_PATH, DEVELOPMENT_TEAM and — when
# provided — KEYCHAIN_PASSWORD in the --with-signing case), exactly as the
# original inline steps did, so downstream steps keep consuming them.
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage: asc-credentials.sh install [--with-signing] | cleanup [--with-signing]
  install   Install the App Store Connect API key (and signing material), then
            export ASC_KEY_PATH/ASC_KEY_ID/ASC_ISSUER_ID via $GITHUB_ENV.
  cleanup   Remove the installed credentials (delete the throwaway keychain and
            restore the default keychain when --with-signing is given).
Options --with-signing require the *_BASE64/P12/KEYCHAIN_PASSWORD env vars.
USAGE
  exit 2
}

# Append KEY=VALUE to $GITHUB_ENV when running in Actions; when invoked
# manually (no GITHUB_ENV) export it into this shell instead and log it.
gh_env() {
  kv="$1"
  key="${kv%%=*}"
  value="${kv#*=}"
  if [ -n "${GITHUB_ENV:-}" ]; then
    printf '%s\n' "$kv" >> "$GITHUB_ENV"
  else
    export "$key=$value"
    echo "(local run) $key exported (value not printed)"
  fi
}

do_install() {
  WITH_SIGNING=0
  if [ "${1:-}" = "--with-signing" ]; then
    WITH_SIGNING=1
  elif [ $# -gt 0 ]; then
    usage
  fi

  if [ -z "${APP_STORE_CONNECT_API_KEY_BASE64:-}" ]; then
    echo "❌ No App Store Connect API key in secrets"; exit 1
  fi
  export ASC_KEY_ID="${APP_STORE_CONNECT_API_KEY_ID:-}"
  export ASC_ISSUER_ID="${APP_STORE_CONNECT_API_ISSUER_ID:-}"
  mkdir -p "$HOME/.appstoreconnect/private_keys"
  ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
  echo "$APP_STORE_CONNECT_API_KEY_BASE64" | base64 --decode > "$ASC_KEY_PATH"
  chmod 600 "$ASC_KEY_PATH"

  if [ "$WITH_SIGNING" = 1 ]; then
    KEYCHAIN_PATH="$RUNNER_TEMP/app-signing.keychain-db"
    # When no password is wired, fabricate a throwaway one for this scratch
    # keychain (never printed, never persisted).
    keychain_pwd_var="KEYCHAIN_PASSWORD"
    if [ -n "${!keychain_pwd_var:-}" ]; then
      KEYCHAIN_PWD="${!keychain_pwd_var}"
    else
      KEYCHAIN_PWD="$(uuidgen)"
    fi

    CERT_PATH="$RUNNER_TEMP/build_certificate.p12"
    echo "${BUILD_CERTIFICATE_BASE64:-}" | base64 --decode > "$CERT_PATH"
    security create-keychain -p "$KEYCHAIN_PWD" "$KEYCHAIN_PATH"
    security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
    security unlock-keychain -p "$KEYCHAIN_PWD" "$KEYCHAIN_PATH"
    security import "$CERT_PATH" -P "${P12_PASSWORD:-}" -A -t cert -f pkcs12 -k "$KEYCHAIN_PATH"
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PWD" "$KEYCHAIN_PATH"
    security list-keychains -d user -s "$KEYCHAIN_PATH" "$HOME/Library/Keychains/login.keychain-db" "/Library/Keychains/System.keychain"
    # Make the throwaway keychain the default so codesign can reach the
    # private key when re-signing embedded frameworks before upload.
    security default-keychain -d user -s "$KEYCHAIN_PATH"

    if [ -n "${BUILD_PROVISION_PROFILE_BASE64:-}" ]; then
      mkdir -p ~/Library/MobileDevice/Provisioning\ Profiles
      PP_TMP="$RUNNER_TEMP/temp.mobileprovision"
      echo "${BUILD_PROVISION_PROFILE_BASE64:-}" | base64 --decode > "$PP_TMP"
      PP_UUID=$(security cms -D -i "$PP_TMP" 2>/dev/null | plutil -extract UUID raw - 2>/dev/null || echo "app_distribution")
      cp "$PP_TMP" "$HOME/Library/MobileDevice/Provisioning Profiles/${PP_UUID}.mobileprovision"
      cp "$PP_TMP" "$HOME/Library/MobileDevice/Provisioning Profiles/build_pp.mobileprovision"
    fi
  fi

  gh_env "ASC_KEY_PATH=$ASC_KEY_PATH"
  gh_env "ASC_KEY_ID=$ASC_KEY_ID"
  gh_env "ASC_ISSUER_ID=$ASC_ISSUER_ID"
  if [ "$WITH_SIGNING" = 1 ]; then
    gh_env "DEVELOPMENT_TEAM=DCKVD6LKYV"
    gh_env "KEYCHAIN_PATH=$KEYCHAIN_PATH"
    # Re-export the wired password so `scripts/distribute.sh` (the next step)
    # sees it exactly as it did when the step inlined this logic.
    keychain_pwd_var="KEYCHAIN_PASSWORD"
    if [ -n "${!keychain_pwd_var:-}" ]; then gh_env "KEYCHAIN_PASSWORD=${!keychain_pwd_var}"; fi
  fi
}

do_cleanup() {
  WITH_SIGNING=0
  if [ "${1:-}" = "--with-signing" ]; then
    WITH_SIGNING=1
  elif [ $# -gt 0 ]; then
    usage
  fi

  rm -f "$HOME/.appstoreconnect/private_keys/AuthKey_"*.p8 || true
  if [ "$WITH_SIGNING" = 1 ]; then
    KEYCHAIN_PATH="$RUNNER_TEMP/app-signing.keychain-db"
    if [ -f "$KEYCHAIN_PATH" ]; then
      security delete-keychain "$KEYCHAIN_PATH" 2>/dev/null || true
      security default-keychain -d user -s "$HOME/Library/Keychains/login.keychain-db" 2>/dev/null || true
      security list-keychains -d user -s "$HOME/Library/Keychains/login.keychain-db" "/Library/Keychains/System.keychain" 2>/dev/null || true
    fi
  fi
}

case "${1:-}" in
  install) shift; do_install "$@" ;;
  cleanup) shift; do_cleanup "$@" ;;
  *) usage ;;
esac
