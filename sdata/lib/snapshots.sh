# Snapshot system for iNiR
# Time-machine style backups before updates
# This script is meant to be sourced.

# shellcheck shell=bash

SNAPSHOTS_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/snapshots"
MAX_SNAPSHOTS=10
INIR_CONFIG_DIR="${DOTS_CORE_CONFDIR:-${XDG_CONFIG_HOME}/illogical-impulse}"

# Paths to snapshot
SNAPSHOT_PATHS=(
    "${XDG_CONFIG_HOME}/quickshell/inir"
    "${INIR_CONFIG_DIR}/config.json"
    "${XDG_CONFIG_HOME}/niri/config.kdl"
    "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/desktop-items.json"
)

###############################################################################
# Create snapshot
###############################################################################
create_snapshot() (
    set -o pipefail
    local reason="${1:-manual}" description="${2:-}" commit_after="${3:-}"
    local commit_before version_before snapshot_id snapshot_dir staging
    commit_before="$(get_installed_commit 2>/dev/null)"
    [[ -n "$commit_before" && "$commit_before" != unknown ]] \
        || commit_before="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"
    version_before="$(get_installed_version 2>/dev/null || echo unknown)"
    [[ "$commit_before" =~ ^([a-fA-F0-9]{7,64}|unknown)$ ]] || return 1
    if declare -F inir_native_cli >/dev/null; then
        local native_cli native_status
        native_cli="$(inir_cli_binary_path 2>/dev/null)" || native_cli=""
        if [[ -n "$native_cli" ]]; then
            if inir_native_cli snapshot create "$SNAPSHOTS_DIR" "$XDG_CONFIG_HOME" "$INIR_CONFIG_DIR" \
                "${XDG_STATE_HOME:-$HOME/.local/state}" "${XDG_DATA_HOME:-$HOME/.local/share}" "$(_prebuilt_pins)" \
                "${INIR_SNAPSHOT_CLI_BEFORE:-$native_cli}" "${HUB_PREPARED_REGISTRY:-}" \
                "$commit_before" "$version_before" "$reason" "$description" "$commit_after" "$MAX_SNAPSHOTS"; then
                return 0
            else native_status=$?; fi
            [[ "$native_status" == 127 ]] || return "$native_status"
        fi
    fi
    snapshot_id="$(date +%Y%m%d-%H%M%S-%N)-$commit_before"
    snapshot_dir="$SNAPSHOTS_DIR/$snapshot_id"
    mkdir -p "$SNAPSHOTS_DIR" || return 1
    staging="$(mktemp -d "$SNAPSHOTS_DIR/.snapshot-XXXXXXXX")" || return 1
    trap '[[ -n "$staging" && "$staging" == "$SNAPSHOTS_DIR"/.snapshot-* ]] && rm -rf -- "$staging"' EXIT

    if [[ -d "$XDG_CONFIG_HOME/quickshell/inir" ]]; then
        rsync -a "$XDG_CONFIG_HOME/quickshell/inir/" "$staging/inir/" || return 1
    elif [[ -d "$XDG_CONFIG_HOME/quickshell/ii" ]]; then
        rsync -a --exclude='.ii-manifest' "$XDG_CONFIG_HOME/quickshell/ii/" "$staging/ii/" || return 1
    else
        log_error "No installed runtime to snapshot"
        return 1
    fi

    # The same Hub lock protects registry and every managed package, including data
    # items outside the plugin store. Do not publish a partial snapshot on failure.
    local hub_installed="${XDG_STATE_HOME:-$HOME/.local/state}/inir/hub/installed.json"
    local cli
    cli="$(inir_cli_binary_path 2>/dev/null)" || cli=""
    if [[ -n "$cli" ]]; then
        local expect=()
        [[ -z "${HUB_PREPARED_REGISTRY:-}" ]] || expect=(--expect "$HUB_PREPARED_REGISTRY")
        INIR_HUB_FROM_SHELL=1 "$cli" hub checkpoint "$staging/hub" "${expect[@]}" >/dev/null || return 1
    elif [[ -e "$hub_installed" ]]; then
        log_error "The Hub registry cannot be backed up without its CLI"
        return 1
    fi

    if [[ -f "$INIR_CONFIG_DIR/config.json" ]]; then
        cp "$INIR_CONFIG_DIR/config.json" "$staging/" || return 1
    fi
    if [[ -f "$INIR_CONFIG_DIR/version" ]]; then
        cp "$INIR_CONFIG_DIR/version" "$staging/installed-version-legacy" || return 1
    fi
    if [[ -f "$INIR_CONFIG_DIR/version.json" ]]; then
        cp "$INIR_CONFIG_DIR/version.json" "$staging/installed-version.json" || return 1
    fi
    if [[ -f "$XDG_CONFIG_HOME/niri/config.kdl" ]]; then
        cp "$XDG_CONFIG_HOME/niri/config.kdl" "$staging/niri-config.kdl" || return 1
    fi
    if [[ -d "$XDG_CONFIG_HOME/niri/config.d" ]]; then
        cp -a "$XDG_CONFIG_HOME/niri/config.d" "$staging/niri-config.d" || return 1
    fi
    prebuilt_links > "$staging/prebuilt-links" || return 1
    local desktop_items_state="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/desktop-items.json"
    if [[ -f "$desktop_items_state" ]]; then
        cp "$desktop_items_state" "$staging/desktop-items.json" || return 1
    fi
    # Retain the actual executable, not the mutable current symlink.
    local cli_before="${INIR_SNAPSHOT_CLI_BEFORE:-$cli}"
    if [[ -n "$cli_before" && -f "$cli_before" ]]; then
        cp -L --reflink=auto "$cli_before" "$staging/inir-cli" || return 1
        chmod 0755 "$staging/inir-cli" || return 1
    fi
    jq -n --arg id "$snapshot_id" --arg date "$(date -Iseconds)" --arg before "$commit_before" \
        --arg after "${commit_after:-pending}" --arg version "$version_before" --arg reason "$reason" \
        --arg description "${description:-Auto snapshot before $reason}" \
        '{schema:2,id:$id,created_at:$date,commit_before:$before,commit_after:$after,version_before:$version,reason:$reason,description:$description}' \
        > "$staging/snapshot.json" || return 1
    mv -T "$staging" "$snapshot_dir" || return 1
    staging=""
    cleanup_old_snapshots >&2
    printf '%s\n' "$snapshot_id"
)

###############################################################################
# List snapshots
###############################################################################
list_snapshots() {
    if declare -F inir_native_cli >/dev/null; then
        local native_status
        if inir_native_cli snapshot list "$SNAPSHOTS_DIR"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    [[ ! -d "$SNAPSHOTS_DIR" ]] && return
    
    for dir in $(ls -1t "$SNAPSHOTS_DIR" 2>/dev/null); do
        local meta="${SNAPSHOTS_DIR}/${dir}/snapshot.json"
        [[ -f "$meta" ]] && echo "$dir"
    done
}

show_snapshots() {
    local snapshots=($(list_snapshots))
    
    if [[ ${#snapshots[@]} -eq 0 ]]; then
        echo -e "${STY_YELLOW}No snapshots found${STY_RST}"
        return 1
    fi
    
    echo -e "${STY_CYAN}${STY_BOLD}Available Snapshots${STY_RST}"
    echo ""
    
    local i=1
    for snap in "${snapshots[@]}"; do
        local meta="${SNAPSHOTS_DIR}/${snap}/snapshot.json"
        if [[ -f "$meta" ]] && command -v jq &>/dev/null; then
            local date=$(jq -r '.created_at' "$meta" | cut -d'T' -f1,2 | tr 'T' ' ')
            local commit=$(jq -r '.commit_before' "$meta")
            local reason=$(jq -r '.reason' "$meta")
            local desc=$(jq -r '.description' "$meta")
            echo -e "  ${STY_BOLD}[$i]${STY_RST} ${date} (${commit}) - ${reason}"
            echo -e "      ${STY_FAINT}${desc}${STY_RST}"
        else
            echo -e "  ${STY_BOLD}[$i]${STY_RST} ${snap}"
        fi
        ((i++))
    done
    echo ""
}

###############################################################################
# Restore snapshot
###############################################################################
# auto=true is the update undoing itself: the checkout stays where it is (never reset someone's clone)
# and the caller restarts the shell and checks it loaded.
restore_snapshot() {
    local snapshot_id="$1" auto="${2:-false}" verify="${3:-false}"
    [[ "$snapshot_id" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]] || { log_error "Invalid snapshot id"; return 1; }
    local snapshot_dir="${SNAPSHOTS_DIR}/${snapshot_id}"
    local installed_strategy
    installed_strategy=$(get_installed_update_strategy)

    if [[ "$installed_strategy" == "package-manager" && "$auto" != true ]]; then
        log_error "Snapshot rollback is unavailable for package-managed installs"
        local update_hint
        update_hint=$(get_installed_package_update_hint)
        [[ -n "$update_hint" ]] && tui_info "Use your package manager for shell payload changes: $update_hint"
        return 1
    fi
    
    if [[ ! -d "$snapshot_dir" ]]; then
        log_error "Snapshot not found: $snapshot_id; pick one with: ./setup rollback"
        return 1
    fi
    
    local meta="${snapshot_dir}/snapshot.json"
    local commit_before="" schema
    [[ -f "$meta" ]] && jq -e 'type == "object" and (.version_before|type == "string")' "$meta" >/dev/null || {
        log_error "Snapshot metadata is missing or invalid"; return 1;
    }
    commit_before="$(jq -r '.commit_before // "unknown"' "$meta")"
    schema="$(jq -r '.schema // 1' "$meta")"
    # Complete schema-2 snapshots have a native checkpoint and saved version
    # record. Older snapshot shapes keep their historical reader. A failure
    # from the native owner must never start a second restore.
    if [[ "$schema" == 2 && ( "$(jq -r '.native_restore // false' "$meta")" == true ||
          ( -d "$snapshot_dir/hub" && -f "$snapshot_dir/installed-version.json" ) ) ]] &&
        declare -F inir_native_cli >/dev/null; then
        local native_status native_expect="" native_cli_dest=""
        [[ "$auto" != true ]] || native_expect="${HUB_INSTALLED_REGISTRY:-}"
        if [[ "${INIR_FETCH_CLI:-1}" == 1 && -z "${INIR_CLI:-}" ]]; then
            native_cli_dest="${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}/inir"
        fi
        if [[ "$verify" == true ]]; then
            if inir_native_cli snapshot-restore-verified "$SNAPSHOTS_DIR" "$snapshot_id" "$XDG_CONFIG_HOME" "$INIR_CONFIG_DIR" \
                "${XDG_STATE_HOME:-$HOME/.local/state}" "${XDG_DATA_HOME:-$HOME/.local/share}" "$(_prebuilt_pins)" \
                "${XDG_BIN_HOME:-$HOME/.local/bin}" "$REPO_ROOT" "$native_expect" "$auto" "$native_cli_dest"; then
                return 0
            else native_status=$?; fi
            [[ "$native_status" == 127 ]] || return "$native_status"
        fi
        if inir_native_cli snapshot-restore "$SNAPSHOTS_DIR" "$snapshot_id" "$XDG_CONFIG_HOME" "$INIR_CONFIG_DIR" \
            "${XDG_STATE_HOME:-$HOME/.local/state}" "${XDG_DATA_HOME:-$HOME/.local/share}" "$(_prebuilt_pins)" \
            "${XDG_BIN_HOME:-$HOME/.local/bin}" "$REPO_ROOT" "$native_expect" "$auto" "$native_cli_dest"; then
            if [[ "$verify" == true ]]; then restart_shell_and_verify 30 >/dev/null; return; fi
            return 0
        else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local backup_runtime="$snapshot_dir/inir"
    [[ -d "$backup_runtime" ]] || backup_runtime="$snapshot_dir/ii"
    [[ -f "$backup_runtime/scripts/inir" ]] || { log_error "Snapshot runtime is incomplete"; return 1; }
    # Never rsync --delete through a symlink to someone's development checkout.
    if [[ -L "$XDG_CONFIG_HOME/quickshell/inir" ]]; then
        log_error "Rollback refuses to overwrite a linked runtime checkout"
        return 1
    fi
    if [[ -f "$snapshot_dir/prebuilt-links" ]]; then
        prebuilt_validate_links "$snapshot_dir/prebuilt-links" || return 1
    fi
    local cli=""
    if [[ -d "$snapshot_dir/hub" ]]; then
        cli="$(inir_cli_binary_path 2>/dev/null)" || { log_error "Hub rollback needs the inir CLI"; return 1; }
    elif [[ "$schema" == 2 && -f "$snapshot_dir/hub-installed.json" ]]; then
        log_error "Snapshot has an incomplete Hub checkpoint"
        return 1
    fi
    # Old snapshots did not keep data items. Refuse to restore their registry over
    # a changed data package rather than manufacture a matching record.
    if [[ -f "$snapshot_dir/hub-installed.json" ]]; then
        local current_hub="${XDG_STATE_HOME:-$HOME/.local/state}/inir/hub/installed.json"
        if [[ -f "$current_hub" ]] && ! jq -e -s '
            def data: (.items // {} | with_entries(select(.value.kind != "family" and .value.kind != "component" and .value.kind != "design")));
            (.[0]|data) == (.[1]|data)
        ' "$snapshot_dir/hub-installed.json" "$current_hub" >/dev/null; then
            log_error "This legacy snapshot lacks the changed Hub data packages; restore refused"
            return 1
        fi
    fi
    
    echo -e "${STY_CYAN}Restoring snapshot: ${snapshot_id}${STY_RST}"
    
    # Stop through the runtime launcher so a supervisor cannot respawn the shell
    # while the snapshot files are being restored.
    local runtime_target="${XDG_CONFIG_HOME}/quickshell/inir"
    local runtime_launcher="${runtime_target}/scripts/inir"
    local bin_launcher="${XDG_BIN_HOME:-$HOME/.local/bin}/inir"
    local service_unit="$XDG_CONFIG_HOME/systemd/user/inir.service"
    local service_before="" service_tmp
    # Only restore a regular unit that exactly matches the currently installed
    # payload. Leave personal units, masks, symlinks and drop-ins alone.
    if [[ -f "$service_unit" && ! -L "$service_unit" &&
          -f "$runtime_target/assets/systemd/inir.service" &&
          -f "$backup_runtime/assets/systemd/inir.service" ]] &&
        cmp -s "$service_unit" <(render_inir_user_service "$runtime_target/assets/systemd/inir.service" "$bin_launcher"); then
        service_before="$(sha256sum < "$service_unit")" || return 1
    fi
    if [[ ! -f "$runtime_launcher" ]]; then
        log_error "Runtime launcher not found: ${runtime_launcher}; restore it with: ./setup install"
        return 1
    fi
    if ! bash "$runtime_launcher" stop -c "$runtime_target"; then
        log_error "Could not stop the shell before restoring the snapshot; stop it with: systemctl --user stop inir.service, then ./setup rollback"
        return 1
    fi
    
    # Restore the whole managed Hub set before replacing the base. The CLI's journal
    # makes this step recoverable; no raw registry overwrite for new snapshots.
    if [[ -n "$cli" ]]; then
        local expect=()
        if [[ "$auto" == true && -n "${HUB_INSTALLED_REGISTRY:-}" ]]; then
            expect=(--expect "$HUB_INSTALLED_REGISTRY")
        fi
        if ! INIR_HUB_FROM_SHELL=1 "$cli" hub restore-checkpoint "$snapshot_dir/hub" "${expect[@]}" >/dev/null; then
            log_error "Hub checkpoint could not be restored; the base was not replaced"
            [[ "$auto" == true ]] || bash "$runtime_launcher" restart -c "$runtime_target" || true
            return 1
        fi
    fi
    # Restore QML code
    if [[ -d "${snapshot_dir}/inir" ]]; then
        log_info "Restoring QML code..."
        rsync -a --checksum --delete "${snapshot_dir}/inir/" "${XDG_CONFIG_HOME}/quickshell/inir/" || return 1
    elif [[ -d "${snapshot_dir}/ii" ]]; then
        log_info "Restoring QML code..."
        rsync -a --checksum --delete "${snapshot_dir}/ii/" "${XDG_CONFIG_HOME}/quickshell/inir/" || return 1
    fi

    if [[ -d "${snapshot_dir}/plugins" ]]; then
        log_info "Restoring hub plugins..."
        local plugins_dir="${XDG_DATA_HOME:-$HOME/.local/share}/inir/plugins"
        local hub_state="${XDG_STATE_HOME:-$HOME/.local/state}/inir/hub"
        mkdir -p "$plugins_dir"
        rsync -a --checksum --delete "${snapshot_dir}/plugins/" "${plugins_dir}/" || return 1
        if [[ -f "${snapshot_dir}/hub-installed.json" ]]; then
            mkdir -p "$hub_state"
            cp "${snapshot_dir}/hub-installed.json" "${hub_state}/installed.json" || return 1
        fi
    fi

    # ~/.local/bin/inir is a copy of the runtime's own launcher: it goes back with it
    if [[ -f "$bin_launcher" && ! -L "$bin_launcher" && -f "$runtime_launcher" ]]; then
        install -m 0755 "$runtime_launcher" "$bin_launcher" || return 1
    fi

    if [[ -n "$service_before" && -f "$service_unit" && ! -L "$service_unit" &&
          "$(sha256sum < "$service_unit")" == "$service_before" ]]; then
        service_tmp="$(mktemp "${service_unit}.rollback.XXXXXXXX")" || return 1
        if ! render_inir_user_service "$runtime_target/assets/systemd/inir.service" "$bin_launcher" > "$service_tmp" ||
            ! chmod --reference="$service_unit" "$service_tmp" ||
            ! mv -T "$service_tmp" "$service_unit"; then
            rm -f -- "$service_tmp"
            log_error "Could not restore the managed inir.service"
            return 1
        fi
        if has_usable_systemd_user_manager; then
            systemctl --user daemon-reload || return 1
        fi
    fi

    # Restore user config
    if [[ -f "${snapshot_dir}/config.json" ]]; then
        log_info "Restoring user config..."
        mkdir -p "${INIR_CONFIG_DIR}"
        cp "${snapshot_dir}/config.json" "${INIR_CONFIG_DIR}/" || return 1
    fi
    
    # Restore niri config
    if [[ -f "${snapshot_dir}/niri-config.kdl" ]]; then
        log_info "Restoring niri config..."
        mkdir -p "$XDG_CONFIG_HOME/niri" || return 1
        cp "${snapshot_dir}/niri-config.kdl" "${XDG_CONFIG_HOME}/niri/config.kdl" || return 1
    fi
    if [[ -d "${snapshot_dir}/niri-config.d" ]]; then
        mkdir -p "${XDG_CONFIG_HOME}/niri/config.d"
        rsync -a --delete "${snapshot_dir}/niri-config.d/" "${XDG_CONFIG_HOME}/niri/config.d/" || return 1
    fi
    
    prebuilt_restore_links "${snapshot_dir}/prebuilt-links" || return 1


    if [[ -f "${snapshot_dir}/desktop-items.json" ]]; then
        log_info "Restoring managed desktop items..."
        mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user"
        cp "${snapshot_dir}/desktop-items.json" \
            "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/desktop-items.json" || return 1
    fi
    
    # A snapshot restores the installed copy, not the person's Git checkout.
    # In particular never reset a branch or discard local work during rollback.
    local version
    version="$(jq -r '.version_before // "unknown"' "$meta")"
    if [[ -f "$snapshot_dir/installed-version.json" ]]; then
        mkdir -p "$INIR_CONFIG_DIR" || return 1
        cp "$snapshot_dir/installed-version.json" "$INIR_CONFIG_DIR/version.json" || return 1
        if [[ -f "$snapshot_dir/installed-version-legacy" ]]; then
            cp "$snapshot_dir/installed-version-legacy" "$INIR_CONFIG_DIR/version" || return 1
        fi
    else
        set_installed_version "$version" "$commit_before" "rollback" || return 1
    fi
    # Use the new CLI for journal recovery, then restore the prior installed binary.
    if [[ -f "$snapshot_dir/inir-cli" && "${INIR_FETCH_CLI:-1}" == 1 && -z "${INIR_CLI:-}" ]]; then
        local cli_dest="${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}"
        mkdir -p "$cli_dest" || return 1
        local cli_tmp
        cli_tmp="$(mktemp "$cli_dest/.inir-rollback-XXXXXXXX")" || return 1
        if ! install -m 0755 "$snapshot_dir/inir-cli" "$cli_tmp" || ! mv -Tf "$cli_tmp" "$cli_dest/inir"; then
            rm -f "$cli_tmp"; return 1
        fi
    fi
    if [[ "$auto" == true ]]; then
        if [[ "$verify" == true ]]; then restart_shell_and_verify 30 >/dev/null; return; fi
        return 0
    fi

    # Restart shell (only if we have access to the session)
    if [[ -n "$NIRI_SOCKET" ]] || [[ -n "$WAYLAND_DISPLAY" ]]; then
        log_info "Restarting shell..."
        if [[ ! -f "$runtime_launcher" ]]; then
            tui_warn "Snapshot restored, but its runtime launcher is missing"
            tui_info "Run: inir doctor"
        elif bash "$runtime_launcher" restart -c "$runtime_target"; then
            tui_success "Snapshot restored and shell restarted"
        else
            tui_warn "Snapshot restored, but the shell did not restart cleanly"
            tui_info "Run: inir logs"
            return 1
        fi
    else
        tui_warn "Not in graphical session - shell restart skipped"
        tui_info "Run: inir start (in your Niri session)"
        tui_success "Snapshot restored"
    fi
}

# The snapshot this update took before pulling (its commit_after is the checkout now), restored in place
# and the shell restarted on it: 0 only when the old version loaded again.
restore_update_snapshot() {
    if [[ -n "${1:-}" ]]; then
        restore_snapshot "$1" true true
        return
    fi
    local head snap after
    head=$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null) || return 1
    for snap in $(list_snapshots); do
        [[ "$(jq -r '.reason' "${SNAPSHOTS_DIR}/${snap}/snapshot.json" 2>/dev/null)" == update ]] || continue
        after=$(jq -r '.commit_after' "${SNAPSHOTS_DIR}/${snap}/snapshot.json" 2>/dev/null)
        [[ "$(git -C "$REPO_ROOT" rev-parse -q --verify "${after}^{commit}" 2>/dev/null)" == "$head" ]] || return 1
        restore_snapshot "$snap" true true
        return
    done
    return 1
}

###############################################################################
# Interactive rollback
###############################################################################
run_rollback() {
    local installed_strategy
    installed_strategy=$(get_installed_update_strategy)

    if [[ "$installed_strategy" == "package-manager" ]]; then
        echo ""
        tui_warn "Rollback snapshots are only available for repo-managed update flows"
        local update_hint
        update_hint=$(get_installed_package_update_hint)
        [[ -n "$update_hint" ]] && tui_info "Use your package manager for shell payload changes: $update_hint"
        return 1
    fi

    if [[ "${INIR_CLI_DELEGATED:-}" == 1 && -n "${INIR_LEGACY_ROLLBACK_SNAPSHOT:-}" ]]; then
        restore_snapshot "$INIR_LEGACY_ROLLBACK_SNAPSHOT"
        return $?
    fi

    local native_rc=0
    [[ "${assume_yes:-false}" == true ]] && set -- "$@" -y
    inir_native_cli rollback "$@" || native_rc=$?
    [[ $native_rc == 127 ]] || return "$native_rc"

    local snapshots=($(list_snapshots))
    
    if [[ ${#snapshots[@]} -eq 0 ]]; then
        tui_warn "No snapshots available"
        tui_info "Snapshots are created automatically before updates"
        return 1
    fi
    
    echo ""
    tui_title "Available Snapshots"
    echo ""
    
    # Build options array with details
    local options=()
    local i=1
    for snap in "${snapshots[@]}"; do
        local meta="${SNAPSHOTS_DIR}/${snap}/snapshot.json"
        if [[ -f "$meta" ]] && command -v jq &>/dev/null; then
            local date=$(jq -r '.created_at' "$meta" 2>/dev/null | cut -d'T' -f1)
            local time=$(jq -r '.created_at' "$meta" 2>/dev/null | cut -d'T' -f2 | cut -d'-' -f1 | cut -d'+' -f1)
            local commit=$(jq -r '.commit_before' "$meta" 2>/dev/null)
            local reason=$(jq -r '.reason' "$meta" 2>/dev/null)
            options+=("$date $time - $reason ($commit)")
        else
            options+=("$snap")
        fi
        ((i++))
    done
    options+=("Cancel")
    
    local choice
    if $HAS_GUM; then
        choice=$(gum choose --header "Select snapshot to restore:" "${options[@]}")
    else
        echo "Select snapshot to restore:"
        select c in "${options[@]}"; do
            choice="$c"
            break
        done
    fi
    
    [[ "$choice" == "Cancel" || -z "$choice" ]] && return 0
    
    # Find the index of the selected option
    local idx=-1
    for ((i=0; i<${#options[@]}; i++)); do
        if [[ "${options[$i]}" == "$choice" ]]; then
            idx=$i
            break
        fi
    done
    
    if [[ $idx -ge 0 && $idx -lt ${#snapshots[@]} ]]; then
        local snapshot_id="${snapshots[$idx]}"
        local meta="${SNAPSHOTS_DIR}/${snapshot_id}/snapshot.json"
        
        echo ""
        tui_warn "This will restore your system to:"
        if [[ -f "$meta" ]] && command -v jq &>/dev/null; then
            tui_status_line "Commit:" "$(jq -r '.commit_before' "$meta")" ""
            tui_status_line "Reason:" "$(jq -r '.reason' "$meta")" ""
            tui_status_line "Date:" "$(jq -r '.created_at' "$meta" | cut -d'T' -f1)" ""
        fi
        echo ""
        
        # under -y the pick above is the go-ahead
        if ! $ask || tui_confirm "Continue with rollback?" "no"; then
            restore_snapshot "$snapshot_id"
        else
            echo "Cancelled."
        fi
    else
        tui_error "Invalid selection"
    fi
}

###############################################################################
# Cleanup
###############################################################################
cleanup_old_snapshots() {
    [[ ! -d "$SNAPSHOTS_DIR" ]] && return
    
    local snapshots=($(list_snapshots))
    local count=${#snapshots[@]}
    
    if [[ $count -gt $MAX_SNAPSHOTS ]]; then
        local to_delete=$((count - MAX_SNAPSHOTS))
        for snap in "${snapshots[@]: -$to_delete}"; do
            rm -rf "${SNAPSHOTS_DIR}/${snap}"
        done
    fi
}

###############################################################################
# Check remote for updates
###############################################################################
get_update_tracking_branch() {
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update branch "$REPO_ROOT"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local branch=$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null)
    [[ -z "$branch" || "$branch" == "HEAD" ]] && branch="main"
    printf '%s' "$branch"
}

repo_worktree_is_clean() {
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update clean "$REPO_ROOT"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    [[ -e "${REPO_ROOT}/.git" ]] || return 1
    [[ -z "$(git -C "$REPO_ROOT" status --porcelain --untracked-files=normal 2>/dev/null)" ]]
}

get_previous_remote_tip() {
    local branch="${1:-$(get_update_tracking_branch)}"
    git -C "$REPO_ROOT" rev-parse "refs/remotes/origin/${branch}@{1}" 2>/dev/null
}

repo_checkout_matches_rewritten_remote_history() {
    # Realignment is allowed only when HEAD is still part of the last recorded
    # origin/<branch> lineage. A clean worktree is not enough: local commits also
    # make `git status` clean, and must never be discarded by a recovery command.
    local branch="${1:-$(get_update_tracking_branch)}"
    local current_branch remote previous_remote

    current_branch="$(git -C "$REPO_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null)" || return 1
    [[ "$current_branch" == "$branch" ]] || return 1

    remote="origin/${branch}"
    previous_remote="$(get_previous_remote_tip "$branch")" || return 1
    git -C "$REPO_ROOT" merge-base --is-ancestor HEAD "$previous_remote" >/dev/null 2>&1 || return 1
    git -C "$REPO_ROOT" merge-base --is-ancestor "$previous_remote" "$remote" >/dev/null 2>&1 && return 1
    return 0
}

is_upstream_rewrite_divergence() {
    # Automatic recovery additionally requires Git to have recorded the latest
    # remote movement as a forced update. Manual --realign may relax that label,
    # but it still uses repo_checkout_matches_rewritten_remote_history() and can
    # never erase branch-visible local commits or a detached checkout.
    local branch="${1:-$(get_update_tracking_branch)}"
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update rewrite "$REPO_ROOT" "$branch"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local reflog_subject

    reflog_subject="$(git -C "$REPO_ROOT" reflog show -1 --format='%gs' "refs/remotes/origin/${branch}" 2>/dev/null || true)"
    [[ "$reflog_subject" == *"forced-update"* ]] || return 1
    repo_checkout_matches_rewritten_remote_history "$branch"
}

create_repo_recovery_ref() {
    local branch="${1:-$(get_update_tracking_branch)}"
    local stamp sha ref
    stamp="$(date +%Y%m%d-%H%M%S)"
    sha="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null)" || return 1
    ref="refs/inir/recovery/${branch}-${stamp}-${sha:0:8}"
    git -C "$REPO_ROOT" update-ref "$ref" "$sha" || return 1
    printf '%s' "$ref"
}

realign_repo_to_remote() {
    local branch="${1:-$(get_update_tracking_branch)}"
    local remote="origin/${branch}"
    local recovery_ref
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if recovery_ref="$(inir_native_cli repository-update realign "$REPO_ROOT" "$branch")"; then
            INIR_REPO_RECOVERY_REF="$recovery_ref"
            return 0
        else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi

    git -C "$REPO_ROOT" rev-parse --verify "$remote" >/dev/null 2>&1 || return 2
    repo_worktree_is_clean || return 3
    repo_checkout_matches_rewritten_remote_history "$branch" || return 6
    recovery_ref="$(create_repo_recovery_ref "$branch")" || return 4
    git -C "$REPO_ROOT" reset --hard "$remote" >/dev/null 2>&1 || return 5
    INIR_REPO_RECOVERY_REF="$recovery_ref"
    return 0
}

show_repo_realign_guidance() {
    local branch="${1:-$(get_update_tracking_branch)}"
    tui_info "Recovery check: inir update --realign"
    tui_dim "  iNiR realigns only a clean ${branch} checkout that Git can prove still belongs to the previous origin/${branch} history."
    tui_dim "  Stash uncommitted changes first. Local commits and detached checkouts are never reset by this recovery path."
}

check_remote_updates() {
    # Returns:
    #   0 = remote ahead (safe fast-forward pull available)
    #   1 = up to date
    #   2 = error (offline/no git/no tracked remote branch)
    #   3 = local ahead of remote
    #   4 = diverged
    if [[ ! -e "${REPO_ROOT}/.git" ]]; then
        return 2
    fi
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update check "$REPO_ROOT"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi

    if ! git -C "$REPO_ROOT" fetch origin --quiet 2>/dev/null; then
        return 2
    fi

    local branch
    branch="$(get_update_tracking_branch)"

    local counts
    counts="$(git -C "$REPO_ROOT" rev-list --left-right --count "HEAD...origin/${branch}" 2>/dev/null)" || return 2

    local local_only=0
    local remote_only=0
    read -r local_only remote_only <<< "$counts"

    if [[ "$local_only" -eq 0 && "$remote_only" -eq 0 ]]; then
        return 1
    fi
    if [[ "$local_only" -eq 0 ]]; then
        return 0
    fi
    if [[ "$remote_only" -eq 0 ]]; then
        return 3
    fi

    return 4
}

_repository_update_log() {
    local direction="$1" branch="$2" native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update "$direction" "$REPO_ROOT" "$branch"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    if [[ "$direction" == incoming ]]; then
        git -C "$REPO_ROOT" log --oneline -10 "HEAD..origin/$branch" 2>/dev/null
    else
        git -C "$REPO_ROOT" log --oneline -10 "origin/$branch..HEAD" 2>/dev/null
    fi
}

pull_repo_update() {
    local branch="$1" native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update pull "$REPO_ROOT" "$branch"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    LC_ALL=C git -C "$REPO_ROOT" pull --ff-only origin "$branch"
}

show_pending_commits() {
    local branch
    branch="$(get_update_tracking_branch)"
    local remote="origin/${branch}"
    
    echo -e "${STY_CYAN}New commits available:${STY_RST}"
    echo ""
    _repository_update_log incoming "$branch" | while read -r line; do
        echo -e "  ${STY_GREEN}+${STY_RST} $line"
    done
    echo ""
}

show_local_ahead_commits() {
    local branch
    branch="$(get_update_tracking_branch)"
    local remote="origin/${branch}"

    echo -e "${STY_CYAN}Local commits not on ${remote}:${STY_RST}"
    echo ""
    _repository_update_log outgoing "$branch" | while read -r line; do
        echo -e "  ${STY_YELLOW}-${STY_RST} $line"
    done
    echo ""
}

show_diverged_commits() {
    local branch
    branch="$(get_update_tracking_branch)"
    local remote="origin/${branch}"

    echo -e "${STY_CYAN}${remote} has commits this checkout does not:${STY_RST}"
    echo ""
    _repository_update_log incoming "$branch" | while read -r line; do
        echo -e "  ${STY_GREEN}+${STY_RST} $line"
    done
    echo ""
    echo -e "${STY_CYAN}This checkout has commits not on ${remote}:${STY_RST}"
    echo ""
    _repository_update_log outgoing "$branch" | while read -r line; do
        echo -e "  ${STY_YELLOW}-${STY_RST} $line"
    done
    echo ""
}

get_remote_commit() {
    local native_status
    if declare -F inir_native_cli >/dev/null; then
        if inir_native_cli repository-update remote-commit "$REPO_ROOT"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local branch
    branch="$(get_update_tracking_branch)"
    git -C "$REPO_ROOT" rev-parse --short "origin/${branch}" 2>/dev/null || echo "unknown"
}
