# skill-sync

Manage AI agent skills across multiple directories. Auto-discovers skill locations, maintains a manifest, and provides create/validate/deploy/doctor commands.

## The problem

Different AI coding agents look for skills in different directories:

| Agent | Scans |
|-------|-------|
| OpenCode | `~/.agents/skills/`, `~/.config/opencode/skills/`, `~/.claude/skills/` |
| Codex | `~/.agents/skills/`, `~/.codex/skills/` |
| Claude Code | `~/.claude/skills/` only |

No single directory is scanned by all three. Skills end up duplicated across locations, versions drift, and symlinks don't work reliably (Claude Code's skill discovery breaks on symlinks).

## The solution

`skill-sync` treats `~/.agents/skills/` as the canonical source and syncs real copies to agents that need them (currently Claude Code). A manifest tracks what syncs where.

## Quick start

```bash
./install.sh
skill-sync doctor    # verify health
```

## Commands

```
sync [name]              Sync all manifest skills, or just one
add <name> [--to T]      Deploy a skill to a target (default: claude)
remove <name> [--from T]  Remove from target(s) — use --purge to also delete source
create <name> [--scope S]  Scaffold new skill with valid frontmatter
info <name>              Show source, sync state, health
status                   Show sync state for all tracked skills
list [--all]             List synced skills, or --all for every skill
validate [name]          Check frontmatter + naming
doctor                   Full health check across all locations
init                     Rebuild manifest from current state
help                     Show usage
```

## Configuration

All paths are configurable via environment variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `SKILLSYNC_BIN_DIR` | `~/.local/bin` | Where the CLI is installed |
| `SKILLSYNC_CONFIG_DIR` | `~/.config/skill-sync` | Manifest and config storage |
| `SKILLSYNC_AGENTS_DIR` | `~/.agents/skills` | Shared canonical source |
| `SKILLSYNC_OPENCODE_DIR` | `~/.config/opencode/skills` | OpenCode-only source |
| `SKILLSYNC_CODEX_DIR` | `~/.codex/skills` | Codex-curated source |
| `SKILLSYNC_CLAUDE_DIR` | `~/.claude/skills` | Claude Code sync target |

## Architecture

```
Canonical sources (where skills live)
  ~/.agents/skills/          ← shared (scanned by OpenCode + Codex)
  ~/.config/opencode/skills/ ← opencode-only
  ~/.codex/skills/           ← codex-curated

Sync targets (real copies, pushed from sources)
  ~/.claude/skills/          ← Claude Code (can't follow symlinks)

Manifest
  ~/.config/skill-sync/manifest
```

## Install

```bash
git clone <repo-url> ~/dev/skill-sync
cd ~/dev/skill-sync
./install.sh
```

The installer:
1. Copies the CLI to `~/.local/bin/`
2. Registers the opencode rule file
3. Adds to `AGENTS.md` and `opencode.json`
4. Generates the manifest from current skill state

## Uninstall

```bash
~/dev/skill-sync/install.sh --uninstall
```

Removes the CLI, config, and agent registrations. Skill directories are untouched.

## Requirements

- Bash 4.0+ (associative arrays)
- `awk`, `find`, `md5sum`, `du`
- Linux or macOS
