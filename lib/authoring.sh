cmd_create() {
    local name="$1"
    shift || true
    local scope="agents"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --scope) scope="$2"; shift 2 ;;
            --to)
                local to_target="$2"; shift 2
                ;;
            *) shift ;;
        esac
    done

    # Validate scope
    [ -z "${SOURCES[$scope]:-}" ] && {
        echo "Unknown scope '$scope'. Use: agents, opencode, codex"
        return 1
    }

    local dir="${SOURCES[$scope]}/$name"
    [ -d "$dir" ] && {
        echo "'$name' already exists at $dir"
        return 1
    }

    mkdir -p "$dir"
    cat > "$dir/SKILL.md" << EOF
---
name: $name
description: TODO — describe what this skill does and when to trigger it. Include specific use cases and example phrases the user might say.
---

# $(echo "$name" | sed 's/-/ /g' | awk '{for(i=1;i<=NF;i++)$i=toupper(substr($i,1,1))substr($i,2)}1')

## When to Use

TODO — Describe the specific scenarios where this skill should be triggered.

## Workflow

TODO — Describe the step-by-step process.

## Key Rules

TODO — List any non-negotiable rules or constraints.
EOF

    manifest_add "$name" "$scope" "-"
    echo "✅ Created '$name' in $scope"
    echo "   $dir/SKILL.md"
    echo ""
    echo "   Edit the SKILL.md, then deploy with:"
    echo "   skill-sync add $name --to claude"
}

cmd_edit() {
    local name="$1"
    local src_path
    src_path=$(source_path_for_skill "$name") || {
        echo "'$name' not found in any canonical source"
        return 1
    }

    local skill_md="$src_path/SKILL.md"
    [ -f "$skill_md" ] || {
        echo "No SKILL.md at $src_path"
        return 1
    }

    local editor="${EDITOR:-vi}"
    echo "Opening $skill_md with $editor..."
    "$editor" "$skill_md"

    # After editor exits, offer to sync if skill has targets
    local targets
    targets=$(manifest_get_field "$name" "targets" 2>/dev/null)
    if [ -n "$targets" ] && [ "$targets" != "-" ]; then
        echo ""
        echo "Skill '$name' has targets: $targets"
        echo "Run 'skill-sync sync $name' to push changes."
    fi
}

cmd_pull() {
    local name="$1"
    shift || true
    local from_target=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --from) from_target="$2"; shift 2 ;;
            *) shift ;;
        esac
    done

    local src_path
    src_path=$(source_path_for_skill "$name") || {
        echo "Canonical source for '$name' not found"
        return 1
    }

    # Find which target to pull from
    local tlabel tdir
    if [ -n "$from_target" ]; then
        tlabel="$from_target"
        tdir="${TARGETS[$tlabel]:-}"
        [ -z "$tdir" ] && { echo "Unknown target '$tlabel'"; return 1; }
    else
        # Auto-detect: find first target that has this skill
        for tl in "${!TARGETS[@]}"; do
            if [ -d "${TARGETS[$tl]}/$name" ]; then
                tlabel="$tl"
                tdir="${TARGETS[$tl]}"
                break
            fi
        done
    fi

    [ -z "${tlabel:-}" ] && { echo "'$name' not found in any target"; return 1; }

    if [ ! -d "$tdir/$name" ]; then
        echo "'$name' not in $tlabel"
        return 1
    fi

    if [ "$(_target_mode "$tlabel")" = "symlink" ] || [ -L "$tdir/$name" ]; then
        echo "✅ '$name' in $tlabel is a symlink — already points directly to source"
        return 0
    fi

    local src_hash tgt_hash
    src_hash=$(md5_content "$src_path")
    tgt_hash=$(md5_content "$tdir/$name")

    if [ "$src_hash" = "$tgt_hash" ]; then
        echo "✅ Already in sync — no changes to pull"
        return 0
    fi

    echo "Pulling '$name' from $tlabel → canonical source..."
    _safe_rm "$src_path"
    _safe_cp "$tdir/$name" "$src_path"
    echo "✅ Pulled. Canonical source updated from $tlabel copy."
    echo "   Run 'skill-sync sync' to push to other targets."
}

cmd_rename() {
    local old_name="$1"
    local new_name="$2"

    [ -z "$new_name" ] && { echo "Usage: skill-sync rename <old> <new>"; return 1; }

    # Validate new name
    [[ "$new_name" =~ ^[a-z0-9][-a-z0-9/]*$ ]] || {
        echo "Invalid name '$new_name' — use lowercase, hyphens, digits only"
        return 1
    }

    local src_label src_path
    src_label=$(source_for_skill "$old_name" 2>/dev/null) || {
        echo "'$old_name' not found in any source"
        return 1
    }
    src_path=$(source_path_for_skill "$old_name")

    # Check new name doesn't already exist
    if source_for_skill "$new_name" >/dev/null 2>&1; then
        echo "'$new_name' already exists"
        return 1
    fi

    echo "Renaming: $old_name → $new_name"
    echo ""

    # 1. Rename canonical source
    local src_parent
    src_parent=$(dirname "$src_path")
    _safe_mv "$src_path" "$src_parent/$new_name"
    echo "  📝 Renamed in $src_label source"

    # 2. Rename in all targets
    for tlabel in "${!TARGETS[@]}"; do
        local tdir="${TARGETS[$tlabel]}"
        if [ -d "$tdir/$old_name" ] || [ -L "$tdir/$old_name" ]; then
            _safe_rm "$tdir/$old_name"
            _deploy_to_target "$src_parent/$new_name" "$tdir/$new_name" "$tlabel"
            echo "  🔄 Updated in $tlabel"
        fi
    done

    # 3. Update manifest
    manifest_remove "$old_name"
    local targets="-"
    for tlabel in "${!TARGETS[@]}"; do
        if [ -d "${TARGETS[$tlabel]}/$new_name" ]; then
            [ "$targets" = "-" ] && targets="$tlabel" || targets="$targets,$tlabel"
        fi
    done
    manifest_add "$new_name" "$src_label" "$targets"

    echo ""
    echo "✅ Renamed $old_name → $new_name across all locations"
}
