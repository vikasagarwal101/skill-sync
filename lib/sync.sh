cmd_init() {
    mkdir -p "$CONFIG_DIR"
    echo "# skill-sync manifest" > "$MANIFEST"
    echo "# Format: skill_name | source | targets" >> "$MANIFEST"
    echo "# Sources: agents, opencode, codex | Targets: claude (or - for canonical-only)" >> "$MANIFEST"
    echo "#" >> "$MANIFEST"

    # Build from current state
    local added=0
    for name in $(all_skill_names | sort); do
        local src
        src=$(source_for_skill "$name" 2>/dev/null || echo "orphan")

        # Determine targets: which target dirs contain this skill
        local tgt_list="-"
        for tlabel in "${!TARGETS[@]}"; do
            local tdir="${TARGETS[$tlabel]}"
            if dir_exists "$tdir/$name"; then
                if [ "$tgt_list" = "-" ]; then
                    tgt_list="$tlabel"
                else
                    tgt_list="$tgt_list,$tlabel"
                fi
            fi
        done

        # Skip codex system skills
        [ "$src" = "codex" ] && {
            local cdir="${SOURCES[codex]}"
            [ -d "$cdir/.system/$name" ] && continue
        }

        printf "%-30s | %-10s | %s\n" "$name" "$src" "$tgt_list" >> "$MANIFEST"
        added=$((added + 1))
    done

    echo "Manifest generated: $MANIFEST"
    echo "  $added skills indexed"
}

cmd_sync_all() {
    ensure_manifest
    local total=0 synced=0 updated=0 failed=0

    echo "Syncing all manifest skills..."
    echo ""

    while IFS='|' read -r name source targets; do
        # Skip comments/headers
        name=$(echo "$name" | xargs)
        [[ "$name" =~ ^# ]] && continue
        [ -z "$name" ] && continue
        source=$(echo "$source" | xargs)
        targets=$(echo "$targets" | xargs)
        [ "$targets" = "-" ] && continue

        total=$((total + 1))

        local src_path
        src_path=$(source_path_for_skill "$name") || {
            echo "  ⚠️  $name — source not found"
            failed=$((failed + 1))
            continue
        }

        # Sync to each target
        IFS=',' read -ra tgt_arr <<< "$targets"
        for tlabel in "${tgt_arr[@]}"; do
            tlabel=$(echo "$tlabel" | xargs)
            local tdir="${TARGETS[$tlabel]}"
            [ -d "$tdir" ] || mkdir -p "$tdir"

            if _target_in_sync "$src_path" "$tdir/$name" "$tlabel"; then
                echo "  ✅ $name → $tlabel (in sync)"
                synced=$((synced + 1))
            else
                _deploy_to_target "$src_path" "$tdir/$name" "$tlabel"
                echo "  🔄 $name → $tlabel (updated)"
                updated=$((updated + 1))
            fi
        done
    done < "$MANIFEST"

    echo ""
    echo "Done: $total skills, $updated updated, $synced already in sync, $failed failed"
}

cmd_sync_one() {
    local name="$1"
    ensure_manifest

    local targets
    targets=$(manifest_get_field "$name" "targets")
    [ -z "$targets" ] && {
        echo "'$name' not in manifest. Use: skill-sync add $name"
        return 1
    }
    [ "$targets" = "-" ] && {
        echo "'$name' has no sync targets (canonical-only)."
        return 0
    }

    local src_path
    src_path=$(source_path_for_skill "$name") || {
        echo "Source not found for '$name'"
        return 1
    }

    IFS=',' read -ra tgt_arr <<< "$targets"
    for tlabel in "${tgt_arr[@]}"; do
        tlabel=$(echo "$tlabel" | xargs)
        local tdir="${TARGETS[$tlabel]}"
        [ -d "$tdir" ] || mkdir -p "$tdir"

        if _target_in_sync "$src_path" "$tdir/$name" "$tlabel"; then
            echo "✅ $name → $tlabel (already in sync)"
        else
            _deploy_to_target "$src_path" "$tdir/$name" "$tlabel"
            echo "🔄 $name → $tlabel (updated)"
        fi
    done
}

cmd_add() {
    local name="$1"
    shift || true
    local to_target="claude"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --to) to_target="$2"; shift 2 ;;
            *) shift ;;
        esac
    done

    local src_label
    src_label=$(source_for_skill "$name" 2>/dev/null) || {
        echo "Skill '$name' not found in any source:"
        for l in "${SOURCE_PRIORITY[@]}"; do echo "  ${SOURCES[$l]}/$name/"; done
        return 1
    }

    local src_path
    src_path=$(source_path_for_skill "$name")

    local existing_targets
    existing_targets=$(manifest_get_field "$name" "targets" 2>/dev/null || true)

    local merged_targets="$existing_targets"
    IFS=',' read -ra new_arr <<< "$to_target"
    for tlabel in "${new_arr[@]}"; do
        tlabel=$(echo "$tlabel" | xargs)
        [ -z "$tlabel" ] && continue
        local tdir="${TARGETS[$tlabel]:-}"
        if [ -z "$tdir" ]; then
            echo "Unknown target '$tlabel'. Available: ${!TARGETS[*]}"
            return 1
        fi
        [ -d "$tdir" ] || mkdir -p "$tdir"

        _deploy_to_target "$src_path" "$tdir/$name" "$tlabel"

        if [ -z "$merged_targets" ] || [ "$merged_targets" = "-" ]; then
            merged_targets="$tlabel"
        elif ! echo ",$merged_targets," | grep -q ",$tlabel,"; then
            merged_targets="$merged_targets,$tlabel"
        fi
    done

    manifest_add "$name" "$src_label" "$merged_targets"
    echo "✅ '$name' added → $to_target (from $src_label, targets: $merged_targets)"
}

cmd_remove() {
    local name="$1"
    shift || true
    local from_target="" purge=0

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --from) from_target="$2"; shift 2 ;;
            --purge) purge=1; shift ;;
            *) shift ;;
        esac
    done

    # Safety: resolve the skill and show where it currently exists
    local src_label="" src_path=""
    src_label=$(source_for_skill "$name" 2>/dev/null) && src_path=$(source_path_for_skill "$name")

    echo "Removing: $name"
    echo ""

    # Show current state
    if [ -n "$src_path" ]; then
        echo "  Source: $src_label ($src_path)"
    else
        echo "  Source: — (no canonical source)"
    fi

    local target_hits=""
    for tlabel in "${!TARGETS[@]}"; do
        if [ -d "${TARGETS[$tlabel]}/$name" ]; then
            target_hits="$target_hits $tlabel"
        fi
    done
    if [ -n "$target_hits" ]; then
        echo "  Targets:$target_hits"
    else
        echo "  Targets: — (not deployed)"
    fi
    echo ""

    # If skill doesn't exist anywhere
    if [ -z "$src_path" ] && [ -z "$target_hits" ]; then
        echo "Skill '$name' not found anywhere."
        manifest_remove "$name"
        return 0
    fi

    # Phase 1: Remove from targets
    local removed_any=0

    if [ -n "$from_target" ]; then
        # Remove from specific target only
        local tdir="${TARGETS[$from_target]:-}"
        if [ -z "$tdir" ]; then
            echo "Unknown target '$from_target'"
            return 1
        fi
        if [ -d "$tdir/$name" ]; then
            _safe_rm "$tdir/$name"
            echo "  🗑️  Removed from $from_target"
            removed_any=1
        else
            echo "  '$name' was not in $from_target"
        fi

        # Update manifest: remove this target from the list
        local current_targets
        current_targets=$(manifest_get_field "$name" "targets")
        local new_targets=""
        IFS=',' read -ra remain <<< "$current_targets"
        for t in "${remain[@]}"; do
            t=$(echo "$t" | xargs)
            [ "$t" = "$from_target" ] && continue
            if [ -z "$new_targets" ]; then new_targets="$t"; else new_targets="$new_targets,$t"; fi
        done
        [ -z "$new_targets" ] && new_targets="-"
        [ -n "$src_label" ] && manifest_add "$name" "$src_label" "$new_targets"
    else
        # Remove from ALL targets
        for tlabel in "${!TARGETS[@]}"; do
            local tdir="${TARGETS[$tlabel]}"
            if [ -d "$tdir/$name" ]; then
                _safe_rm "$tdir/$name"
                echo "  🗑️  Removed from $tlabel"
                removed_any=1
            fi
        done
        [ $removed_any -eq 0 ] && echo "  (was not deployed to any target)"

        # Update manifest: set targets to -
        [ -n "$src_label" ] && manifest_add "$name" "$src_label" "-"
    fi

    # Phase 2: Purge from canonical source
    if [ $purge -eq 1 ]; then
        if [ -n "$src_path" ] && [ -d "$src_path" ]; then
            _safe_rm "$src_path"
            echo "  💀 Purged from $src_label source"
            manifest_remove "$name"
        elif [ -z "$src_path" ]; then
            echo "  (no canonical source to purge)"
        fi
    fi

    echo ""
    echo "Done."

    # Show what remains
    if [ $purge -eq 0 ] && [ -n "$src_label" ]; then
        echo "  Skill still exists in source: $src_label"
        echo "  Re-deploy with: skill-sync add $name"
    elif [ $purge -eq 1 ]; then
        echo "  Skill fully removed from all locations."
    fi
}

