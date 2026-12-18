#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# distribute.sh
#
# Programmatic End-to-End iOS Distribution using App Store Connect API Token:
# - Archive iOS app with automatic provisioning via ASC API Key
# - Export IPA with App Store Connect distribution profile
# - Upload binary using xcrun altool
# - Poll ingestion & distribute to TestFlight groups
# - Attach to App Store Version & submit for Production review
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

show_help() {
  cat <<EOF
Usage: ./scripts/distribute.sh <command> [options]

Commands:
  archive                 Build and archive the iOS app using ASC API credentials
  export                  Export the archive to a production .ipa package
  upload                  Upload the .ipa to App Store Connect via xcrun altool
  testflight              Poll ingestion and link build to TestFlight beta groups
  production              Poll ingestion, attach to App Store Version, and submit
  all-testflight          Run archive -> export -> upload -> testflight
  all-production          Run archive -> export -> upload -> production
  screenshots             Audit and synchronize screenshots to App Store Version
  status                  Check current builds, TestFlight groups, and versions

Options:
  --group <name>          TestFlight beta group name (default: all groups)
  --whats-new "<text>"    Release notes / What to test
  --version-string <ver>  Version number to create in App Store (e.g. 1.0.1)
  --submit                (Production only) Automatically submit for App Store review

Environment Variables:
  ASC_KEY_ID              App Store Connect API Key ID (10 chars, e.g. 2X9R4HXF34) — required
  ASC_ISSUER_ID           App Store Connect Issuer ID (UUID) — required
  ASC_KEY_PATH            Path to AuthKey_<KEY_ID>.p8 (or placed in ~/.appstoreconnect/private_keys/)
  BUILD_NUMBER            Optional build number override (default: next App Store Connect build)
  DEVELOPMENT_TEAM        Optional Apple team ID override (default: DCKVD6LKYV)

The marketing version always comes from the repo-root VERSION file; the archive
and IPA are verified against it before upload.

Note: App Store Connect uploads for main are owned by Xcode Cloud. Use these
commands for manual TestFlight / production releases only.

Examples:
  ./scripts/distribute.sh all-testflight --whats-new "Bug fixes and audio improvements"
  ./scripts/distribute.sh all-production --submit-review
EOF
}

# ── Parse Command first so help works without env ──
if [ $# -eq 0 ]; then
  show_help
  exit 1
fi

COMMAND="$1"
shift

if [ "$COMMAND" = "help" ] || [ "$COMMAND" = "--help" ] || [ "$COMMAND" = "-h" ]; then
  show_help
  exit 0
fi

# ── 1. Validate Environment ──
: "${ASC_KEY_ID:?Set ASC_KEY_ID to your App Store Connect API key ID}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID to your App Store Connect issuer ID}"
export ASC_KEY_ID ASC_ISSUER_ID
export DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-DCKVD6LKYV}"

if [ -z "${ASC_KEY_PATH:-}" ]; then
  CANDIDATES=(
    "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
    "$HOME/.private_keys/AuthKey_${ASC_KEY_ID}.p8"
    "$APP_DIR/private_keys/AuthKey_${ASC_KEY_ID}.p8"
    "$APP_DIR/AuthKey_${ASC_KEY_ID}.p8"
  )
  for c in "${CANDIDATES[@]}"; do
    if [ -f "$c" ]; then
      ASC_KEY_PATH="$c"
      break
    fi
  done
fi

if [ -z "${ASC_KEY_PATH:-}" ] || [ ! -f "$ASC_KEY_PATH" ]; then
  echo "❌ Error: App Store Connect private key (.p8) not found."
  echo "Place it at ~/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8 or set ASC_KEY_PATH."
  exit 1
fi
export ASC_KEY_PATH

WORKSPACE="$APP_DIR/Project.xcworkspace"
SCHEME="${SCHEME:-Audiobookphile App}"
BUILD_DIR="$APP_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/Audiobookphile.xcarchive"
IPA_DIR="$BUILD_DIR/ipa"
IPA_PATH="$IPA_DIR/Audiobookphile.ipa"
EXPORT_OPTIONS="$APP_DIR/exportOptions-appstore.plist"


BUILD_NUMBER="${BUILD_NUMBER:-}"
get_version() {
  if [ ! -f "$APP_DIR/VERSION" ]; then
    echo "❌ Error: VERSION file not found at $APP_DIR/VERSION." >&2
    exit 1
  fi
  local version
  version="$(tr -d '[:space:]' < "$APP_DIR/VERSION")"
  if [ -z "$version" ]; then
    echo "❌ Error: VERSION file at $APP_DIR/VERSION is empty." >&2
    exit 1
  fi
  printf '%s\n' "$version"
}

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true
}

assert_plist_matches_version() {
  local plist="$1" label="$2" actual_version actual_build expected_version
  expected_version="$(get_version)"
  actual_version="$(plist_value "$plist" CFBundleShortVersionString)"
  actual_build="$(plist_value "$plist" CFBundleVersion)"
  if [ "$actual_version" != "$expected_version" ]; then
    echo "❌ Error: $label marketing version '$actual_version' does not match VERSION '$expected_version'" >&2
    exit 1
  fi
  if [ -n "$BUILD_NUMBER" ] && [ "$actual_build" != "$BUILD_NUMBER" ]; then
    echo "❌ Error: $label build number '$actual_build' does not match expected '$BUILD_NUMBER'" >&2
    exit 1
  fi
  echo "✅ $label version validated: $actual_version ($actual_build)"
}

assert_archive_metadata() {
  local app_plist
  app_plist="$(find "$ARCHIVE_PATH/Products/Applications" -maxdepth 2 -path "*.app/Info.plist" -type f 2>/dev/null | head -1 || true)"
  if [ -z "$app_plist" ]; then
    echo "❌ Error: Could not find the app Info.plist in $ARCHIVE_PATH" >&2
    exit 1
  fi
  assert_plist_matches_version "$app_plist" "Archive"
}

assert_ipa_metadata() {
  local entry tmp_plist
  entry="$(unzip -Z1 "$IPA_PATH" 2>/dev/null | grep -E '^Payload/[^/]+\.app/Info\.plist$' | head -1 || true)"
  if [ -z "$entry" ]; then
    echo "❌ Error: Could not find the app Info.plist inside $IPA_PATH" >&2
    exit 1
  fi
  tmp_plist="$(mktemp)"
  unzip -p "$IPA_PATH" "$entry" > "$tmp_plist"
  assert_plist_matches_version "$tmp_plist" "IPA"
  rm -f "$tmp_plist"
}

get_build_number() {
  if [ -z "$BUILD_NUMBER" ]; then
    BUILD_NUMBER=$(python3 "$SCRIPT_DIR/distribute.py" next-build-number 2>/dev/null || echo "1")
  fi
  echo "$BUILD_NUMBER"
}

cmd_archive() {
  echo "📦 Step 1: Archiving $SCHEME..."
  mkdir -p "$BUILD_DIR"

  BUILD_NUMBER=$(get_build_number)
  local target_version
  target_version="$(get_version)"
  echo "  Target version: $target_version (build $BUILD_NUMBER)"

  xcodebuild archive \
    -workspace "$WORKSPACE" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
    DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-DCKVD6LKYV}" \
    MARKETING_VERSION="$target_version" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    CODE_SIGNING_ALLOWED=NO \
    SKIP_ZERO=true \
    -skipPackagePluginValidation \
    -skipMacroValidation
  prune_vestigial_frameworks "$(find "$ARCHIVE_PATH/Products/Applications" -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -1)"
  assert_archive_metadata
  echo "✅ Archive created at $ARCHIVE_PATH"
}

cmd_export() {
  echo "📤 Step 2: Exporting IPA..."
  mkdir -p "$IPA_DIR"
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$IPA_DIR" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  
  # Find exported ipa if name differs
  ACTUAL_IPA=$(find "$IPA_DIR" -name "*.ipa" -type f | head -1)
  if [ -n "$ACTUAL_IPA" ]; then
    IPA_PATH="$ACTUAL_IPA"
  fi
  assert_ipa_metadata
  echo "✅ Export complete: $IPA_PATH"
}

prune_vestigial_frameworks() {
  # Xcode 27 merges sentry-cocoa into Audiobookphile.framework (5339 Sentry
  # symbols live there, nothing links @rpath/Sentry.framework) yet still embeds
  # a 49 KB Sentry.framework/Sentry stub that exports zero symbols, and App
  # Store validation rejects the whole upload with 90035 because of it.
  #
  # Remove only frameworks that export nothing AND are named by no other
  # binary's loader command, so a real dependency can never be dropped. This
  # runs on the ARCHIVE, before -exportArchive, so Xcode re-signs and re-seals
  # the bundle afterwards — deleting files from an exported IPA instead would
  # break its code seal.
  local app="$1" fw name bin refs
  [ -d "$app" ] || return 0
  while IFS= read -r -d '' fw; do
    name="$(basename "$fw" .framework)"
    bin="$fw/$name"
    [ -f "$bin" ] || continue
    if [ "$(nm -gU "$bin" 2>/dev/null | wc -l | tr -d ' ')" -gt 0 ]; then
      continue
    fi
    # `|| true` because pipefail turns grep's "no match" (exit 1) into a failed
    # assignment, which would abort this script under `set -e`.
    refs="$(find "$app" -type f -perm -u+x -maxdepth 4 2>/dev/null \
      | grep -v "^$fw/" \
      | while IFS= read -r f; do otool -L "$f" 2>/dev/null | grep -q "/$name.framework/" && echo hit; done | head -1 || true)"
    if [ -z "$refs" ]; then
      rm -rf "$fw"
      echo "  🗑️ removed vestigial $(basename "$fw") (no exported symbols, no loader reference)"
    fi
  done < <(find "$app" -maxdepth 3 -name "*.framework" -type d -print0 2>/dev/null)
}

resign_ipa() {
  # Best-effort only, and deliberately isolated from `set -e`: a re-sign that
  # cannot be done must leave the exported IPA exactly as it is. (CI's throwaway
  # keychain has no WWDR intermediate, so codesign reports "no identity found"
  # for the distribution identity.) The stub pruning that App Store validation
  # actually needs already happened on the archive, before export.
  (
  set +e
  echo "  ℹ️ checking whether the embedded frameworks can be re-signed"
  local identity tmp app fw out
  identity="${RESIGN_IDENTITY:-}"
  if [ -z "$identity" ]; then
    tmp="$(mktemp -d)"
    unzip -q "$IPA_PATH" -d "$tmp"
    app="$(find "$tmp/Payload" -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -1)"
    rm -rf "$tmp"
    [ -n "$app" ] || return 0
    identity="$(codesign -dvv "$app" 2>&1 | awk -F'Authority=' '/Authority=/{print $2; exit}')"
  fi
  [ -n "$identity" ] || return 0

  if [ -n "${KEYCHAIN_PATH:-}" ] && [ -e "$KEYCHAIN_PATH" ]; then
    [ -n "${KEYCHAIN_PASSWORD:-}" ] && security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH" 2>/dev/null || true
    security default-keychain -d user -s "$KEYCHAIN_PATH" 2>/dev/null || true
  fi

  # Prove the identity is usable before touching the payload.
  tmp="$(mktemp -d)"
  unzip -q "$IPA_PATH" -d "$tmp"
  app="$(find "$tmp/Payload" -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -1)"
  fw="$(find "$app" -maxdepth 3 -name "*.framework" -type d 2>/dev/null | head -1)"
  if [ -z "$app" ] || [ -z "$fw" ]; then
    rm -rf "$tmp"; return 0
  fi
  if ! out="$(codesign --force --timestamp --sign "$identity" "$fw" 2>&1)"; then
    echo "  ℹ️ cannot re-sign with '$identity' ($(printf '%s' "$out" | head -1))"
    echo "  ℹ️ keeping the signatures the exporter produced."
    rm -rf "$tmp"; return 0
  fi

  while IFS= read -r -d '' fw; do
    codesign --force --timestamp --sign "$identity" "$fw" >/dev/null 2>&1 || true
  done < <(find "$app" -maxdepth 3 -name "*.framework" -type d -print0 2>/dev/null)
  while IFS= read -r -d '' fw; do
    codesign --force --timestamp --sign "$identity" "$fw" >/dev/null 2>&1 || true
  done < <(find "$app" -maxdepth 3 -name "*.dylib" -type f -print0 2>/dev/null)

  if ! out="$(codesign --force --timestamp --preserve-metadata=entitlements,requirements,flags \
      --sign "$identity" "$app" 2>&1)"; then
    echo "  ⚠️ could not re-sign the app bundle ($(printf '%s' "$out" | head -1)) — keeping the exported IPA."
    rm -rf "$tmp"; return 0
  fi
  codesign --verify --deep --strict "$app" 2>/dev/null \
    || { echo "  ⚠️ re-signed bundle fails verification — keeping the exported IPA."; rm -rf "$tmp"; return 0; }

  rm -f "$IPA_PATH"
  ( cd "$tmp" && zip -qry "$IPA_PATH" Payload )
  rm -rf "$tmp"
  echo "  ✅ IPA re-signed with '$identity'"
  )
  return 0
}

cmd_upload() {
  echo "🚀 Step 3: Validating and uploading IPA to App Store Connect..."
  ACTUAL_IPA=$(find "$IPA_DIR" -name "*.ipa" -type f 2>/dev/null | head -1)
  if [ -n "$ACTUAL_IPA" ]; then
    IPA_PATH="$ACTUAL_IPA"
  fi

  if [ ! -f "$IPA_PATH" ]; then
    echo "❌ Error: IPA not found at $IPA_PATH. Run './scripts/distribute.sh export' first."
    exit 1
  fi
  assert_ipa_metadata
  resign_ipa
  assert_ipa_metadata

  export API_PRIVATE_KEYS_DIR="${API_PRIVATE_KEYS_DIR:-$HOME/.appstoreconnect/private_keys}"

  xcrun altool --validate-app \
    -f "$IPA_PATH" \
    -t ios \
    --apiKey "$ASC_KEY_ID" \
    --apiIssuer "$ASC_ISSUER_ID"

  echo "  Validation succeeded. Uploading package..."
  xcrun altool --upload-app \
    -f "$IPA_PATH" \
    -t ios \
    --apiKey "$ASC_KEY_ID" \
    --apiIssuer "$ASC_ISSUER_ID"
  echo "✅ IPA uploaded to App Store Connect!"
}


case "$COMMAND" in
  archive)
    cmd_archive
    ;;
  export)
    cmd_export
    ;;
  upload)
    cmd_upload
    ;;
  status)
    python3 "$SCRIPT_DIR/distribute.py" status "$@"
    ;;
  screenshots)
    python3 "$SCRIPT_DIR/distribute.py" screenshots "$@"
    ;;
  testflight)
    python3 "$SCRIPT_DIR/distribute.py" testflight "$@"
    ;;
  production)
    python3 "$SCRIPT_DIR/distribute.py" production "$@"
    ;;
  all-testflight)
    cmd_archive
    cmd_export
    cmd_upload
    python3 "$SCRIPT_DIR/distribute.py" testflight --build-version "$BUILD_NUMBER" "$@"
    ;;
  all-production)
    cmd_archive
    cmd_export
    cmd_upload
    python3 "$SCRIPT_DIR/distribute.py" production --build-version "$BUILD_NUMBER" --version-string "$(get_version)" "$@"
    ;;
  help|--help|-h)
    show_help
    ;;
  *)
    echo "Unknown command: $COMMAND"
    show_help
    exit 1
    ;;
esac
