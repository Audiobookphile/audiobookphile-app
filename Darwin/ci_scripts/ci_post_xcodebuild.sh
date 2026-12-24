#!/bin/sh
# Don't use set -e — we want all diagnostics to run even if some fail
set +e

# Flipped to false if the built app's runtime configuration is invalid; the
# script exits non-zero at the end so the Xcode Cloud archive fails instead of
# shipping an app with a truncated URL or missing key.
CONFIG_OK=true

echo "========================================"
echo "=== ci_post_xcodebuild.sh diagnostics ==="
echo "========================================"
echo "CI_ARCHIVE_PATH: ${CI_ARCHIVE_PATH}"
echo "CI_PRODUCT: ${CI_PRODUCT}"
echo "CI_XCODEBUILD_ACTION: ${CI_XCODEBUILD_ACTION}"
echo "CI_XCODEBUILD_EXIT_CODE: ${CI_XCODEBUILD_EXIT_CODE}"
echo "CI_DERIVED_DATA_PATH: ${CI_DERIVED_DATA_PATH}"
echo "CI_RESULT_BUNDLE_PATH: ${CI_RESULT_BUNDLE_PATH}"

# ─── 1. Archive structure ───
if [ -n "$CI_ARCHIVE_PATH" ] && [ -d "$CI_ARCHIVE_PATH" ]; then
    echo ""
    echo "=== 1. FULL ARCHIVE TREE (depth 5) ==="
    find "$CI_ARCHIVE_PATH" -maxdepth 5 -print 2>/dev/null

    echo ""
    echo "=== 2. ARCHIVE Info.plist ==="
    cat "$CI_ARCHIVE_PATH/Info.plist" 2>/dev/null || echo "(no Info.plist)"

    # Find the .app inside the archive
    APP_PATH=$(find "$CI_ARCHIVE_PATH/Products" -name "*.app" -type d -maxdepth 3 2>/dev/null | head -1)
    echo ""
    echo "=== 3. APP BUNDLE PATH: ${APP_PATH:-NOT FOUND} ==="
    if [ -z "$APP_PATH" ]; then
        echo "❌ ERROR: No .app bundle found inside the archive"
        CONFIG_OK=false
    fi

    if [ -n "$APP_PATH" ] && [ -f "$APP_PATH/Info.plist" ]; then
        echo ""
        echo "=== 4. APP Info.plist ==="
        cat "$APP_PATH/Info.plist" 2>/dev/null | head -60 || echo "(no Info.plist in app)"

        # Built-Info.plist check: xcconfig parses "//" as a comment, so an
        # unescaped URL silently becomes "https:". Verify the keys the app
        # actually reads at runtime resolved to full URLs / real values.
        echo ""
        echo "=== 4b. RUNTIME CONFIG CHECK ==="
        check_https_key() {
            key_value=$(/usr/libexec/PlistBuddy -c "Print :$1" "$APP_PATH/Info.plist" 2>/dev/null)
            case "$key_value" in
                https://*) echo "✅ $1 = $key_value" ;;
                *) echo "❌ $1 resolved to '${key_value:-<missing>}' — expected a full https:// URL"; CONFIG_OK=false ;;
            esac
        }
        check_https_key ServerURL
        check_https_key SupabaseURL
        anon_key=$(/usr/libexec/PlistBuddy -c "Print :SupabaseAnonKey" "$APP_PATH/Info.plist" 2>/dev/null)
        case "$anon_key" in
            ""|testkey|*your_supabase_anon_key*) echo "❌ SupabaseAnonKey is empty or a placeholder"; CONFIG_OK=false ;;
            *) echo "✅ SupabaseAnonKey is set" ;;
        esac
        sentry_dsn_built=$(/usr/libexec/PlistBuddy -c "Print :SentryDSN" "$APP_PATH/Info.plist" 2>/dev/null)
        if [ -n "$sentry_dsn_built" ]; then
            check_https_key SentryDSN
        else
            echo "ℹ️ SentryDSN is empty (telemetry disabled)"
        fi
        if [ -f "$APP_PATH/PrivacyInfo.xcprivacy" ]; then
            echo "✅ PrivacyInfo.xcprivacy is at the app bundle root"
        else
            echo "❌ PrivacyInfo.xcprivacy is missing from the app bundle root"
            CONFIG_OK=false
        fi

        echo ""
        echo "=== 5. APP BUNDLE CONTENTS ==="
        ls -laR "$APP_PATH" 2>/dev/null | head -100

        echo ""
        echo "=== 6. EMBEDDED FRAMEWORKS ==="
        ls -la "$APP_PATH/Frameworks/" 2>/dev/null || echo "(no Frameworks dir)"

        echo ""
        echo "=== 7. CODE SIGNATURE OF APP ==="
        codesign -dvvv "$APP_PATH" 2>&1 || echo "(codesign -d failed)"

        echo ""
        echo "=== 8. CODE SIGNATURE VERIFICATION ==="
        codesign --verify --deep --strict --verbose=4 "$APP_PATH" 2>&1 || echo "(codesign --verify failed)"

        echo ""
        echo "=== 9. ENTITLEMENTS ==="
        codesign -d --entitlements - "$APP_PATH" 2>&1 || echo "(no entitlements)"

        # Check each framework
        if [ -d "$APP_PATH/Frameworks" ]; then
            for fw in "$APP_PATH/Frameworks"/*.framework; do
                if [ -d "$fw" ]; then
                    echo ""
                    echo "=== 10. FRAMEWORK: $(basename $fw) ==="
                    echo "--- Info.plist ---"
                    cat "$fw/Info.plist" 2>/dev/null | head -30 || echo "(no Info.plist)"
                    echo "--- Code Signature ---"
                    codesign -dvvv "$fw" 2>&1 || echo "(unsigned)"
                    echo "--- Architectures ---"
                    lipo -info "$fw/$(basename $fw .framework)" 2>/dev/null || echo "(lipo failed)"
                fi
            done

            for dylib in "$APP_PATH/Frameworks"/*.dylib; do
                if [ -f "$dylib" ]; then
                    echo ""
                    echo "=== 10. DYLIB: $(basename $dylib) ==="
                    echo "--- Code Signature ---"
                    codesign -dvvv "$dylib" 2>&1 || echo "(unsigned)"
                    echo "--- Architectures ---"
                    lipo -info "$dylib" 2>/dev/null || echo "(lipo failed)"
                fi
            done
        fi
    fi
else
    echo ""
    echo "=== WARNING: No archive found at CI_ARCHIVE_PATH ==="
fi

# ─── 2. Export error logs ───
echo ""
echo "========================================"
echo "=== EXPORT ERROR LOGS ==="
echo "========================================"

# Check all export log directories
for logdir in /Volumes/workspace/tmp/*-export-archive-logs; do
    if [ -d "$logdir" ]; then
        echo ""
        echo "=== Export logs in: $logdir ==="
        find "$logdir" -type f 2>/dev/null | while read f; do
            echo ""
            echo "--- $f ---"
            cat "$f" 2>/dev/null
        done
    fi
done

# IDEDistribution logs (often contain the real error)
echo ""
echo "=== IDEDistribution logs ==="
find /Volumes/workspace/tmp -name "IDEDistribution*" -type f 2>/dev/null | while read f; do
    echo ""
    echo "--- $f ---"
    cat "$f" 2>/dev/null
done

# Any .log files in tmp
echo ""
echo "=== Other log files in /Volumes/workspace/tmp ==="
find /Volumes/workspace/tmp -name "*.log" -type f 2>/dev/null | while read f; do
    echo ""
    echo "--- $f ---"
    tail -100 "$f" 2>/dev/null
done

# ─── 3. Xcode Cloud export plists ───
echo ""
echo "========================================"
echo "=== EXPORT OPTIONS PLISTS ==="
echo "========================================"
for plist in /Volumes/workspace/ci/*-exportoptions.plist; do
    if [ -f "$plist" ]; then
        echo ""
        echo "--- $plist ---"
        cat "$plist" 2>/dev/null
    fi
done

# ─── 4. Provisioning profiles ───
echo ""
echo "========================================"
echo "=== PROVISIONING PROFILES ==="
echo "========================================"
find ~/Library/MobileDevice/Provisioning\ Profiles -name "*.mobileprovision" 2>/dev/null | while read p; do
    echo ""
    echo "--- $(basename "$p") ---"
    security cms -D -i "$p" 2>/dev/null | grep -A2 "Name\|TeamIdentifier\|application-identifier\|Entitlements" | head -20
done

echo ""
echo "=== SIGNING IDENTITIES ==="
security find-identity -v -p codesigning 2>/dev/null | head -20 || echo "(none found)"

# ─── 6. Remediation advice on export failure ───
EXPORT_FAILED=false
for logdir in /Volumes/workspace/tmp/*-export-archive-logs; do
    [ -d "$logdir" ] && EXPORT_FAILED=true
done

if [ "$EXPORT_FAILED" = "true" ]; then
    echo ""
    echo "========================================"
    echo "⚠️  EXPORT FAILED — NEXT STEPS"
    echo "========================================"
    echo ""
    echo "1. Review the export logs above for the specific error."
    echo ""
    echo "2. If the archive is a 'Generic Archive' (Products/ contains"
    echo "   usr/local/ instead of Applications/), ensure SKIP_INSTALL"
    echo "   is YES for all framework targets and NO for the app target."
    echo ""
    echo "3. If signing artifacts are stale or corrupted, DELETE XCODE"
    echo "   CLOUD DATA to force regeneration of certificates/profiles:"
    echo ""
    echo "   App Store Connect → Audiobookphile → Xcode Cloud"
    echo "   → Settings → 'Delete Xcode Cloud Data'"
    echo ""
    echo "   This clears cached signing artifacts and often resolves"
    echo "   persistent exit code 70 failures."
    echo ""
    echo "4. After deleting, trigger a new build from Xcode Cloud."
    echo "========================================"
fi

# ─── 7. Sentry dSYM upload (symbolication) ───
# Best practice for Xcode Cloud: ship debug symbols to Sentry so crash
# reports are symbolicated (a raw crash only shows a signal number without
# them). This is a no-op unless SENTRY_DSN + SENTRY_AUTH_TOKEN are set as
# Xcode Cloud environment variables, plus SENTRY_ORG and SENTRY_PROJECT.
if [ -n "$SENTRY_DSN" ] && [ -n "$SENTRY_AUTH_TOKEN" ]; then
    echo ""
    echo "========================================"
    echo "=== Sentry dSYM Upload ==="
    echo "========================================"

    if ! command -v sentry-cli >/dev/null 2>&1; then
        echo "Installing sentry-cli via Homebrew..."
        brew install getsentry/tools/sentry-cli || echo "⚠️ sentry-cli install failed; skipping dSYM upload"
    fi

    if command -v sentry-cli >/dev/null 2>&1; then
        if [ -z "$SENTRY_ORG" ] || [ -z "$SENTRY_PROJECT" ]; then
            echo "⚠️ SENTRY_ORG / SENTRY_PROJECT not set; skipping dSYM upload"
        else
            export SENTRY_AUTH_TOKEN
            export SENTRY_ORG
            export SENTRY_PROJECT
            DSYM_DIR="$CI_ARCHIVE_PATH/dSYMs"
            if [ -d "$DSYM_DIR" ]; then
                echo "Uploading dSYMs from $DSYM_DIR"
                sentry-cli debug-files upload --org "$SENTRY_ORG" --project "$SENTRY_PROJECT" "$DSYM_DIR" \
                    || echo "⚠️ dSYM upload failed (crash reports will be unsymbolicated)"
            else
                echo "No dSYMs found at $DSYM_DIR; skipping"
            fi

            # Create/finalize the Sentry release with the same name the app
            # reports (audiobookphile-app@<version>+<build>, see
            # AudiobookphileApp.swift / TelemetryService.swift) so crash
            # events associate with this release and its commits.
            if [ -n "${APP_PATH:-}" ] && [ -f "$APP_PATH/Info.plist" ]; then
                APP_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist" 2>/dev/null)
                APP_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Info.plist" 2>/dev/null)
                if [ -n "$APP_VERSION" ] && [ -n "$APP_BUILD" ]; then
                    RELEASE="audiobookphile-app@${APP_VERSION}+${APP_BUILD}"
                    echo "Creating Sentry release $RELEASE"
                    sentry-cli releases new "$RELEASE" \
                        || echo "⚠️ Could not create Sentry release $RELEASE (may already exist)"
                    sentry-cli releases set-commits "$RELEASE" --auto \
                        || echo "⚠️ Could not attach commits to Sentry release $RELEASE"
                    sentry-cli releases finalize "$RELEASE" \
                        || echo "⚠️ Could not finalize Sentry release $RELEASE"
                fi
            fi
        fi
    fi
else
    echo ""
    echo "=== Sentry dSYM upload skipped (SENTRY_DSN / SENTRY_AUTH_TOKEN not set) ==="
fi

echo ""
echo "========================================"
echo "=== ci_post_xcodebuild.sh complete ==="
echo "========================================"

if [ "$CONFIG_OK" != "true" ]; then
    echo "❌ Built app runtime configuration check failed — see section 4b above."
    exit 1
fi
