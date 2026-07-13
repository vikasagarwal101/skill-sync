#!/usr/bin/env bash
set -euo pipefail

# skill-sync installer
# Usage: ./install.sh [options]
#   --with-rules    Also register agent rules (non-interactive)
#   --no-rules      Skip agent rule registration (non-interactive)
#   --uninstall     Remove everything
#   (no flags)      Prompt for rule registration

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${SKILLSYNC_BIN_DIR:-$HOME/.local/bin}"
CONFIG_DIR="${SKILLSYNC_CONFIG_DIR:-$HOME/.config/skill-sync}"
OPENCODE_RULES_DIR="$HOME/.config/opencode/rules"
OPENCODE_CONFIG="$HOME/.config/opencode/opencode.json"
AGENTS_MD="$HOME/AGENTS.md"

# Defaults
UNINSTALL=false
RULES_MODE="prompt"  # prompt | with | without

# Parse args
for arg in "$@"; do
    case "$arg" in
        --uninstall)   UNINSTALL=true ;;
        --with-rules)  RULES_MODE="with" ;;
        --no-rules)    RULES_MODE="without" ;;
    esac
done

err() { echo "❌ $*" >&2; exit 1; }
info() { echo "  $*"; }

# ── Prompt helper ──

prompt_yesno() {
    local question="$1" default="${2:-y}"
    local hint
    [ "$default" = "y" ] && hint="[Y/n]" || hint="[y/N]"
    printf "%s %s " "$question" "$hint" >&2
    read -r answer </dev/tty 2>/dev/null || answer="$default"
    answer="${answer:-$default}"
    [[ "$answer" =~ ^[Yy] ]] && return 0 || return 1
}

# ── Rule registration ──

register_rules() {
    local updated=0

    # 1. Rule file
    if [ -d "$HOME/.config/opencode" ]; then
        mkdir -p "$OPENCODE_RULES_DIR"

        if [ -f "$OPENCODE_RULES_DIR/skill-sync.md" ]; then
            # Compare with repo version
            if ! diff -q "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md" >/dev/null 2>&1; then
                cp "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md"
                info "✅ Updated opencode rule file"
                updated=1
            else
                info "   Rule file already current"
            fi
        else
            cp "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md"
            info "✅ Installed opencode rule → $OPENCODE_RULES_DIR/skill-sync.md"
            updated=1
        fi

        # 2. Add to opencode.json
        if [ -f "$OPENCODE_CONFIG" ]; then
            if ! grep -q 'skill-sync.md' "$OPENCODE_CONFIG"; then
                sed -i '/]/i\    "~/.config/opencode/rules/skill-sync.md"' "$OPENCODE_CONFIG" 2>/dev/null || true
                info "✅ Added to opencode.json instructions"
                updated=1
            else
                info "   Already in opencode.json"
            fi
        fi
    else
        info "⏭️  Opencode not found — skipping rule registration"
    fi

    # 3. AGENTS.md section
    if [ -f "$AGENTS_MD" ]; then
        if ! grep -q '# Skill Management' "$AGENTS_MD"; then
            # Add table entry
            sed -i '/^|.*\.md.*|.*|$/a | `skill-sync.md` | `skill-sync` — manage skills across agent directories |' "$AGENTS_MD" 2>/dev/null || true

            # Add section
            cat >> "$AGENTS_MD" << 'SECTION'

---

# Skill Management

**Use `skill-sync` for all skill deployment and syncing.** Do not `cp -r` skills between directories manually — `skill-sync` tracks what syncs where via a manifest and prevents drift.

The CLI is self-documenting — run `skill-sync help` for the full command reference.

**Rules:** Always create skills in `~/.agents/skills/` (shared) or `~/.config/opencode/skills/` (opencode-only) first. Use `skill-sync add` to deploy copies. Run `skill-sync sync` after editing. See `~/.config/opencode/rules/skill-sync.md` for the full guide.
SECTION
            info "✅ Added section to AGENTS.md"
            updated=1
        else
            # Section exists — offer to refresh the rule file reference
            info "   Already in AGENTS.md (section is minimal — full docs via 'skill-sync help')"
        fi
    else
        info "⏭️  No AGENTS.md found — skipping"
    fi

    return $updated
}

# ── Uninstall ──

uninstall() {
    echo "Uninstalling skill-sync..."

    rm -f "$BIN_DIR/skill-sync" && info "Removed CLI from $BIN_DIR/"
    rm -rf "$CONFIG_DIR" && info "Removed config from $CONFIG_DIR/"

    # Ask about rules
    if [ -f "$OPENCODE_RULES_DIR/skill-sync.md" ] || grep -q 'skill-sync' "$AGENTS_MD" 2>/dev/null; then
        if [ "$RULES_MODE" = "with" ] || { [ "$RULES_MODE" = "prompt" ] && prompt_yesno "Also remove agent rule registrations?" "y"; }; then
            rm -f "$OPENCODE_RULES_DIR/skill-sync.md" && info "Removed opencode rule"

            if [ -f "$OPENCODE_CONFIG" ]; then
                local tmp; tmp=$(mktemp)
                grep -v 'skill-sync.md' "$OPENCODE_CONFIG" > "$tmp" || true
                cp "$tmp" "$OPENCODE_CONFIG" && rm "$tmp"
                info "Removed from opencode.json"
            fi

            if [ -f "$AGENTS_MD" ] && grep -q '# Skill Management' "$AGENTS_MD"; then
                local tmp; tmp=$(mktemp)
                awk '/^# Skill Management$/{skip=1} skip && /^---$/{skip=0; next} !skip' "$AGENTS_MD" > "$tmp"
                grep -v 'skill-sync.md' "$tmp" > "$tmp.2" || true
                cp "$tmp.2" "$AGENTS_MD" && rm "$tmp" "$tmp.2"
                info "Removed section from AGENTS.md"
            fi
        else
            info "Kept agent rule registrations"
        fi
    fi

    echo ""
    echo "Uninstalled. Skill directories are untouched."
    exit 0
}

$UNINSTALL && uninstall

# ── Install ──

echo "Installing skill-sync..."
echo ""

# 1. Install CLI (always)
mkdir -p "$BIN_DIR"
cp "$SCRIPT_DIR/skill-sync" "$BIN_DIR/skill-sync"
chmod +x "$BIN_DIR/skill-sync"
info "✅ CLI installed → $BIN_DIR/skill-sync"

# 2. Config directory (always)
mkdir -p "$CONFIG_DIR"
info "✅ Config dir → $CONFIG_DIR/"

# 3. Agent rule registration (prompt or flag)
if [ "$RULES_MODE" = "prompt" ]; then
    echo ""
    if prompt_yesno "Register skill-sync with agent rules? (opencode rule + AGENTS.md)" "y"; then
        RULES_MODE="with"
    else
        RULES_MODE="without"
    fi
fi

echo ""
if [ "$RULES_MODE" = "with" ]; then
    register_rules
    echo ""
    info "💡 Run 'skill-sync help' anytime for full command reference"
else
    info "⏭️  Skipped agent rule registration"
    info "   The CLI is self-documenting — run 'skill-sync help'"
    info "   You can register later with: ./install.sh --with-rules"
fi

# 4. Generate manifest
echo ""
"$BIN_DIR/skill-sync" init 2>/dev/null || true

echo ""
echo "Installation complete!"
echo "Verify with: skill-sync doctor"
