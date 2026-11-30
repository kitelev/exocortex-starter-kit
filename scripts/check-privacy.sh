#!/usr/bin/env bash
# Privacy scanner — grep staged or PR-diff files for private markers
# that should never land in the public starter-kit repo.
#
# The marker list is NOT kept in this public file: it comes from the
# PRIVACY_PATTERNS environment variable (an extended regular expression,
# alternatives separated by `|`). In CI it is supplied from a repository secret.
#
# - PRIVACY_PATTERNS unset or empty, PRIVACY_REQUIRE=1  -> fail (the gate must not
#   silently turn into a no-op where the secret is expected to be present).
# - PRIVACY_PATTERNS unset or empty otherwise            -> warn and pass (local
#   runs and pull requests from forks have no access to the secret).

set -uo pipefail

PATTERNS="${PRIVACY_PATTERNS:-}"
SELF='scripts/check-privacy.sh'

if [ -z "$PATTERNS" ]; then
  if [ "${PRIVACY_REQUIRE:-0}" = "1" ]; then
    echo "::error::Privacy scanner: PRIVACY_PATTERNS is not set, but it is required here. Configure the repository secret."
    exit 1
  fi
  echo "::warning::Privacy scanner skipped: PRIVACY_PATTERNS is not set (no marker list available in this context)."
  exit 0
fi

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  BASE="${GITHUB_BASE_REF:-main}"
  git fetch --no-tags --depth=1 origin "$BASE" 2>/dev/null || true
  FILES=$(git diff "origin/${BASE}...HEAD" --name-only --diff-filter=ACM 2>/dev/null || true)
else
  FILES=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)
fi

if [ -z "$FILES" ]; then
  exit 0
fi

EXIT=0
while IFS= read -r FILE; do
  [ -z "$FILE" ] && continue
  [ -f "$FILE" ] || continue
  [ "$FILE" = "$SELF" ] && continue
  HITS=$(grep -nE -e "$PATTERNS" "$FILE" 2>/dev/null || true)
  if [ -n "$HITS" ]; then
    echo "::error file=${FILE}::Private marker(s) found:"
    while IFS= read -r LINE; do
      LINE_NO="${LINE%%:*}"
      # Print the location only: echoing the matched line would publish the marker in the CI log.
      echo "::error file=${FILE},line=${LINE_NO}::private marker on this line"
    done <<< "$HITS"
    EXIT=1
  fi
done <<< "$FILES"

exit $EXIT
