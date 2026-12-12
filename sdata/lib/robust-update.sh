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
    inir_native_cli runtime-maintenance reconcile "$1" "$2"
}

# Generate manifest of all files that should exist in the installation
# v2 format includes checksums for code files to detect user modifications
generate_manifest() {
    inir_native_cli runtime-maintenance write "$1" "$2"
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
        return 0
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
    inir_native_cli restart-verify "${1:-30}"
}

#####################################################################################
# Orphan Cleanup
#####################################################################################
