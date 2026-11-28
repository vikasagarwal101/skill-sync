cmd_info() {
    local name="$1"

    local src_label
    src_label=$(source_for_skill "$name" 2>/dev/null) || {
        echo "'$name' not found in any canonical source"
        # Check if it's orphaned in a target
        for tlabel in "${!TARGETS[@]}"; do
            if [ -d "${TARGETS[$tlabel]}/$name" ]; then
                echo "  ⚠️  Found orphaned copy in $tlabel (no canonical source)"
            fi
        done
        return 1
    }

    local src_path
    src_path=$(source_path_for_skill "$name")
    local desc
    desc=$(extract_frontmatter_field "$src_path/SKILL.md" "description")
    [ -z "$desc" ] && desc="(no description)"

    echo "$name"
    echo "  Source:     $src_label ($src_path)"
    echo "  Description: $desc"

    # Size and files
    local size files
    size=$(du -sh "$src_path" 2>/dev/null | cut -f1)
    files=$(find "$src_path" -type f | wc -l)
    echo "  Files:      $files ($size)"

    # Frontmatter health
    if has_frontmatter "$src_path/SKILL.md"; then
        echo "  Frontmatter: ✅ present"
    else
        echo "  Frontmatter: ❌ MISSING"
    fi

    # Targets / sync state
    local manifest_targets="-"
    [ -f "$MANIFEST" ] && manifest_targets=$(manifest_get_field "$name" "targets")
    [ -z "$manifest_targets" ] && manifest_targets="(not in manifest)"
    echo "  Manifest:   $manifest_targets"

    echo "  Copies:"
    for tlabel in "${!TARGETS[@]}"; do
        local tdir="${TARGETS[$tlabel]}"
        if [ -d "$tdir/$name" ] || [ -L "$tdir/$name" ]; then
            if _target_in_sync "$src_path" "$tdir/$name" "$tlabel"; then
                echo "    $tlabel: ✅ in sync ($(_target_mode "$tlabel"))"
            else
                echo "    $tlabel: 🔄 DRIFTED ($(_target_mode "$tlabel"))"
            fi
        else
            echo "    $tlabel: — (not deployed)"
        fi
    done
}

cmd_status() {
    ensure_manifest
    printf "%-30s %-10s %-18s %s\n" "SKILL" "SOURCE" "TARGETS" "STATE"
    printf "%-30s %-10s %-18s %s\n" "$(printf '%.0s-' {1..30})" "$(printf '%.0s-' {1..10})" "$(printf '%.0s-' {1..18})" "$(printf '%.0s-' {1..5})"

    local all_ok=1

    while IFS='|' read -r name source targets; do
        name=$(echo "$name" | xargs)
        [[ "$name" =~ ^# ]] && continue
        [ -z "$name" ] && continue
        source=$(echo "$source" | xargs)
        targets=$(echo "$targets" | xargs)

        local state=""
        if [ "$targets" = "-" ]; then
            state="canonical"
        else
            IFS=',' read -ra tgt_arr <<< "$targets"
            for tlabel in "${tgt_arr[@]}"; do
                tlabel=$(echo "$tlabel" | xargs)
                local tdir="${TARGETS[$tlabel]}"
                local src_path
                src_path=$(source_path_for_skill "$name" 2>/dev/null)
                if [ -z "$src_path" ]; then
                    state="$state ⚠️"
                    all_ok=0
                elif [ -d "$tdir/$name" ] || [ -L "$tdir/$name" ]; then
                    if _target_in_sync "$src_path" "$tdir/$name" "$tlabel"; then
                        state="$state ✅"
                    else
                        state="$state 🔄"
                        all_ok=0
                    fi
                else
                    state="$state ❌"
                    all_ok=0
                fi
            done
        fi

        printf "%-30s %-10s %-18s %s\n" "$name" "$source" "$targets" "$state"
    done < "$MANIFEST"

    echo ""
    [ $all_ok -eq 1 ] && echo "All synced ✅" || echo "Issues found — run 'skill-sync sync' to fix"
}

cmd_list() {
    local show_all="${1:-}"

    if [ "$show_all" != "--all" ]; then
        # List manifest skills only
        ensure_manifest
        printf "%-30s %-10s %s\n" "SKILL" "SOURCE" "TARGETS"
        printf "%-30s %-10s %s\n" "-----" "------" "-------"
        while IFS='|' read -r name source targets; do
            name=$(echo "$name" | xargs)
            [[ "$name" =~ ^# ]] && continue
            [ -z "$name" ] && continue
            source=$(echo "$source" | xargs)
            targets=$(echo "$targets" | xargs)
            [ "$targets" != "-" ] && printf "%-30s %-10s %s\n" "$name" "$source" "$targets"
        done < "$MANIFEST"
        return
    fi

    # List ALL skills from all locations
    printf "%-30s %-10s %-10s %s\n" "SKILL" "SOURCE" "COPIES" "DESCRIPTION"
    printf "%-30s %-10s %-10s %s\n" "-----" "------" "------" "-----------"

    for name in $(all_skill_names | sort); do
        local src_label src_path copies=""
        src_label=$(source_for_skill "$name" 2>/dev/null) || src_label="orphan"
        src_path=$(source_path_for_skill "$name" 2>/dev/null) || src_path=""

        for tlabel in "${!TARGETS[@]}"; do
            [ -d "${TARGETS[$tlabel]}/$name" ] && copies="$copies $tlabel"
        done
        [ -z "$copies" ] && copies="-"

        local desc=""
        if [ -n "$src_path" ] && [ -f "$src_path/SKILL.md" ]; then
            desc=$(extract_frontmatter_field "$src_path/SKILL.md" "description" 2>/dev/null)
        fi
        [ -z "$desc" ] && desc="—"

        printf "%-30s %-10s %-10s %.60s\n" "$name" "$src_label" "$copies" "$desc"
    done
}

cmd_search() {
    local query="$*"
    [ -z "$query" ] && { echo "Usage: skill-sync search <query>"; return 1; }
    query=$(echo "$query" | tr '[:upper:]' '[:lower:]')

    printf "%-30s %-10s %.70s\n" "SKILL" "SOURCE" "DESCRIPTION"
    printf "%-30s %-10s %.70s\n" "-----" "------" "-----------"

    local found=0
    for name in $(all_skill_names | sort); do
        local src_path desc lname
        src_path=$(source_path_for_skill "$name" 2>/dev/null) || continue
        desc=$(extract_frontmatter_field "$src_path/SKILL.md" "description" 2>/dev/null)
        [ -z "$desc" ] && desc="—"
        lname=$(echo "$name $desc" | tr '[:upper:]' '[:lower:]')

        if [[ "$lname" == *"$query"* ]]; then
            local src_label
            src_label=$(source_for_skill "$name")
            printf "%-30s %-10s %.70s\n" "$name" "$src_label" "$desc"
            found=$((found + 1))
        fi
    done

    echo ""
    [ $found -eq 0 ] && echo "No matches for '$query'" || echo "$found skill(s) found"
}

cmd_diff() {
    local name="$1"

    local src_path
    src_path=$(source_path_for_skill "$name") || {
        echo "'$name' not found in any source"
        return 1
    }

    local has_targets=0
    for tlabel in "${!TARGETS[@]}"; do
        local tdst="${TARGETS[$tlabel]}/$name"
        if [ -L "$tdst" ]; then
            has_targets=1
            echo "── diff: $name (source → $tlabel, symlink) ──"
            echo "  symlink target: $(readlink "$tdst")"
            echo ""
        elif [ -d "$tdst" ]; then
            has_targets=1
            echo "── diff: $name (source → $tlabel) ──"
            diff -rq "$src_path" "$tdst" 2>/dev/null || true
            echo ""

            # Show SKILL.md content diff if different
            if ! diff -q "$src_path/SKILL.md" "$tdst/SKILL.md" >/dev/null 2>&1; then
                echo "── SKILL.md content diff ──"
                diff -u "$tdst/SKILL.md" "$src_path/SKILL.md" 2>/dev/null || true
                echo ""
            fi
        fi
    done

    [ $has_targets -eq 0 ] && echo "'$name' has no target copies to diff against"
}

