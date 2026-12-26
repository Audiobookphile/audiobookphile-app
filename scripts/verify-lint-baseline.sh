#!/bin/bash
# Lint-baseline guard.
#
# `.swiftlint.yml` carries an `excluded:` list for the `file_length` rule. It
# used to be a grandfather list of oversized files; every entry has now been
# split (the last one, AudioPlayerService, went into per-concern extensions),
# so the list must stay EMPTY of `Sources/` paths.
#
# Without this guard the list silently re-absorbs the next oversized file and
# the 700-line warning limit stops meaning anything. `swiftlint --strict`
# cannot catch that on its own: an excluded file is simply never linted.
#
# Exit 1 when a Sources/ path is back on the list, with the offending lines.
set -euo pipefail

CONFIG="${1:-.swiftlint.yml}"

if [ ! -f "$CONFIG" ]; then
  echo "❌ lint-baseline: $CONFIG not found"
  exit 1
fi

# Read the `excluded:` block (top-level list items under it, up to the next
# top-level key) and pick out any Sources/ path.
OFFENDERS="$(awk '
  /^excluded:/            { inblock = 1; next }
  inblock && /^[^[:space:]#-]/ { inblock = 0 }
  inblock && /^[[:space:]]*-[[:space:]]*Sources\// { print }
' "$CONFIG")"

if [ -n "$OFFENDERS" ]; then
  echo "❌ lint-baseline: file_length exclusion list has Sources/ entries again:"
  printf '%s\n' "$OFFENDERS"
  echo ""
  echo "Split the file instead (see AudioPlayerService+*.swift), or remove the"
  echo "entry. A grandfathered file is invisible to swiftlint --strict."
  exit 1
fi

echo "✅ lint-baseline: no Sources/ files are excluded from the file_length rule"
