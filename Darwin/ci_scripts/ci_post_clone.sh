#!/bin/sh
# Xcode Cloud post-clone script.
#
# - Trusts Skip SwiftPM plugins/macros in this ephemeral build environment.
# - Generates Skip.env at the repo root from Xcode Cloud environment variables.
#
# Xcode Cloud workflow configuration (including the Xcode version) is managed
# from App Store Connect or with scripts/pin_xcode_version.sh. Never mutate
# workflow settings from a build script.
set -e

defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidation -bool YES || true
defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidatation -bool YES || true
defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation -bool YES || true

# Optional guard: if XCODE_PIN_VERSION is set in the workflow environment, make
# sure the workflow is actually running that Xcode version.
if [ -n "${XCODE_PIN_VERSION:-}" ]; then
  ACTUAL_XCODE="$(xcodebuild -version 2>/dev/null | head -1 | awk '{print $2}')"
  case "$ACTUAL_XCODE" in
    "$XCODE_PIN_VERSION"*)
      echo "✅ Running Xcode $ACTUAL_XCODE (matches XCODE_PIN_VERSION=$XCODE_PIN_VERSION)"
      ;;
    *)
      echo "⚠️  Running Xcode ${ACTUAL_XCODE:-unknown} but XCODE_PIN_VERSION=$XCODE_PIN_VERSION — pin the workflow in App Store Connect or with scripts/pin_xcode_version.sh"
      ;;
  esac
fi

# Force defaults on xcodebuild and global domains just in case
defaults write com.apple.dt.xcodebuild IDESkipPackagePluginFingerprintValidatation -bool YES || true
defaults write com.apple.dt.xcodebuild IDESkipPackagePluginFingerprintValidation -bool YES || true
defaults write -g IDESkipPackagePluginFingerprintValidatation -bool YES || true
defaults write -g IDESkipPackagePluginFingerprintValidation -bool YES || true
defaults write com.apple.dt.xcodebuild IDESkipMacroFingerprintValidation -bool YES || true
defaults write -g IDESkipMacroFingerprintValidation -bool YES || true

echo "Defaults applied:"
defaults read com.apple.dt.Xcode | grep IDESkip || true

echo "=== Generating Skip.env ==="
# Xcode Cloud provides CI_PRIMARY_REPOSITORY_PATH pointing to the repo root
WORKSPACE_PATH="${CI_PRIMARY_REPOSITORY_PATH:-$(git rev-parse --show-toplevel)}"
ENV_FILE="$WORKSPACE_PATH/Skip.env"

echo "Writing Skip.env to $ENV_FILE"

echo "=== Validating Environment Variables ==="
if [ -z "${NEXT_PUBLIC_SUPABASE_URL:-}" ] || [ "$NEXT_PUBLIC_SUPABASE_URL" = "https://your-supabase-url.supabase.co" ]; then
    echo "❌ ERROR: NEXT_PUBLIC_SUPABASE_URL is not set in Xcode Cloud."
    echo "Please add it to the Xcode Cloud Workflow Environment Variables."
    exit 1
fi

if [ -z "${NEXT_PUBLIC_SUPABASE_ANON_KEY:-}" ] || [ "$NEXT_PUBLIC_SUPABASE_ANON_KEY" = "your_supabase_anon_key" ]; then
    echo "❌ ERROR: NEXT_PUBLIC_SUPABASE_ANON_KEY is not set in Xcode Cloud."
    echo "Please add it to the Xcode Cloud Workflow Environment Variables."
    exit 1
fi

RESOLVED_TEAM_ID="${SKIP_TEAM_ID:-${TEAM_ID:-${CI_TEAM_ID:-}}}"
if [ -z "$RESOLVED_TEAM_ID" ] || [ "$RESOLVED_TEAM_ID" = "YOUR_APPLE_TEAM_ID" ]; then
    echo "❌ ERROR: TEAM_ID is not set in Xcode Cloud."
    echo "Please add your 10-character Apple Developer Team ID to the Xcode Cloud Workflow Environment Variables."
    exit 1
fi

RESOLVED_API_SERVER_URL="${SKIP_API_SERVER_URL:-${API_SERVER_URL:-https://audiobookphile.app/api}}"
echo "✅ Environment variables validated."

# xcconfig treats "//" as the start of a comment, which truncates a URL value
# to "https:". Writing URLs as "https:/$()/host" keeps them intact because $()
# is an empty xcconfig variable.
xcconfig_url() {
    printf '%s' "$1" | sed 's#://#:/$()/#'
}

# Single source of truth for the marketing version: the repo-root VERSION file.
# Never override it from workflow environment variables — that is how the
# archive, Info.plist and App Store version drifted apart in the past.
if [ ! -f "$WORKSPACE_PATH/VERSION" ]; then
    echo "❌ ERROR: $WORKSPACE_PATH/VERSION is missing."
    exit 1
fi
REPO_VERSION="$(tr -d '[:space:]' < "$WORKSPACE_PATH/VERSION")"
if [ -z "$REPO_VERSION" ]; then
    echo "❌ ERROR: $WORKSPACE_PATH/VERSION is empty."
    exit 1
fi
echo "✅ Marketing version from VERSION: $REPO_VERSION"

cat << INNER_EOF > "$ENV_FILE"
PRODUCT_NAME = ${SKIP_PRODUCT_NAME:-${PRODUCT_NAME:-Audiobookphile}}
PRODUCT_BUNDLE_IDENTIFIER = ${SKIP_BUNDLE_ID:-${PRODUCT_BUNDLE_IDENTIFIER:-club.foodshare.audiobookphile}}
MARKETING_VERSION = ${REPO_VERSION}
CURRENT_PROJECT_VERSION = ${CI_BUILD_NUMBER:-1}
ANDROID_PACKAGE_NAME = ${SKIP_ANDROID_PACKAGE_NAME:-audiobookphile.module}
TEAM_ID = ${RESOLVED_TEAM_ID}
API_SERVER_URL = $(xcconfig_url "${RESOLVED_API_SERVER_URL}")
NEXT_PUBLIC_SUPABASE_URL = $(xcconfig_url "${NEXT_PUBLIC_SUPABASE_URL}")
NEXT_PUBLIC_SUPABASE_ANON_KEY = ${NEXT_PUBLIC_SUPABASE_ANON_KEY}
SENTRY_DSN = $(xcconfig_url "${SENTRY_DSN:-}")
INNER_EOF

echo "Skip.env successfully generated!"
