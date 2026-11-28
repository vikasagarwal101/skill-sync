# -- Configuration --

CONFIG_DIR="${SKILLSYNC_CONFIG_DIR:-$HOME/.config/skill-sync}"
MANIFEST="$CONFIG_DIR/manifest"
CONFIG_FILE="$CONFIG_DIR/config"

# Defaults (overridden by config file if present)
declare -A SOURCES=(
    [agents]="${SKILLSYNC_AGENTS_DIR:-$HOME/.agents/skills}"
    [opencode]="${SKILLSYNC_OPENCODE_DIR:-$HOME/.config/opencode/skills}"
    [codex]="${SKILLSYNC_CODEX_DIR:-$HOME/.codex/skills}"
)

declare -A TARGETS=(
    [claude]="${SKILLSYNC_CLAUDE_DIR:-$HOME/.claude/skills}"
)

declare -A TARGET_MODES=(
    [claude]="copy"
)

SOURCE_PRIORITY=("agents" "opencode" "codex")

# Load config file if it exists (overrides defaults)
[ -f "$CONFIG_FILE" ] && source "$CONFIG_FILE"

# Global flags
DRY_RUN=0

# -- Helpers --

# Safe operations that respect --dry-run
_safe_cp() { [ $DRY_RUN -eq 1 ] && echo "  [dry-run] cp -r $1 $2" || cp -r "$1" "$2"; }
_safe_ln() { [ $DRY_RUN -eq 1 ] && echo "  [dry-run] ln -sfn $1 $2" || ln -sfn "$1" "$2"; }
_safe_rm() { [ $DRY_RUN -eq 1 ] && echo "  [dry-run] rm -rf $1" || rm -rf "$1"; }
_safe_mv() { [ $DRY_RUN -eq 1 ] && echo "  [dry-run] mv $1 $2" || mv "$1" "$2"; }

_target_mode() {
    echo "${TARGET_MODES[$1]:-copy}"
}

_target_in_sync() {
    local src_path="$1" dst_path="$2" tlabel="$3"
    if [ "$(_target_mode "$tlabel")" = "symlink" ]; then
        [ -L "$dst_path" ] && [ "$(readlink -f "$dst_path" 2>/dev/null)" = "$(readlink -f "$src_path" 2>/dev/null)" ]
    else
        [ -d "$dst_path" ] && [ ! -L "$dst_path" ] && [ "$(md5_content "$src_path")" = "$(md5_content "$dst_path")" ]
    fi
}

_deploy_to_target() {
    local src_path="$1" dst_path="$2" tlabel="$3"
    _safe_rm "$dst_path"
    if [ "$(_target_mode "$tlabel")" = "symlink" ]; then
        _safe_ln "$src_path" "$dst_path"
    else
        _safe_cp "$src_path" "$dst_path"
    fi
}

md5_content() {
    find "$1" -type f -exec md5sum {} \; 2>/dev/null | awk '{print $1}' | sort | md5sum | cut -d' ' -f1
}

dir_exists() { [ -d "$1" ]; }

source_for_skill() {
    local name="$1"
    for label in "${SOURCE_PRIORITY[@]}"; do
        local dir="${SOURCES[$label]}"
        if [ -f "$dir/$name/SKILL.md" ] || [ -d "$dir/$name" ]; then
            echo "$label"
            return 0
        fi
    done
    return 1
}

source_path_for_skill() {
    local name="$1"
    for label in "${SOURCE_PRIORITY[@]}"; do
        local dir="${SOURCES[$label]}"
        if [ -f "$dir/$name/SKILL.md" ] || [ -d "$dir/$name" ]; then
            echo "$dir/$name"
            return 0
        fi
    done
    return 1
}

all_skill_names() {
    declare -A seen
    for label in "${SOURCE_PRIORITY[@]}"; do
        local dir="${SOURCES[$label]}"
        dir_exists "$dir" || continue
        for d in "$dir"/*/; do
            [ -d "$d" ] || continue
            local n
            n=$(basename "$d")
            [ "$n" = ".system" ] && continue
            if [ -f "$d/SKILL.md" ]; then
                [ -n "${seen[$n]:-}" ] && continue
                seen[$n]=1
                echo "$n"
            else
                for sub in "$d"*/; do
                    [ -d "$sub" ] || continue
                    [ -f "$sub/SKILL.md" ] || continue
                    local sn nested
                    sn=$(basename "$sub")
                    nested="$n/$sn"
                    [ -n "${seen[$nested]:-}" ] && continue
                    seen[$nested]=1
                    echo "$nested"
                done
            fi
        done
    done
    for label in "${!TARGETS[@]}"; do
        local dir="${TARGETS[$label]}"
        dir_exists "$dir" || continue
        for d in "$dir"/*/; do
            [ -d "$d" ] || continue
            local n
            n=$(basename "$d")
            if [ -f "$d/SKILL.md" ]; then
                [ -n "${seen[$n]:-}" ] && continue
                seen[$n]=1
                echo "$n"
            else
                for sub in "$d"*/; do
                    [ -d "$sub" ] || continue
                    [ -f "$sub/SKILL.md" ] || continue
                    local sn nested
                    sn=$(basename "$sub")
                    nested="$n/$sn"
                    [ -n "${seen[$nested]:-}" ] && continue
                    seen[$nested]=1
                    echo "$nested"
                done
            fi
        done
    done
}

extract_frontmatter_field() {
    local file="$1"
    local field="$2"
    [ -f "$file" ] || return 1
    awk -v field="$field" '
        BEGIN { found=0; block=""; is_block=0 }
        /^---$/ {
            if (found && is_block) { print block; exit }
            in_fm = !in_fm; next
        }
        in_fm && !found && $0 ~ "^"field":" {
            val = $0
            sub("^"field":\\s*", "", val)
            if (val == ">" || val == ">-" || val == "|" || val == "|-") {
                is_block = 1; found = 1; next
            }
            gsub(/^["'\'']|["'\'']$/, "", val)
            if (val == ">") val = ""
            print val
            exit
        }
        found && is_block && /^[ \t]/ {
            line = $0; sub(/^[ \t]+/, "", line)
            if (block == "") block = line
            else block = block " " line
            next
        }
        found && is_block && /^[^ \t]/ { print block; exit }
        END { if (found && is_block) print block }
    ' "$file"
}

has_frontmatter() {
    local file="$1"
    [ -f "$file" ] || return 1
    head -1 "$file" 2>/dev/null | grep -q '^---$'
}

# -- Manifest --

ensure_manifest() {
    mkdir -p "$CONFIG_DIR"
    if [ ! -f "$MANIFEST" ]; then
        cmd_init
    fi
}

manifest_get_field() {
    local name="$1" field="$2"
    [ -f "$MANIFEST" ] || return 1
    awk -F'|' -v name="$name" -v field="$field" '
        NR <= 4 { next }
        { gsub(/[ \t]+/, "", $1); gsub(/[ \t]+/, "", $2); gsub(/[ \t]+/, "", $3) }
        $1 == name {
            if (field == "source") print $2
            else if (field == "targets") print $3
            exit
        }
    ' "$MANIFEST"
}

manifest_has() {
    local name="$1"
    [ -f "$MANIFEST" ] || return 1
    awk -F'|' -v name="$name" '
        NR <= 4 { next }
        { gsub(/[ \t]+/, "", $1) }
        $1 == name { found=1; exit }
        END { exit !found }
    ' "$MANIFEST"
}

manifest_add() {
    local name="$1" source="$2" targets="$3"
    ensure_manifest
    if manifest_has "$name"; then
        local tmp
        tmp=$(mktemp)
        awk -F'|' -v name="$name" -v src="$source" -v tgt="$targets" '
            NR <= 4 { print; next }
            {
                nf = $1
                gsub(/[ \t]+/, "", nf)
            }
            nf == name { printf "%-30s | %-10s | %s\n", name, src, tgt; next }
            { print }
        ' "$MANIFEST" > "$tmp"
        mv "$tmp" "$MANIFEST"
    else
        printf "%-30s | %-10s | %s\n" "$name" "$source" "$targets" >> "$MANIFEST"
    fi
}

manifest_remove() {
    local name="$1"
    [ -f "$MANIFEST" ] || return 0
    local tmp
    tmp=$(mktemp)
    awk -F'|' -v name="$name" '
        NR <= 4 { print; next }
        {
            nf = $1
            gsub(/[ \t]+/, "", nf)
        }
        nf != name { print }
    ' "$MANIFEST" > "$tmp"
    mv "$tmp" "$MANIFEST"
}


