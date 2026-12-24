#!/bin/bash
set -euo pipefail

echo "🔒 Running Mobile Security & Package Audit..."

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CLI_BIN="$REPO_ROOT/../audiobookphile-backend/crates/cli/target/release/audiobookphile"

if command -v audiobookphile >/dev/null 2>&1; then
    audiobookphile audit --path "$REPO_ROOT" --strict
    exit 0
fi

if [ -f "$CLI_BIN" ]; then
    "$CLI_BIN" audit --path "$REPO_ROOT" --strict
    exit 0
fi

# 1. Secret Scan Audit
# Includes ZXlKaGJHY2l, the base64 prefix of a JWT header ({"alg":...}), so a
# base64-obfuscated key cannot slip past the plain-JWT check.
FORBIDDEN_PATTERNS="eyJhbGci|ZXlKaGJHY2l|sbp_[a-zA-Z0-9]{20,}|SUPABASE_SERVICE_ROLE_KEY=[a-zA-Z0-9]|BEGIN PRIVATE KEY|sk_live_[a-zA-Z0-9]{20,}|AKIA[0-9A-Z]{16}"
LEAKS=$(grep -r -E -n "$FORBIDDEN_PATTERNS" Sources/ 2>/dev/null | grep -v '\.example' || true)
if [ -n "$LEAKS" ]; then
    echo "❌ SECURITY AUDIT FAILED: Hardcoded secret/key leak detected:"
    echo "$LEAKS"
    exit 1
fi

# 2. Hardcoded Localhost URL Audit
HARDCODED=$(grep -r -n 'http://localhost\|127\.0\.0\.1\|http://0\.0\.0\.0' Sources/ 2>/dev/null | grep -v 'Mock' | grep -v 'Preview' || true)
if [ -n "$HARDCODED" ]; then
    echo "⚠️ SECURITY WARNING: Hardcoded localhost URLs in production app code:"
    echo "$HARDCODED"
    exit 1
fi

# 3. Cryptographic Token Security (Double.random)
# Exclusions are non-crypto randomness: GlassParticles/LibraryService visual
# effects, and AudiobookphileAPI full-jitter exponential backoff (AWS
# recommendation) for HTTP retries — never used to generate secrets.
DOUBLE_RANDOM=$(grep -r -n -E 'Double\.random|Math\.random\(' Sources/ 2>/dev/null | grep -v 'GlassParticles' | grep -v 'LibraryService' | grep -v 'AudiobookphileAPI' || true)
if [ -n "$DOUBLE_RANDOM" ]; then
    echo "❌ SECURITY AUDIT FAILED: Insecure random number generator found:"
    echo "$DOUBLE_RANDOM"
    exit 1
fi

# 4. SPM Package Bounding Audit
UNPINNED=$(grep -n 'branch:' Package.swift 2>/dev/null || true)
if [ -n "$UNPINNED" ]; then
    echo "⚠️ PACKAGE AUDIT WARNING: Unpinned SPM branch dependency found in Package.swift:"
    echo "$UNPINNED"
    exit 1
fi

echo "✅ Mobile Security & Package Audit Passed Cleanly!"
