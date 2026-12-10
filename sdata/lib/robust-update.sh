# Robust update system for iNiR
# This script is meant to be sourced.

# shellcheck shell=bash

source "$(dirname "${BASH_SOURCE[0]}")/runtime-payload.sh"

#####################################################################################
# Configuration
#####################################################################################
II_TARGET="${XDG_CONFIG_HOME}/quickshell/inir"
II_BACKUP_DIR="${XDG_STATE_HOME}/quickshell/backups"
II_MANIFEST_FILE="${II_TARGET}/.inir-manifest"

#####################################################################################
# Manifest Management
#####################################################################################

# Install and reinstall use the same validated payload as the updater. Do not
# advertise a new manifest or ledger entries after a failed transfer.
install_runtime_payload() (
    set -o pipefail
    local source="$1" target="$2" reinstall="${3:-false}" dest transfers
    [[ ! -L "$target" ]] || { log_error "Runtime destination is a separate symbolic link; refusing to replace it"; return 1; }
    mkdir -p -- "$target" || return 1
    dest=$(realpath -e -- "$target") || return 1
    if [[ "$reinstall" == true ]]; then
        log_info "Creating backup before reinstall..."
        create_update_backup "$target" >/dev/null || return 1
    fi
    transfers=$(mktemp) || return 1
    trap 'rm -f -- "$transfers"' EXIT
    runtime_payload copy --root "$source" --target "$target" --delete --out-format='%i %n' > "$transfers" || return 1
    if [[ "$reinstall" == true ]]; then
        reconcile_runtime_manifest "$source" "$target" || return 1
    else
        generate_manifest "$source" "$target/.inir-manifest" || return 1
    fi
    mkdir -p -- "$(dirname -- "$INSTALLED_LISTFILE")" || return 1
    awk -v d="$dest" '$1 ~ /^>/{ sub(/^[^ ]+ /, ""); print d "/" $0 }' "$transfers" >> "$INSTALLED_LISTFILE"
)

reconcile_runtime_manifest() {
    local source="$1" target="$2" native_status
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PAYLOAD_LEGACY:-}" ]]; then
        if inir_native_cli runtime-maintenance reconcile "$source" "$target"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    generate_manifest "$source" "$target/.inir-manifest" && cleanup_orphans "$target" "$target/.inir-manifest"
}

# Generate manifest of all files that should exist in the installation
# v2 format includes checksums for code files to detect user modifications
generate_manifest() {
    local repo_root="$1"
    local manifest_file="$2"
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PAYLOAD_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-maintenance write "$repo_root" "$manifest_file"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local commit
    commit=$(git -C "$repo_root" rev-parse --short HEAD 2>/dev/null || echo "unknown")
    local entries
    entries=$(mktemp) || return
    if ! runtime_payload manifest --root "$repo_root" > "$entries"; then
        rm -f "$entries"
        return 1
    fi
    {
        echo "# inir-manifest v2"
        echo "# generated: $(date -Iseconds)"
        echo "# commit: $commit"
        cat "$entries"
    } > "$manifest_file"
    local result=$?
    rm -f "$entries"
    return "$result"
}

# Get list of files that exist in target but not in manifest (orphans)
# Handles both v1 (path only) and v2 (path:checksum) manifest formats
get_orphan_files() {
    local target_dir="$1"
    local manifest_file="$2"
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PAYLOAD_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-maintenance orphans "$REPO_ROOT" "$target_dir" "$manifest_file"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local runtime_root_manifest="${REPO_ROOT}/sdata/runtime-root-files.txt"
    local runtime_dirs_manifest="${REPO_ROOT}/sdata/runtime-payload-dirs.txt"

    if [[ ! -f "$manifest_file" ]]; then
        return 0
    fi

    # Get current files in target (excluding hidden, backups, and non-tracked dirs)
    local current_files
    current_files=$(mktemp) || return

    if ! (
      set -o pipefail
      {
        # Root QML files
        find "$target_dir" -maxdepth 1 -name "*.qml" -type f -printf "%f\n" 2>/dev/null

        if [[ -f "$runtime_root_manifest" ]]; then
            while IFS= read -r runtime_file; do
                [[ -n "$runtime_file" ]] || continue
                [[ -f "$target_dir/$runtime_file" ]] && echo "$runtime_file"
            done < "$runtime_root_manifest"
        fi

        if [[ -f "$runtime_dirs_manifest" ]]; then
            while IFS= read -r dir; do
                [[ -n "$dir" ]] || continue
                if [[ -d "$target_dir/$dir" ]]; then
                    find "$target_dir/$dir" -type f ! -name 'AGENTS.md' -printf "$dir/%P\n" 2>/dev/null
                fi
            done < "$runtime_dirs_manifest"
        fi

    } | runtime_payload filter-installed --root "$REPO_ROOT" | sort -u > "$current_files"
    ); then
        rm -f "$current_files"
        return 1
    fi

    # Extract just paths from manifest (handles both v1 and v2 formats)
    local manifest_paths
    manifest_paths=$(mktemp)
    grep -v "^#" "$manifest_file" | cut -d: -f1 | sort -u > "$manifest_paths"

    # Find files in current but not in manifest
    comm -23 "$current_files" "$manifest_paths"

    rm -f "$current_files" "$manifest_paths"
}

#####################################################################################
#####################################################################################

create_update_backup() (
    local target_dir="$1" staging pointer backup_path
    mkdir -p -- "$II_BACKUP_DIR" || return 1
    staging=$(mktemp -d "$II_BACKUP_DIR/.pre-update.XXXXXXXX") || return 1
    pointer=$(mktemp "$II_BACKUP_DIR/.last-backup.XXXXXXXX") || { rmdir -- "$staging"; return 1; }
    trap 'rm -rf -- "$staging"; rm -f -- "$pointer"' EXIT
    backup_path="$II_BACKUP_DIR/pre-update-$(date +%Y%m%d-%H%M%S)-${staging##*.}"
    # A failed copy must neither become a rollback point nor prune good backups.
    rsync -a --exclude='/.git' --exclude='.inir-manifest' "$target_dir/" "$staging/" || return 1
    printf '%s\n' "$backup_path" > "$pointer" || return 1
    mv -T -- "$staging" "$backup_path" || return 1
    mv -fT -- "$pointer" "$II_BACKUP_DIR/.last-backup" || return 1
    cleanup_old_backups "$II_BACKUP_DIR" 5
    printf '%s\n' "$backup_path"
)

cleanup_old_backups() {
    local backup_dir="$1"
    local keep_count="${2:-5}"
    local old
    [[ -d "$backup_dir" ]] || return 0
    ls -1dt "$backup_dir"/pre-update-* 2>/dev/null | tail -n +$((keep_count + 1)) | while IFS= read -r old; do
        rm -rf "$old"
    done
}

#####################################################################################
# Verification
#####################################################################################

# Only enter the verified path if its supervisor and compatible CLI are
# available. Older runit CLIs advertised restart-verify but did not implement it.
inir_supervised_restart_available() {
    if has_usable_systemd_user_manager; then
        systemctl --user cat inir.service >/dev/null 2>&1
    elif [[ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/systemd/private" ]] &&
         [[ -x "${XDG_CONFIG_HOME:-$HOME/.config}/service/inir/run" ]] &&
         command -v sv >/dev/null 2>&1 &&
         sv status "${XDG_CONFIG_HOME:-$HOME/.config}/service/inir" 2>/dev/null | grep -q '^run:'; then
        declare -F inir_native_cli >/dev/null &&
            inir_native_cli restart-verify-runit --probe >/dev/null 2>&1 || return 1
    else
        return 1
    fi
}

# Keep an explicitly disabled runit service disabled, including in the legacy
# launcher branch. Do not infer runit ownership from a broken systemd manager.
inir_restart_disabled() {
    inir_user_service_is_masked && return 0
    [[ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/systemd/private" ]] &&
        { [[ -e "${XDG_CONFIG_HOME:-$HOME/.config}/service/inir/down" ]] ||
          [[ -L "${XDG_CONFIG_HOME:-$HOME/.config}/service/inir/down" ]]; }
}

# Restart inir.service and confirm from its own log that the new files loaded: 0 loaded, 1 failed (errors printed), 2 not confirmed.
# Quickshell 0.3 and qs-rs log "Configuration Loaded", or "Failed to load configuration" followed by why; then the
# base logs "[Plugins] family <id> loading", then "loaded" once the family's panels are up or "failed to load" when a
# part doesn't compile (a shell without panels). A base that never says "loading" (a rollback to v2.33) is taken as
# loaded 15 s after the configuration; one that does is waited for, however slow its panels are.
# The service owns the shell: it is never killed by hand or started twice (KillMode=process keeps this script alive).
restart_shell_and_verify() {
    local timeout="${1:-30}" since out deadline loaded_at=0
    if declare -F inir_native_cli >/dev/null; then
        local native_status
        if inir_native_cli restart-verify "$timeout"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    command -v systemctl >/dev/null 2>&1 && systemctl --user cat inir.service >/dev/null 2>&1 || return 2
    since=$(date +%s)
    # --no-block: the unit is Type=dbus, so a shell that never loads would hold restart until its start timeout
    # a crash loop just before (the version being rolled back) leaves the start limit hit
    systemctl --user reset-failed inir.service >/dev/null 2>&1 || true
    systemctl --user restart --no-block inir.service >/dev/null 2>&1 || return 2
    command -v journalctl >/dev/null 2>&1 || return 2
    deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        out=$(journalctl --user -u inir.service --since "@${since}" -o cat --no-pager 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')
        if grep -q "Failed to load configuration" <<<"$out"; then
            sleep 1
            journalctl --user -u inir.service --since "@${since}" -o cat --no-pager 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' \
                | sed -n '/Failed to load configuration/,$p' | sed '1d; s/^[[:space:]]*[A-Z]*:[[:space:]]*/  /' | head -5
            return 1
        fi
        if grep -q "\[Plugins\] family .* failed to load" <<<"$out"; then
            grep -B3 "\[Plugins\] family .* failed to load" <<<"$out" | sed 's/^[[:space:]]*[A-Z]*:[[:space:]]*/  /' | head -5
            return 1
        fi
        grep -q "\[Plugins\] family .* loaded" <<<"$out" && return 0
        if grep -q "Configuration Loaded" <<<"$out" && ! grep -q "\[Plugins\] family .* loading" <<<"$out"; then
            (( loaded_at )) || loaded_at=$SECONDS
            (( SECONDS - loaded_at >= 15 )) && return 0
        fi
        # a runtime that dies before it loads anything (a crash, a missing library) leaves the unit failed
        if systemctl --user is-failed --quiet inir.service; then
            tail -n 5 <<<"$out" | sed 's/^[[:space:]]*[A-Z]*:[[:space:]]*/  /'
            return 1
        fi
        sleep 1
    done
    return 2
}

#####################################################################################
# Orphan Cleanup
#####################################################################################

# Remove orphan files (files that no longer exist in repo)
cleanup_orphans() {
    local target_dir="$1"
    local manifest_file="$2"
    local dry_run="${3:-false}"
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PAYLOAD_LEGACY:-}" ]]; then
        local native_status native_op=clean
        [[ "$dry_run" != true ]] || native_op=orphans
        if inir_native_cli runtime-maintenance "$native_op" "$REPO_ROOT" "$target_dir" "$manifest_file"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi

    local orphans
    orphans=$(get_orphan_files "$target_dir" "$manifest_file") || return 1

    if [[ -z "$orphans" ]]; then
        log_info "No orphan files found"
        return 0
    fi

    local count
    count=$(echo "$orphans" | wc -l)

    if [[ "$dry_run" == "true" ]]; then
        log_info "Would remove $count orphan file(s):"
        echo "$orphans" | while read -r file; do
            echo "  - $file"
        done
    else
        log_info "Removing $count orphan file(s)..."
        echo "$orphans" | while read -r file; do
            local full_path="$target_dir/$file"
            if [[ -f "$full_path" ]]; then
                rm -f "$full_path"
                log_info "  Removed: $file"
            fi
        done

        # Clean up empty directories
        find "$target_dir/modules" "$target_dir/services" "$target_dir/scripts" \
            -type d -empty -delete 2>/dev/null || true
    fi

    return 0
}
