#!/usr/bin/env bash
set -euo pipefail

# skill-sync installer
# Usage: ./install.sh [options]
#   --with-rules <agents>  Register rules (non-interactive). Agents: opencode,claude,codex,all
#   --no-rules             Skip agent rule registration (CLI only)
#   --uninstall            Remove everything (prompts for rule removal)
#   (no flags)             Interactive: prompt for each detected agent

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${SKILLSYNC_BIN_DIR:-$HOME/.local/bin}"
CONFIG_DIR="${SKILLSYNC_CONFIG_DIR:-$HOME/.config/skill-sync}"

# Agent paths
OPENCODE_CONFIG="$HOME/.config/opencode/opencode.json"
OPENCODE_RULES_DIR="$HOME/.config/opencode/rules"
CLAUDE_DIR="$HOME/.claude"
CLAUDE_RULES_DIR="$CLAUDE_DIR/rules"
CLAUDE_MD="$CLAUDE_DIR/CLAUDE.md"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
CODEX_AGENTS_MD="$CODEX_HOME/AGENTS.md"

# Codex AGENTS.md section markers
CODEX_SECTION_START="<!-- SKILL_SYNC_START -->"
CODEX_SECTION_END="<!-- SKILL_SYNC_END -->"

# Defaults
UNINSTALL=false
RULES_MODE="prompt"
RULES_AGENTS=""

# Parse args
while [[ $# -gt 0 ]]; do
    case "$1" in
        --uninstall)  UNINSTALL=true; shift ;;
        --with-rules) RULES_MODE="with"; RULES_AGENTS="${2:-all}"; shift 2 ;;
        --no-rules)   RULES_MODE="without"; shift ;;
        *) shift ;;
    esac
done

info() { echo "  $*"; }

prompt_yesno() {
    local question="$1" default="${2:-y}"
    local hint
    [ "$default" = "y" ] && hint="[Y/n]" || hint="[y/N]"
    printf "%s %s " "$question" "$hint" >&2
    read -r answer </dev/tty 2>/dev/null || answer="$default"
    answer="${answer:-$default}"
    [[ "$answer" =~ ^[Yy] ]] && return 0 || return 1
}

# ── Agent detection ──

agent_exists() {
    case "$1" in
        opencode) [ -d "$HOME/.config/opencode" ] ;;
        claude)   [ -d "$CLAUDE_DIR" ] ;;
        codex)    [ -d "$CODEX_HOME" ] ;;
    esac
}

list_agents() {
    local found=()
    agent_exists opencode && found+=("opencode")
    agent_exists claude && found+=("claude")
    agent_exists codex && found+=("codex")
    echo "${found[*]:-}"
}

agent_wants() {
    # Check if agent is in the selected list
    local agent="$1"
    [[ "$RULES_AGENTS" == *"all"* ]] && return 0
    [[ "$RULES_AGENTS" == *"$agent"* ]] && return 0
    return 1
}

# ── OpenCode registration ──

register_opencode() {
    mkdir -p "$OPENCODE_RULES_DIR"

    # Rule file
    if [ -f "$OPENCODE_RULES_DIR/skill-sync.md" ]; then
        if ! diff -q "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md" >/dev/null 2>&1; then
            cp "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md"
            info "✅ Updated opencode rule file"
        else
            info "   Rule file already current"
        fi
    else
        cp "$SCRIPT_DIR/rules/skill-sync.md" "$OPENCODE_RULES_DIR/skill-sync.md"
        info "✅ Installed opencode rule → $OPENCODE_RULES_DIR/skill-sync.md"
    fi

    # Add to opencode.json instructions array
    if [ -f "$OPENCODE_CONFIG" ]; then
        if ! grep -q 'skill-sync.md' "$OPENCODE_CONFIG"; then
            sed -i '/]/i\    "~/.config/opencode/rules/skill-sync.md"' "$OPENCODE_CONFIG" 2>/dev/null || true
            info "✅ Added to opencode.json instructions"
        else
            info "   Already in opencode.json"
        fi
    fi
}

unregister_opencode() {
    rm -f "$OPENCODE_RULES_DIR/skill-sync.md" && info "Removed opencode rule"
    if [ -f "$OPENCODE_CONFIG" ]; then
        local tmp; tmp=$(mktemp)
        grep -v 'skill-sync.md' "$OPENCODE_CONFIG" > "$tmp" || true
        cp "$tmp" "$OPENCODE_CONFIG" && rm "$tmp"
        info "Removed from opencode.json"
    fi
}

# ── Claude Code registration ──

register_claude() {
    mkdir -p "$CLAUDE_RULES_DIR"

    # Rule file (same detailed file as opencode)
    if [ -f "$CLAUDE_RULES_DIR/skill-sync.md" ]; then
        if ! diff -q "$SCRIPT_DIR/rules/skill-sync.md" "$CLAUDE_RULES_DIR/skill-sync.md" >/dev/null 2>&1; then
            cp "$SCRIPT_DIR/rules/skill-sync.md" "$CLAUDE_RULES_DIR/skill-sync.md"
            info "✅ Updated claude rule file"
        else
            info "   Rule file already current"
        fi
    else
        cp "$SCRIPT_DIR/rules/skill-sync.md" "$CLAUDE_RULES_DIR/skill-sync.md"
        info "✅ Installed claude rule → $CLAUDE_RULES_DIR/skill-sync.md"
    fi

    # Add @rules/skill-sync.md import to CLAUDE.md
    if [ -f "$CLAUDE_MD" ]; then
        if ! grep -q '@rules/skill-sync.md' "$CLAUDE_MD"; then
            # Add after the last @rules/ import line
            local last_import_line
            last_import_line=$(grep -n '@rules/' "$CLAUDE_MD" | tail -1 | cut -d: -f1)
            if [ -n "$last_import_line" ]; then
                sed -i "${last_import_line}a\\@rules/skill-sync.md" "$CLAUDE_MD"
            else
                # No existing imports — add a section
                echo "" >> "$CLAUDE_MD"
                echo "## Skill Management" >> "$CLAUDE_MD"
                echo "@rules/skill-sync.md" >> "$CLAUDE_MD"
            fi
            info "✅ Added @rules/skill-sync.md to CLAUDE.md"
        else
            info "   Already in CLAUDE.md"
        fi
    else
        # Create CLAUDE.md with the import
        cat > "$CLAUDE_MD" << 'EOF'
# Claude Code Instructions

## Skill Management

@rules/skill-sync.md
EOF
        info "✅ Created CLAUDE.md with skill-sync rule"
    fi
}

unregister_claude() {
    rm -f "$CLAUDE_RULES_DIR/skill-sync.md" && info "Removed claude rule file"
    if [ -f "$CLAUDE_MD" ]; then
        local tmp; tmp=$(mktemp)
        grep -v '@rules/skill-sync.md' "$CLAUDE_MD" > "$tmp" || true
        cp "$tmp" "$CLAUDE_MD" && rm "$tmp"
        info "Removed from CLAUDE.md"
    fi
}

# ── Codex registration ──

register_codex() {
    mkdir -p "$CODEX_HOME"

    # Build the section content
    local section
    section=$(cat << 'EOF'
<!-- SKILL_SYNC_START -->

## Skill Management — `skill-sync`

**Use `skill-sync` for all skill deployment and syncing.** Do not `cp -r` skills between directories manually — `skill-sync` tracks what syncs where via a manifest and prevents drift.

The CLI is self-documenting — run `skill-sync help` for the full command reference.

**Rules:** Always create skills in `~/.agents/skills/` (shared) first. Codex scans this directory natively. Use `skill-sync add --to claude` to also deploy to Claude Code. Run `skill-sync sync` after editing any skill.

**Quick reference:**
```bash
skill-sync                    # sync all tracked skills
skill-sync add <name>         # deploy skill to claude + track
skill-sync create <name>      # scaffold new skill
skill-sync search <query>     # find skills by keyword
skill-sync doctor             # full health check
```
<!-- SKILL_SYNC_END -->
EOF
)

    if [ -f "$CODEX_AGENTS_MD" ] && grep -q "$CODEX_SECTION_START" "$CODEX_AGENTS_MD"; then
        # Update existing section
        local tmp; tmp=$(mktemp)
        awk -v start="$CODEX_SECTION_START" -v end="$CODEX_SECTION_END" -v section="$section" '
            $0 ~ start { print section; in_section=1; next }
            in_section && $0 ~ end { in_section=0; next }
            !in_section
        ' "$CODEX_AGENTS_MD" > "$tmp"
        cp "$tmp" "$CODEX_AGENTS_MD" && rm "$tmp"
        info "✅ Updated codex AGENTS.md section"
    else
        # Append new section
        echo "" >> "$CODEX_AGENTS_MD"
        echo "$section" >> "$CODEX_AGENTS_MD"
        info "✅ Added section to ~/.codex/AGENTS.md"
    fi
}

unregister_codex() {
    if [ -f "$CODEX_AGENTS_MD" ] && grep -q "$CODEX_SECTION_START" "$CODEX_AGENTS_MD"; then
        local tmp; tmp=$(mktemp)
        awk -v start="$CODEX_SECTION_START" -v end="$CODEX_SECTION_END" '
            $0 ~ start { skip=1; next }
            skip && $0 ~ end { skip=0; next }
            !skip
        ' "$CODEX_AGENTS_MD" > "$tmp"
        cp "$tmp" "$CODEX_AGENTS_MD" && rm "$tmp"
        info "Removed section from ~/.codex/AGENTS.md"
    fi
}

# ── Generic register/unregister dispatchers ──

do_register() {
    local agent="$1"
    case "$agent" in
        opencode) register_opencode ;;
        claude)   register_claude ;;
        codex)    register_codex ;;
    esac
}

do_unregister() {
    local agent="$1"
    case "$agent" in
        opencode) unregister_opencode ;;
        claude)   unregister_claude ;;
        codex)    unregister_codex ;;
    esac
}

# ── Uninstall ──

do_uninstall() {
    echo "Uninstalling skill-sync..."
    echo ""

    rm -f "$BIN_DIR/skill-sync" && info "Removed CLI from $BIN_DIR/"
    rm -rf "$CONFIG_DIR" && info "Removed config from $CONFIG_DIR/"

    # Check each agent for existing registrations
    echo ""
    echo "Checking agent registrations..."
    for agent in opencode claude codex; do
        if agent_exists "$agent"; then
            case "$agent" in
                opencode) [ -f "$OPENCODE_RULES_DIR/skill-sync.md" ] || continue ;;
                claude)   [ -f "$CLAUDE_RULES_DIR/skill-sync.md" ] || continue ;;
                codex)    grep -q "$CODEX_SECTION_START" "$CODEX_AGENTS_MD" 2>/dev/null || continue ;;
            esac

            if [ "$RULES_MODE" = "with" ] || { [ "$RULES_MODE" = "prompt" ] && prompt_yesno "Remove $agent registration?" "y"; }; then
                do_unregister "$agent"
            else
                info "Kept $agent registration"
            fi
        fi
    done

    echo ""
    echo "Uninstalled. Skill directories are untouched."
    exit 0
}

# ── Install ──

do_install() {
    echo "Installing skill-sync..."
    echo ""

    # 1. CLI (always)
    mkdir -p "$BIN_DIR"
    cp "$SCRIPT_DIR/skill-sync" "$BIN_DIR/skill-sync"
    chmod +x "$BIN_DIR/skill-sync"
    info "✅ CLI installed → $BIN_DIR/skill-sync"

    # 2. Config dir (always)
    mkdir -p "$CONFIG_DIR"
    info "✅ Config dir → $CONFIG_DIR/"

    # 3. Agent rule registration
    local found
    found=$(list_agents)

    if [ -z "$found" ]; then
        echo ""
        info "No AI agents detected — CLI installed without rule registration"
    elif [ "$RULES_MODE" = "without" ]; then
        echo ""
        info "⏭️  Skipped agent rule registration (--no-rules)"
        info "   Register later with: ./install.sh --with-rules all"
    else
        echo ""
        echo "Detected agents: ${found// /, }"
        echo ""

        for agent in $found; do
            local should_register=false

            if [ "$RULES_MODE" = "with" ]; then
                agent_wants "$agent" && should_register=true
            elif [ "$RULES_MODE" = "prompt" ]; then
                local desc=""
                case "$agent" in
                    opencode) desc="rule file + opencode.json" ;;
                    claude)   desc="rule file + CLAUDE.md import" ;;
                    codex)    desc="AGENTS.md section" ;;
                esac
                if prompt_yesno "  Register with $agent ($desc)?" "y"; then
                    should_register=true
                fi
            fi

            if $should_register; then
                do_register "$agent"
            else
                info "  ⏭️  Skipped $agent"
            fi
        done
    fi

    echo ""
    info "💡 Run 'skill-sync help' anytime for full command reference"

    # 4. Generate manifest
    echo ""
    "$BIN_DIR/skill-sync" init 2>/dev/null || true

    echo ""
    echo "Installation complete!"
    echo "Verify with: skill-sync doctor"
}

# ── Main ──

$UNINSTALL && do_uninstall
do_install
