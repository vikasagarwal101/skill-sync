#!/usr/bin/env bash
# Regression test for symlink-mode targets (`skill-sync target add <label> <path> --symlink`).
# Runs the entry point against a throwaway HOME; touches nothing real.
# Usage: bash tests/targets.bash
set -euo pipefail

ENTRY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skill-sync"
H="$(mktemp -d)"
trap 'rm -rf "$H"' EXIT

mkdir -p "$H/.agents/skills/demo"
echo 'v1' > "$H/.agents/skills/demo/SKILL.md"
LINK="$H/linked-skills"                      # symlink-mode target
COPY="$H/.claude/skills/demo/SKILL.md"       # default copy-mode target

fail() { echo "FAIL: $1"; exit 1; }
run() { HOME="$H" bash "$ENTRY" "$@" 2>&1; }

run add demo >/dev/null                      # demo → claude (copy mode)
run target add linked "$LINK" --symlink >/dev/null
run add demo --to linked >/dev/null           # adds a target without dropping claude

[ -L "$LINK/demo" ] || fail "linked/demo is not a symlink"
[ "$(readlink -f "$LINK/demo")" = "$(readlink -f "$H/.agents/skills/demo")" ] || fail "symlink does not point at the source"
[ -f "$COPY" ] && [ ! -L "$(dirname "$COPY")" ] || fail "claude/demo must stay a real copy"
grep -q '^demo .*| claude,linked$' "$H/.config/skill-sync/manifest" || fail "add --to dropped the existing target"

# Only the drifted copy is repaired; the symlink stays a symlink.
echo 'local edit' > "$COPY"
run sync demo >/dev/null || fail "'sync demo' failed"
[ "$(cat "$COPY")" = 'v1' ] || fail "copy target was not repaired"
[ -L "$LINK/demo" ] || fail "sync replaced the symlink with a copy"

out="$(run info demo)"
grep -q 'in sync (symlink)' <<<"$out" || fail "info does not report the symlink target: $out"
grep -q 'in sync (copy)' <<<"$out" || fail "info does not report the copy target: $out"
[ "$(run status | grep -c '🔄')" = 0 ] || fail "status still reports drift"

echo "PASS: targets ($ENTRY)"
