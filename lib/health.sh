cmd_validate() {
    local name="${1:-}"
    local errors=0

    if [ -n "$name" ]; then
        local src_path
        src_path=$(source_path_for_skill "$name" 2>/dev/null) || {
            echo "❌ '$name' not found"
            return 1
        }
        _validate_skill "$name" "$src_path"
        return $?
    fi

    # Validate all
    for n in $(all_skill_names | sort); do
        local sp
        sp=$(source_path_for_skill "$n" 2>/dev/null) || continue
        _validate_skill "$n" "$sp" || errors=$((errors + 1))
    done
    echo ""
    [ $errors -eq 0 ] && echo "All skills valid ✅" || echo "$errors skills have issues"
}

_validate_skill() {
    local name="$1" path="$2"
    local file="$path/SKILL.md"
    local ok=1

    [ -f "$file" ] || { echo "❌ $name — no SKILL.md"; return 1; }

    has_frontmatter "$file" || { echo "❌ $name — missing YAML frontmatter (---)"; return 1; }

    local fm_name fm_desc
    fm_name=$(extract_frontmatter_field "$file" "name")
    fm_desc=$(extract_frontmatter_field "$file" "description")

    [ -z "$fm_name" ] && { echo "❌ $name — missing 'name' in frontmatter"; ok=0; }
    [ -z "$fm_desc" ] && { echo "❌ $name — missing 'description' in frontmatter"; ok=0; }

    # Check naming: lowercase, hyphens, digits only
    [[ "$name" =~ ^[a-z0-9][-a-z0-9/]*$ ]] || { echo "⚠️  $name — name should be lowercase-hyphenated"; ok=0; }

    # Check description length
    if [ -n "$fm_desc" ]; then
        local dlen=${#fm_desc}
        [ $dlen -lt 20 ] && { echo "⚠️  $name — description very short ($dlen chars)"; ok=0; }
    fi

    [ $ok -eq 1 ] && echo "✅ $name"
    return $(( 1 - ok ))
}

cmd_doctor() {
    echo "Skill system health check"
    echo ""
    local issues=0

    echo "── Frontmatter & naming ──"
    cmd_validate || issues=$((issues + 1))

    echo ""
    echo "── Orphaned copies (in targets but no source) ──"
    for tlabel in "${!TARGETS[@]}"; do
        local tdir="${TARGETS[$tlabel]}"
        dir_exists "$tdir" || continue
        for d in "$tdir"/*/; do
            [ -d "$d" ] || continue
            local n
            n=$(basename "$d")
            if [ -f "$d/SKILL.md" ]; then
                if ! source_for_skill "$n" >/dev/null 2>&1; then
                    echo "  ⚠️  $n — in $tlabel but no canonical source"
                    issues=$((issues + 1))
                fi
            else
                for sub in "$d"*/; do
                    [ -d "$sub" ] || continue
                    [ -f "$sub/SKILL.md" ] || continue
                    local sn nested
                    sn=$(basename "$sub")
                    nested="$n/$sn"
                    if ! source_for_skill "$nested" >/dev/null 2>&1; then
                        echo "  ⚠️  $nested — in $tlabel but no canonical source"
                        issues=$((issues + 1))
                    fi
                done
            fi
        done
    done
    [ $issues -eq 0 ] && echo "  None ✅"

    echo ""
    echo "── Sync drift ──"
    local drift=0
    for tlabel in "${!TARGETS[@]}"; do
        local tdir="${TARGETS[$tlabel]}"
        dir_exists "$tdir" || continue
        for d in "$tdir"/*/; do
            [ -d "$d" ] || continue
            local dp="${d%/}"
            local n
            n=$(basename "$dp")
            local src_path
            src_path=$(source_path_for_skill "$n" 2>/dev/null) || continue
            if ! _target_in_sync "$src_path" "$dp" "$tlabel"; then
                echo "  🔄 $n — drifted in $tlabel"
                drift=$((drift + 1))
            fi
        done
    done
    [ $drift -eq 0 ] && echo "  All in sync ✅"

    echo ""
    echo "── Location summary ──"
    for label in "${SOURCE_PRIORITY[@]}"; do
        local dir="${SOURCES[$label]}"
        if dir_exists "$dir"; then
            local count
            count=$(find "$dir" -maxdepth 1 -mindepth 1 -type d ! -name ".system" | wc -l)
            printf "  %-12s %2d skills  %s\n" "$label" "$count" "$dir"
        fi
    done
    for tlabel in "${!TARGETS[@]}"; do
        local tdir="${TARGETS[$tlabel]}"
        if dir_exists "$tdir"; then
            local count
            count=$(find "$tdir" -maxdepth 1 -mindepth 1 \( -type d -o -type l \) | wc -l)
            printf "  %-12s %2d skills  %s (%s)\n" "$tlabel" "$count" "$tdir" "$(_target_mode "$tlabel")"
        fi
    done

    echo ""
    local total_issues=$((issues + drift))
    [ $total_issues -eq 0 ] && echo "All healthy ✅" || echo "$total_issues total issues found"
}

