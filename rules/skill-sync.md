## Skill Management — `skill-sync`

The controlled entrypoint for managing AI agent skills across all locations on this machine. Use it instead of manually copying skills between directories.

### Where it lives

- CLI: `~/.local/bin/skill-sync`
- Manifest: `~/.config/skill-sync/manifest`

### Canonical sources (where skills live)

| Label | Path | Scanned by |
|-------|------|-----------|
| `agents` | `~/.agents/skills/` | OpenCode, Codex |
| `opencode` | `~/.config/opencode/skills/` | OpenCode only |
| `codex` | `~/.codex/skills/` | Codex only |

### Sync target (real copies, not symlinks)

| Label | Path | Why |
|-------|------|-----|
| `claude` | `~/.claude/skills/` | Claude Code doesn't scan `.agents/` and breaks on symlinks |

### Quick reference

```bash
skill-sync                    # sync all tracked skills
skill-sync sync <name>        # sync one skill
skill-sync add <name>         # deploy skill to claude + track
skill-sync remove <name>      # remove from claude + untrack
skill-sync create <name>      # scaffold new skill (default: agents scope)
skill-sync info <name>        # show source, sync state, health
skill-sync status             # sync state across all skills
skill-sync list --all         # every skill from every location
skill-sync validate           # check frontmatter health
skill-sync doctor             # full system health check
skill-sync init               # rebuild manifest from current state
```

### Golden rules for agents

1. **Always create skills in a canonical source first** (`~/.agents/skills/` for shared, `~/.config/opencode/skills/` for opencode-only), never directly in `~/.claude/skills/`.
2. **Use `skill-sync add` to deploy** — never `cp -r` manually, as it bypasses manifest tracking.
3. **Run `skill-sync sync` after editing** any skill that has copies in `.claude/`.
4. **Run `skill-sync doctor`** to check system health if something seems wrong.
5. **Never create skills without YAML frontmatter** — `skill-sync create` generates it automatically.
6. **Claude Code cannot follow symlinks** — that's why `.claude/skills/` uses real copies synced by this tool.

### Creating a new skill

```bash
skill-sync create my-skill --scope agents    # scaffold in shared location
# edit ~/.agents/skills/my-skill/SKILL.md
skill-sync add my-skill --to claude          # deploy to Claude Code
```

### After editing a skill

```bash
skill-sync                                   # push changes to all targets
skill-sync status                            # verify everything is in sync
```
