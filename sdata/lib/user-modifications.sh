# User modification detection for iNiR
# Detects and preserves user changes before updates overwrite them
# This script is meant to be sourced.

# shellcheck shell=bash

USER_MODS_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user-mods"
MAX_USER_MODS=5

# File patterns to track for modifications (code files only)
TRACKED_PATTERNS=("*.qml" "*.js" "*.py" "*.sh" "*.fish")

###############################################################################
# Manifest v2 with checksums
###############################################################################

# Check if manifest has checksums (v2 format)
manifest_has_checksums() {
    local manifest_file="$1"
    [[ -f "$manifest_file" ]] || return 1
    # v2 manifests may have either the legacy ii header or the current inir header
    head -1 "$manifest_file" | grep -qE "(ii|inir)-manifest v2" && return 0
    # Fallback: check if any line has path:checksum format (64 hex chars)
    grep -q "^[^#].*:[a-f0-9]\{64\}$" "$manifest_file" 2>/dev/null
}

find_runtime_manifest_file() {
    local target_dir="$1"
    local manifest
    for manifest in "${target_dir}/.inir-manifest" "${target_dir}/.ii-manifest"; do
        if [[ -f "$manifest" ]]; then
            printf '%s\n' "$manifest"
            return 0
        fi
    done
    return 1
}

###############################################################################
# Modification Detection
###############################################################################

# Detect files that user modified (checksum differs from manifest)
# Outputs list of modified file paths, one per line
detect_user_modifications() {
    inir_native_cli user-modifications modified "$1" "$2"
}

# Detect files user added (exist in target but not in manifest)
# Only checks tracked patterns (QML, JS, etc.) inside the payload scope: the
# manifest never covers directories that are not installed (docs/, distro/, ...),
# so scanning the whole tree reports our own files as user additions forever on
# repo-link installs.
detect_user_additions() {
    inir_native_cli user-modifications added "$1" "$2" "${3:-${REPO_ROOT:-}}"
}

# Detect modifications by comparing installed files directly against repo source
# Used when no checksum-based manifest exists (v1 manifests or fresh installs
# coming from main branch). Compares code files only.
detect_user_modifications_by_source_comparison() {
    inir_native_cli setup-config compare "$1" "$2"
}

###############################################################################
# Preservation
###############################################################################

# Preserve user modifications to a dedicated directory
# Args: target_dir, space-separated modified files, space-separated added files
# Outputs: path where modifications were saved
preserve_user_modifications() {
    local from_commit
    from_commit=$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo "unknown")
    inir_native_cli user-modifications preserve "$1" "$USER_MODS_DIR" "$from_commit" "$2" "$3"
}

preserve_legacy_runtime() {
    inir_native_cli setup-config legacy-runtime "$1" "$USER_MODS_DIR"
}

###############################################################################
# TUI Interaction
###############################################################################

# Display modification summary
show_modification_summary() {
    local mod_files_str="$1"
    local add_files_str="$2"

    local mod_count=0
    local add_count=0

    if [[ -n "$mod_files_str" ]]; then
        mod_count=$(echo "$mod_files_str" | grep -c .)
        tui_subtitle "Modified files (${mod_count}):"
        echo "$mod_files_str" | head -8 | while read -r f; do
            [[ -n "$f" ]] && echo "    $f"
        done
        [[ $mod_count -gt 8 ]] && tui_dim "    ... and $((mod_count - 8)) more"
    fi

    if [[ -n "$add_files_str" ]]; then
        add_count=$(echo "$add_files_str" | grep -c .)
        echo ""
        tui_subtitle "Files you added (${add_count}):"
        echo "$add_files_str" | head -5 | while read -r f; do
            [[ -n "$f" ]] && echo "    $f"
        done
        [[ $add_count -gt 5 ]] && tui_dim "    ... and $((add_count - 5)) more"
    fi
}

# Show diff for a specific file (if snapshot available)
show_file_diff() {
    local target_dir="$1"
    local file_path="$2"
    local snapshot_dir="$3"

    local current="${target_dir}/${file_path}"
    local original="${snapshot_dir}/inir/${file_path}"
    if [[ ! -f "$original" ]]; then
        original="${snapshot_dir}/ii/${file_path}"
    fi

    if [[ -f "$original" ]] && [[ -f "$current" ]]; then
        echo ""
        tui_subtitle "Changes in: $file_path"
        if command -v delta &>/dev/null; then
            delta "$original" "$current" 2>/dev/null || diff -u "$original" "$current" 2>/dev/null || true
        else
            diff -u --color=auto "$original" "$current" 2>/dev/null || diff -u "$original" "$current" 2>/dev/null || true
        fi
    else
        tui_warn "Cannot show diff: original file not found in snapshot"
    fi
}

# Interactive handler for user modifications
# Returns: 0 = continue with update, 1 = cancel update
# Sets PRESERVED_MODS_DIR global variable if modifications were preserved
handle_user_modifications() {
    local mod_files_str="$1"
    local add_files_str="$2"
    local source_dir="${3:-$II_TARGET}"

    local mod_count=0
    local add_count=0
    [[ -n "$mod_files_str" ]] && mod_count=$(echo "$mod_files_str" | grep -c . || echo 0)
    [[ -n "$add_files_str" ]] && add_count=$(echo "$add_files_str" | grep -c . || echo 0)

    local total=$((mod_count + add_count))
    [[ $total -eq 0 ]] && return 0

    PRESERVED_MODS_DIR=""

    echo ""
    tui_warn "Local modifications detected!"
    echo ""

    show_modification_summary "$mod_files_str" "$add_files_str"

    echo ""

    # Non-interactive mode: auto-preserve
    if ! $ask; then
        PRESERVED_MODS_DIR=$(preserve_user_modifications "$source_dir" "$mod_files_str" "$add_files_str") || return 1
        tui_success "Auto-preserved $total file(s) to: $PRESERVED_MODS_DIR"
        return 0
    fi

    while true; do
        local choice
        choice=$(tui_choose "How would you like to proceed?" \
            "Preserve & Continue" \
            "View Changes" \
            "Continue (overwrite)" \
            "Cancel Update")

        case "$choice" in
            "Preserve & Continue")
                PRESERVED_MODS_DIR=$(preserve_user_modifications "$source_dir" "$mod_files_str" "$add_files_str") || return 1
                echo ""
                tui_success "Modifications saved to:"
                tui_dim "    $PRESERVED_MODS_DIR"
                echo ""
                tui_info "To restore a file after update:"
                tui_dim "    cp $PRESERVED_MODS_DIR/<path> ~/.config/quickshell/inir/<path>"
                return 0
                ;;
            "View Changes")
                # Find latest snapshot for diff comparison
                local latest_snapshot
                latest_snapshot=$(ls -1t "$SNAPSHOTS_DIR" 2>/dev/null | head -1)

                if [[ -n "$latest_snapshot" ]] && [[ -d "${SNAPSHOTS_DIR}/${latest_snapshot}/inir" ]]; then
                    echo ""
                    local shown=0
                    while IFS= read -r f && [[ $shown -lt 3 ]]; do
                        [[ -z "$f" ]] && continue
                        show_file_diff "$source_dir" "$f" "${SNAPSHOTS_DIR}/${latest_snapshot}"
                        echo ""
                        ((shown++))
                    done <<< "$mod_files_str"
                    [[ $mod_count -gt 3 ]] && tui_dim "(Showing first 3 files only)"
                elif [[ -n "$latest_snapshot" ]] && [[ -d "${SNAPSHOTS_DIR}/${latest_snapshot}/ii" ]]; then
                    echo ""
                    local shown=0
                    while IFS= read -r f && [[ $shown -lt 3 ]]; do
                        [[ -z "$f" ]] && continue
                        show_file_diff "$source_dir" "$f" "${SNAPSHOTS_DIR}/${latest_snapshot}"
                        echo ""
                        ((shown++))
                    done <<< "$mod_files_str"
                    [[ $mod_count -gt 3 ]] && tui_dim "(Showing first 3 files only)"
                else
                    tui_warn "No snapshot available for comparison"
                fi
                echo ""
                read -rp "Press Enter to continue..."
                echo ""
                show_modification_summary "$mod_files_str" "$add_files_str"
                echo ""
                ;;
            "Continue (overwrite)")
                echo ""
                tui_warn "Your modifications will be overwritten"
                tui_info "A snapshot was created - you can rollback with: ./setup rollback"
                if tui_confirm "Are you sure?" "no"; then
                    return 0
                fi
                echo ""
                show_modification_summary "$mod_files_str" "$add_files_str"
                echo ""
                ;;
            "Cancel Update"|*)
                tui_info "Update cancelled"
                return 1
                ;;
        esac
    done
}

###############################################################################
# List preserved modifications (for user reference)
###############################################################################
