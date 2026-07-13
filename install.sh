#!/usr/bin/env bash
set -euo pipefail

# skill-sync installer
# Usage: ./install.sh [--uninstall]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${SKILLSYNC_BIN_DIR:-$HOME/.local/bin}"
CONFIG_DIR="${SKILLSYNC_CONFIG_DIR:-$HOME/.config/skill-sync}"
OPENCODE_RULES_DIR="$HOME/.config/opencode/rules"
OPENCODE_CONFIG="$HOME/.config/opencode/opencode.json"
AGENTS_MD="$HOME/AGENTS.md"

UNINSTALL=false
[[ "${1:-}" == "--uninstall" ]] && UNINSTALL=true

err() { echo "❌ $*" >&2; exit 1; }
info() { echo "  $*"; }

uninstall() {
    echo "Uninstalling skill-sync..."

    rm -f "$BIN_DIR/skill-sync" && info "Removed CLI from $BIN_DIR/"
    rm -rf "$CONFIG_DIR" && info "Removed config from $CONFIG_DIR/"
    rm -f "$OPENCODE_RULES_DIR/skill-sync.md" && info "Removed opencode rule"

    # Remove from opencode.json instructions
    if [ -f "$OPENCODE_CONFIG" ]; then
        local tmp; tmp=$(mktemp)
        grep -v 'skill-sync.md' "$OPENCODE_CONFIG" > "$tmp" || true
        # Fix trailing comma if we removed the last entry
        sed -i '/"" *$/,/"/{/skill-sync/d}' "$tmp" 2>/dev/null || true
        cp "$tmp" "$OPENCODE_CONFIG" && rm "$tmp"
        info "Removed from opencode.json"
    fi

    # Remove AGENTS.md section
    if [ -f "$AGENTS_MD" ] && grep -q '# Skill Management' "$AGENTS_MD"; then
        local tmp; tmp=$(mktemp)
        awk '/^# Skill Management$/{skip=1} skip && /^---$/{skip=0; next} !skip' "$AGENTS_MD" > "$tmp"
        # Also remove the table entry
        grep -v 'skill-sync.md' "$tmp" > "$tmp.2" || true
        cp "$tmp.2" "$AGENTS_MD" && rm "$tmp" "$tmp.2"
        info "Removed section from AGENTS.md"
    fi

    echo ""
    echo "Uninstalled. Skill directories are untouched."
    exit 0
}

$UNINSTALL && uninstall

# ── Install ──

echo "Installing skill-sync..."
echo ""

# 1. Install CLI
mkdir -p "$BIN_DIR"
cp "$SCRIPT_DIR/skill-sync" "$BIN_DIR/skill-sync"
chmod +x "$BIN_DIR/skill-sync"
info "✅ CLI installed → $BIN_DIR/skill-sync"

# 2. Config directory
mkdir -p "$CONFIG_DIR"
info "✅ Config dir → $CONFIG_DIR/"

# 3. Register with opencode (if present)
if [ -d "$HOME/.config/opencode" ]; then
    # Rule file
    mkdir -p "$OPENCODE_RULES_DIR"
    cp "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md"
    info "✅ Opencode rule → $OPENCODE_RULES_DIR/skill-sync.md"

    # Add to opencode.json instructions
    if [ -f "$OPENCODE_CONFIG" ]; then
        if ! grep -q 'skill-sync.md' "$OPENCODE_CONFIG"; then
            # Add before the closing bracket of the instructions array
            sed -i 's|\("~/.config/opencode/rules/[^"]*"\)\(\s*\)\]$|\1,\n    "~/.config/opencode/rules/skill-sync.md"\n  ]|' "$OPENCODE_CONFIG" 2>/dev/null || {
                # Fallback: simple append before ]
                sed -i '/]/i\    "~/.config/opencode/rules/skill-sync.md"' "$OPENCODE_CONFIG" 2>/dev/null || true
            }
            info "✅ Added to opencode.json instructions"
        else
            info "   Already in opencode.json"
        fi
    fi
else
    info "⏭️  Opencode not found — skipping rule registration"
fi

# 4. Register in AGENTS.md (if exists)
if [ -f "$AGENTS_MD" ]; then
    if ! grep -q '# Skill Management' "$AGENTS_MD"; then
        # Add table entry after the last table row
        sed -i '/^|.*\.md.*|.*|$/a | `skill-sync.md` | `skill-sync` — manage skills across agent directories |' "$AGENTS_MD" 2>/dev/null || true

        # Add section after the System Updates section
        cat >> "$AGENTS_MD" << 'SECTION'

---

# Skill Management

**Use `skill-sync` for all skill deployment and syncing.** Do not `cp -r` skills between directories manually — `skill-sync` tracks what syncs where via a manifest and prevents drift.

```bash
skill-sync                    # sync all tracked skills
skill-sync add <name>         # deploy a skill to claude
skill-sync create <name>      # scaffold new skill with frontmatter
skill-sync remove <name>      # remove from targets (--purge for full delete)
skill-sync status             # show sync state
skill-sync doctor             # full health check
skill-sync list --all         # every skill from every location
```

**Rules:** Always create skills in `~/.agents/skills/` (shared) or `~/.config/opencode/skills/` (opencode-only) first. Use `skill-sync add` to deploy copies. Run `skill-sync sync` after editing. See `~/.config/opencode/rules/skill-sync.md` for the full guide.
SECTION
        info "✅ Added section to AGENTS.md"
    else
        info "   Already in AGENTS.md"
    fi
else
    info "⏭️  No AGENTS.md found — skipping"
fi

# 5. Generate manifest
echo ""
"$BIN_DIR/skill-sync" init 2>/dev/null || true

echo ""
echo "Installation complete!"
echo ""
echo "Verify with: skill-sync doctor"
