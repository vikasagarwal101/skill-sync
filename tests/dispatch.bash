#!/usr/bin/env bash
# Regression test for the dispatch of `skill-sync sync`.
# Runs the entry point against a throwaway HOME; touches nothing real.
# Usage: bash tests/dispatch.bash
set -euo pipefail

ENTRY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skill-sync"
H="$(mktemp -d)"
trap 'rm -rf "$H"' EXIT

mkdir -p "$H/.agents/skills/demo" "$H/.claude/skills/demo"
echo 'v1' > "$H/.agents/skills/demo/SKILL.md"

drift() { echo 'local edit' > "$H/.claude/skills/demo/SKILL.md"; }
target() { cat "$H/.claude/skills/demo/SKILL.md"; }
run() { HOME="$H" bash "$ENTRY" "$@" 2>&1; }

# The tool writes its own manifest (header included), tracking demo → claude.
run init >/dev/null

fail() { echo "FAIL: $1"; exit 1; }

# A failed or mis-yped named sync must not fall through to a global sync.
drift
out="$(run sync --help)" || fail "'sync --help' exited non-zero: $out"
grep -q '^Commands:' <<<"$out" || fail "'sync --help' did not print help: $out"
[ "$(target)" = 'local edit' ] || fail "'sync --help' ran a global sync"

drift
if out="$(run sync no-such-skill)"; then fail "'sync no-such-skill' exited 0"; fi
grep -q 'not in manifest' <<<"$out" || fail "wrong message: $out"
[ "$(target)" = 'local edit' ] || fail "'sync no-such-skill' ran a global sync"

# Bare `skill-sync` prints help; it never syncs.
drift
out="$(run)" || fail "bare 'skill-sync' exited non-zero: $out"
grep -q '^Commands:' <<<"$out" || fail "bare 'skill-sync' did not print help: $out"
[ "$(target)" = 'local edit' ] || fail "bare 'skill-sync' ran a sync"

# The intended paths still sync.
drift
run sync demo >/dev/null || fail "'sync demo' failed"
[ "$(target)" = 'v1' ] || fail "'sync demo' did not deploy"

drift
run sync >/dev/null || fail "'sync' failed"
[ "$(target)" = 'v1' ] || fail "'sync' did not deploy"

echo "PASS: dispatch ($ENTRY)"
