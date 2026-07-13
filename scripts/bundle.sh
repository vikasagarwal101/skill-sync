#!/usr/bin/env bash
set -euo pipefail

# bundle.sh — generate bin/skill-sync.sh from lib/ modules + dispatch
# Called by npm prepublishOnly/prepack hooks

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$SCRIPT_DIR/bin/skill-sync.sh"

mkdir -p "$SCRIPT_DIR/bin"

{
    echo '#!/usr/bin/env bash'
    echo 'set -euo pipefail'
    echo ''
    echo '# skill-sync (bundled by scripts/bundle.sh)'
    echo '# Source: https://github.com/vikasagarwal101/skill-sync'
    echo ''
    for lib in core sync authoring inspect health targets; do
        cat "$SCRIPT_DIR/lib/$lib.sh" 2>/dev/null || { echo "ERROR: lib/$lib.sh not found" >&2; exit 1; }
        echo ''
    done
    # Dispatch (everything from Main dispatch onward)
    awk '/^# ── Main dispatch/{p=1} p' "$SCRIPT_DIR/skill-sync"
} > "$OUT"

chmod +x "$OUT"
echo "Bundled: $OUT ($(wc -l < "$OUT") lines)"
