## Skill Management — `skill-sync`

The controlled entrypoint for managing AI agent skills across all locations on this machine. Use it instead of manually copying skills between directories.

### Where it lives

- CLI: `~/.local/bin/skill-sync`
- Manifest: `~/.config/skill-sync/manifest`
- Config: `~/.config/skill-sync/config` (auto-generated, editable)

### Canonical sources (where skills live)

| Label | Path | Scanned by |
|-------|------|-----------|
| `agents` | `~/.agents/skills/` | OpenCode, Codex |
| `opencode` | `~/.config/opencode/skills/` | OpenCode only |
| `codex` | `~/.codex/skills/` | Codex only |

### Sync targets (real copies, not symlinks)

| Label | Path | Why |
|-------|------|-----|
| `claude` | `~/.claude/skills/` | Claude Code doesn't scan `.agents/` and breaks on symlinks |

Add custom targets with `skill-sync target add <label> <path>`; add `--symlink` for a harness that follows symlinks.

### Quick reference

```bash
# Core sync
skill-sync                    # print help (a bare skill-sync never syncs)
skill-sync sync               # sync all tracked skills
skill-sync sync <name>        # sync one skill
skill-sync add <name>         # deploy skill to claude + track
skill-sync remove <name>      # remove from targets (--purge to delete source)
skill-sync --dry-run sync     # preview what would change

# Authoring
skill-sync create <name>      # scaffold new skill (default: agents scope)
skill-sync edit <name>        # open SKILL.md in $EDITOR
skill-sync rename <old> <new> # rename across all locations

# Inspection
skill-sync info <name>        # show source, sync state, health
skill-sync status             # sync state across all skills
skill-sync list --all         # every skill from every location
skill-sync search <query>     # find skills by keyword
skill-sync diff <name>        # show diff between source and target

# Health
skill-sync validate           # check frontmatter health
skill-sync doctor             # full system health check

# Target management
skill-sync target list        # show all sources and targets
skill-sync target add X /path [--symlink] # add a new sync target
skill-sync target remove X    # remove a target

# Maintenance
skill-sync init               # rebuild manifest from current state
skill-sync pull <name>        # reverse sync: pull target edits back to source
```

### Golden rules for agents

1. **Always create skills in a canonical source first** (`~/.agents/skills/` for shared, `~/.config/opencode/skills/` for opencode-only), never directly in `~/.claude/skills/`.
2. **Use `skill-sync add` to deploy** — never `cp -r` manually, as it bypasses manifest tracking.
3. **Run `skill-sync sync` after editing** any skill that has copies in `.claude/`.
4. **Use `skill-sync edit <name>`** to open the canonical SKILL.md — it reminds you to sync after.
5. **Run `skill-sync doctor`** to check system health if something seems wrong.
6. **Never create skills without YAML frontmatter** — `skill-sync create` generates it automatically.
7. **Claude Code cannot follow symlinks** — that's why `.claude/skills/` uses real copies synced by this tool.

### Creating a new skill

```bash
skill-sync create my-skill --scope agents    # scaffold in shared location
skill-sync edit my-skill                     # open in $EDITOR to write content
skill-sync add my-skill --to claude          # deploy to Claude Code
```

### After editing a skill

```bash
skill-sync edit <name>    # opens canonical source in $EDITOR, reminds to sync
skill-sync sync           # push changes to all targets
skill-sync status         # verify everything is in sync
```

### Reverse sync (target → source)

If a skill was edited directly in a target (e.g., Claude copy was hand-modified):

```bash
skill-sync pull <name>              # pull from first available target
skill-sync pull <name> --from claude  # pull from specific target
```
