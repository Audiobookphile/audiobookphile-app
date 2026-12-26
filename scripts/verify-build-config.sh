#!/bin/bash
# Verify the resolved xcconfig values are intact before building/uploading.
# Guards against the classic xcconfig trap where raw "https://" values are
# truncated to "https:" because "//" starts a comment.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

BUILT_APP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --built-app)
      BUILT_APP="${2:-}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--built-app /path/to/Audiobookphile.app]" >&2
      exit 2
      ;;
  esac
done

CREATED_ENV=0
if [ ! -f "$APP_DIR/Skip.env" ]; then
  cp "$APP_DIR/Skip.env.example" "$APP_DIR/Skip.env"
  CREATED_ENV=1
fi
cleanup() {
  if [ "$CREATED_ENV" = "1" ]; then rm -f "$APP_DIR/Skip.env"; fi
}
trap cleanup EXIT

SETTINGS="$(xcodebuild -showBuildSettings \
  -workspace "$APP_DIR/Project.xcworkspace" \
  -scheme "Audiobookphile App" \
  -configuration Release 2>/dev/null)"

value_for() {
  printf '%s\n' "$SETTINGS" | grep -E "^[[:space:]]*$1 = " | head -1 | sed -E "s/^[[:space:]]*$1 = //"
}

FAIL=0

for KEY in API_SERVER_URL NEXT_PUBLIC_SUPABASE_URL; do
  VALUE="$(value_for "$KEY" || true)"
  case "$VALUE" in
    https://*) echo "✅ $KEY = $VALUE" ;;
    *) echo "❌ $KEY resolved to '${VALUE:-<empty>}' — expected a full https:// URL (see Skip.env.example: escape // as /\$()/)" >&2; FAIL=1 ;;
  esac
done

# Custom runtime keys are expanded from Darwin/Info.plist; make sure the
# template still references the build settings that carry the values.
for PAIR in "ServerURL:API_SERVER_URL" "SupabaseURL:NEXT_PUBLIC_SUPABASE_URL" "SupabaseAnonKey:NEXT_PUBLIC_SUPABASE_ANON_KEY" "SentryDSN:SENTRY_DSN"; do
  PLIST_KEY="${PAIR%%:*}"
  SETTING="${PAIR##*:}"
  TEMPLATE_VALUE="$(/usr/libexec/PlistBuddy -c "Print :$PLIST_KEY" "$APP_DIR/Darwin/Info.plist" 2>/dev/null || true)"
  if [ "$TEMPLATE_VALUE" != "\$($SETTING)" ]; then
    echo "❌ Darwin/Info.plist:$PLIST_KEY is '${TEMPLATE_VALUE:-<missing>}' — expected \$($SETTING)" >&2
    FAIL=1
  fi
done

SENTRY_VALUE="$(value_for SENTRY_DSN || true)"
if [ -n "$SENTRY_VALUE" ]; then
  case "$SENTRY_VALUE" in
    https://*) echo "✅ SENTRY_DSN resolves to a full URL" ;;
    *) echo "❌ SENTRY_DSN resolved to '$SENTRY_VALUE' — expected a full https:// URL" >&2; FAIL=1 ;;
  esac
fi

if [ -f "$APP_DIR/VERSION" ]; then
  EXPECTED_VERSION="$(tr -d '[:space:]' < "$APP_DIR/VERSION")"
  RESOLVED_VERSION="$(value_for MARKETING_VERSION || true)"
  if [ "$RESOLVED_VERSION" != "$EXPECTED_VERSION" ]; then
    echo "❌ MARKETING_VERSION resolved to '$RESOLVED_VERSION' but VERSION is '$EXPECTED_VERSION'" >&2
    FAIL=1
  else
    echo "✅ MARKETING_VERSION = $RESOLVED_VERSION"
  fi

  # The resolved build setting can be right by accident (project/inherited
  # defaults); the checked-in xcconfig is the pinned source of truth that
  # distribute.sh archives from. Cross-check the file itself so drift between
  # the two files is caught even when xcodebuild never runs.
  if [ -f "$APP_DIR/Darwin/Audiobookphile.xcconfig" ]; then
    XCCONFIG_VERSION="$(grep -E '^[[:space:]]*#?[[:space:]]*MARKETING_VERSION[[:space:]]*=' \
      "$APP_DIR/Darwin/Audiobookphile.xcconfig" | head -1 \
      | sed -E 's/^[[:space:]]*[#]*[[:space:]]*MARKETING_VERSION[[:space:]]*=[[:space:]]*//; s/[[:space:]]+$//' || true)"
    if [ -z "$XCCONFIG_VERSION" ]; then
      echo "❌ Darwin/Audiobookphile.xcconfig has no MARKETING_VERSION entry — set it to match $APP_DIR/VERSION ('$EXPECTED_VERSION')" >&2
      FAIL=1
    elif [ "$XCCONFIG_VERSION" != "$EXPECTED_VERSION" ]; then
      echo "❌ Darwin/Audiobookphile.xcconfig MARKETING_VERSION is '$XCCONFIG_VERSION' but $APP_DIR/VERSION is '$EXPECTED_VERSION' — update both files together" >&2
      FAIL=1
    else
      echo "✅ Darwin/Audiobookphile.xcconfig MARKETING_VERSION = $XCCONFIG_VERSION"
    fi
  else
    echo "❌ Darwin/Audiobookphile.xcconfig is missing — cannot cross-check MARKETING_VERSION against $APP_DIR/VERSION" >&2
    FAIL=1
  fi
else
  echo "❌ VERSION file is missing at $APP_DIR/VERSION" >&2
  FAIL=1
fi

# Optional: verify the built app bundle (expanded Info.plist + privacy manifest).
if [ -n "$BUILT_APP" ]; then
  BUILT_PLIST="$BUILT_APP/Info.plist"
  if [ ! -f "$BUILT_PLIST" ]; then
    echo "❌ Built app Info.plist not found at $BUILT_PLIST" >&2
    FAIL=1
  else
    built_value() {
      /usr/libexec/PlistBuddy -c "Print :$1" "$BUILT_PLIST" 2>/dev/null || true
    }
    for KEY in ServerURL SupabaseURL; do
      VALUE="$(built_value "$KEY")"
      case "$VALUE" in
        https://*) echo "✅ built Info.plist $KEY = $VALUE" ;;
        *) echo "❌ built Info.plist $KEY is '${VALUE:-<missing>}' — expected a full https:// URL" >&2; FAIL=1 ;;
      esac
    done
    # Release-time scripts (ci_post_clone.sh / ci_post_xcodebuild.sh) enforce a
    # real (non-placeholder) key; here we only verify the key expanded at all.
    BUILT_KEY="$(built_value SupabaseAnonKey)"
    case "$BUILT_KEY" in
      ""|'$(NEXT_PUBLIC_SUPABASE_ANON_KEY)')
        echo "❌ built Info.plist SupabaseAnonKey is empty or unexpanded" >&2
        FAIL=1
        ;;
      *) echo "✅ built Info.plist SupabaseAnonKey is set" ;;
    esac
    BUILT_DSN="$(built_value SentryDSN)"
    if [ -n "$BUILT_DSN" ]; then
      case "$BUILT_DSN" in
        https://*) echo "✅ built Info.plist SentryDSN is a full URL" ;;
        *) echo "❌ built Info.plist SentryDSN is '$BUILT_DSN' — expected a full https:// URL" >&2; FAIL=1 ;;
      esac
    fi
    if [ -f "$APP_DIR/VERSION" ]; then
      BUILT_VERSION="$(built_value CFBundleShortVersionString)"
      if [ "$BUILT_VERSION" != "$EXPECTED_VERSION" ]; then
        echo "❌ built Info.plist CFBundleShortVersionString is '$BUILT_VERSION' but VERSION is '$EXPECTED_VERSION'" >&2
        FAIL=1
      else
        echo "✅ built Info.plist version = $BUILT_VERSION"
      fi
    fi
    if [ -f "$BUILT_APP/PrivacyInfo.xcprivacy" ]; then
      echo "✅ PrivacyInfo.xcprivacy is at the app bundle root"
    else
      echo "❌ PrivacyInfo.xcprivacy is missing from the app bundle root ($BUILT_APP)" >&2
      FAIL=1
    fi
  fi
fi

exit "$FAIL"
