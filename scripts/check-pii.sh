#!/usr/bin/env bash
# Blocks PII, local machine identifiers, and credentials from staged diffs and recent commits.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DIFF="$(git diff --cached)"
if [ -z "$DIFF" ]; then
  echo "pii-check: no staged changes"
else
  # Only inspect added lines, excluding file headers and known synthetic test constants.
  ADDED="$(printf '%s\n' "$DIFF" | grep '^+' | grep -v '^+++' || true)"
  # Assemble identifying tokens at runtime so this script never stores them literally.
  U="$(printf '%s' 'le' 'ar' 'amos')"
  N="$(printf '%s' 'Lea ' 'Ra' 'mos')"
  M="$(printf '%s' 'Leas-' 'Mac' 'Book')"
  H="$(printf '%s' '/Us' 'ers/[A-Za-z0-9._-]+')"
  PATTERN="${U}|${N}|${M}|${H}|[A-Za-z0-9._%+-]+@(gmail|icloud|yahoo|outlook|hotmail|proton|me)\.com|gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,}|xox[baprs]-|AKIA[0-9A-Z]{16}|discord\.com/api/webhooks/[0-9]{15,}/[A-Za-z0-9_-]{20,}"
  if printf '%s\n' "$ADDED" | grep -iE "$PATTERN" > /tmp/robalt-pii-hits; then
    echo "pii-check: BLOCKED — potential PII or credential in staged diff:" >&2
    cat /tmp/robalt-pii-hits >&2
    exit 1
  fi
  SNOWFLAKES="$(printf '%s\n' "$ADDED" | grep -oE '(^|[^0-9])[0-9]{17,20}([^0-9]|$)' || true)"
  if [ -n "$SNOWFLAKES" ] && ! printf '%s\n' "$SNOWFLAKES" | grep -qE '6364136223846793005|1442695040888963407'; then
    echo "pii-check: BLOCKED — long numeric ID in staged diff:" >&2
    printf '%s\n' "$SNOWFLAKES" >&2
    exit 1
  fi
fi

AUTHORS="$(git log -5 --format='%an <%ae>' 2>/dev/null || true)"
AUTH_PATTERN='@[A-Za-z0-9.-]+\.(local|com|org|net)'
if [ -n "${U:-}" ]; then AUTH_PATTERN="${U}|${N}|${AUTH_PATTERN}"; fi
if printf '%s\n' "$AUTHORS" | grep -iE "$AUTH_PATTERN" | grep -v 'users.noreply.github.com'; then
  echo "pii-check: BLOCKED — identifying commit author metadata" >&2
  exit 1
fi

echo "pii-check: clean"
