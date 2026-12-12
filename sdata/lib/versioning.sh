#!/bin/bash
# Versioning system for iNiR
# Tracks installed version, compares with remote, manages updates
# This script is meant to be sourced.

# shellcheck shell=bash

#####################################################################################
# Version Configuration
#####################################################################################
XDG_CONFIG_HOME_RESOLVED="${XDG_CONFIG_HOME:-$HOME/.config}"

CONFIG_DIR_NEW="${XDG_CONFIG_HOME_RESOLVED}/inir"
CONFIG_DIR_LEGACY="${XDG_CONFIG_HOME_RESOLVED}/illogical-impulse"

if [[ -L "$CONFIG_DIR_LEGACY" && -d "$CONFIG_DIR_NEW" ]]; then
    CONFIG_DIR="$CONFIG_DIR_NEW"
elif [[ -d "$CONFIG_DIR_LEGACY" ]]; then
    CONFIG_DIR="$CONFIG_DIR_LEGACY"
elif [[ -d "$CONFIG_DIR_NEW" ]]; then
    CONFIG_DIR="$CONFIG_DIR_NEW"
else
    CONFIG_DIR="$CONFIG_DIR_NEW"
fi

RUNTIME_DIR_USER="${XDG_CONFIG_HOME_RESOLVED}/quickshell/inir"
RUNTIME_DIR_SYSTEM_LOCAL="${INIR_SYSTEM_RUNTIME_DIR_LOCAL:-/usr/local/share/quickshell/inir}"
RUNTIME_DIR_SYSTEM="${INIR_SYSTEM_RUNTIME_DIR:-/usr/share/quickshell/inir}"
LEGACY_RUNTIME_DIR_USER="${XDG_CONFIG_HOME_RESOLVED}/quickshell/ii"
LEGACY_RUNTIME_DIR_SYSTEM_LOCAL="${INIR_LEGACY_SYSTEM_RUNTIME_DIR_LOCAL:-/usr/local/share/quickshell/ii}"
LEGACY_RUNTIME_DIR_SYSTEM="${INIR_LEGACY_SYSTEM_RUNTIME_DIR:-/usr/share/quickshell/ii}"
VERSION_FILE_LOCAL="${CONFIG_DIR}/version.json"
VERSION_FILE_RUNTIME_USER="${RUNTIME_DIR_USER}/version.json"
VERSION_FILE_RUNTIME_SYSTEM_LOCAL="${RUNTIME_DIR_SYSTEM_LOCAL}/version.json"
VERSION_FILE_RUNTIME_SYSTEM="${RUNTIME_DIR_SYSTEM}/version.json"
VERSION_FILE_REPO="${REPO_ROOT}/VERSION"
CHANGELOG_FILE="${REPO_ROOT}/CHANGELOG.md"
GITHUB_REPO="snowarch/inir"
GITHUB_API="https://api.github.com/repos/${GITHUB_REPO}"

# Cache for remote version checks (avoid hammering GitHub)
VERSION_CACHE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/inir/version-cache.json"
VERSION_CACHE_TTL=3600  # 1 hour in seconds

get_runtime_shell_dir() {
    local override="${INIR_RUNTIME_DIR:-}"
    if [[ -n "$override" && -f "$override/shell.qml" ]]; then
        printf '%s' "$override"
        return
    fi

    local candidate
    for candidate in "$RUNTIME_DIR_USER" "$RUNTIME_DIR_SYSTEM_LOCAL" "$RUNTIME_DIR_SYSTEM"; do
        if [[ -n "$candidate" && -f "$candidate/shell.qml" ]]; then
            printf '%s' "$candidate"
            return
        fi
    done

    for candidate in "$LEGACY_RUNTIME_DIR_USER" "$LEGACY_RUNTIME_DIR_SYSTEM_LOCAL" "$LEGACY_RUNTIME_DIR_SYSTEM"; do
        if [[ -n "$candidate" && -f "$candidate/shell.qml" ]]; then
            printf '%s' "$candidate"
            return
        fi
    done

    printf '%s' ""
}

get_runtime_version_file() {
    local runtime_dir
    runtime_dir="$(get_runtime_shell_dir)"
    if [[ -n "$runtime_dir" ]]; then
        printf '%s/version.json' "$runtime_dir"
    else
        printf '%s' ""
    fi
}

is_package_managed_version_file() {
    local version_file="$1"

    [[ -n "$version_file" && -f "$version_file" ]] || return 1

    if command -v jq &>/dev/null; then
        local mode
        mode=$(jq -r '.installMode // .install_mode // empty' "$version_file" 2>/dev/null || true)
        [[ "$mode" == "package-managed" ]]
        return
    fi

    grep -Eq '"install(M|_m)ode"[[:space:]]*:[[:space:]]*"package-managed"' "$version_file" 2>/dev/null
}

#####################################################################################
# Local Version Management
#####################################################################################

# Get current repo version from VERSION file
get_repo_version() {
    if [[ -f "$VERSION_FILE_REPO" ]]; then
        head -1 "$VERSION_FILE_REPO" | tr -d '[:space:]'
    else
        echo "0.0.0"
    fi
}

# A package's payload (Nix, `make install`) carries its own version.json: who manages it, its commit, its update hint
payload_version_field() {
    local file="${REPO_ROOT:-}/version.json"
    [[ ! -e "${REPO_ROOT:-}/.git" && -f "$file" ]] && command -v jq &>/dev/null || return 0
    jq -r "(${1}) // empty" "$file" 2>/dev/null || true
}

# This setup is a package's read-only payload: the package brings the base, setup keeps the person's copy of it
is_packaged_setup() {
    [[ ! -e "${REPO_ROOT:-}/.git" ]] && is_package_managed_version_file "${REPO_ROOT:-}/version.json"
}

# Get current git commit hash
get_repo_commit() {
    if command -v git &>/dev/null && [[ -e "${REPO_ROOT}/.git" ]]; then
        git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo "unknown"
    else
        local commit
        commit="$(payload_version_field '.commit')"
        echo "${commit:-unknown}"
    fi
}

# Get installed version info as JSON
get_installed_version_file() {
    local runtime_version_file
    runtime_version_file="$(get_runtime_version_file)"

    if [[ -n "${INIR_RUNTIME_DIR:-}" && -f "$runtime_version_file" ]]; then
        printf '%s' "$runtime_version_file"
    elif is_package_managed_version_file "$runtime_version_file"; then
        printf '%s' "$runtime_version_file"
    elif [[ -f "$VERSION_FILE_LOCAL" ]]; then
        printf '%s' "$VERSION_FILE_LOCAL"
    elif [[ -f "$VERSION_FILE_RUNTIME_USER" ]]; then
        printf '%s' "$VERSION_FILE_RUNTIME_USER"
    elif [[ -f "$VERSION_FILE_RUNTIME_SYSTEM_LOCAL" ]]; then
        printf '%s' "$VERSION_FILE_RUNTIME_SYSTEM_LOCAL"
    elif [[ -f "$VERSION_FILE_RUNTIME_SYSTEM" ]]; then
        printf '%s' "$VERSION_FILE_RUNTIME_SYSTEM"
    else
        printf '%s' ""
    fi
}

# Get just the version string
get_installed_version() {
    # For repo-link mode the runtime IS the repo — use live VERSION file,
    # not the stale value frozen in version.json at last ./setup update.
    if [[ "$(get_installed_install_mode)" == "repo-link" ]]; then
        local runtime_dir
        runtime_dir="$(get_runtime_shell_dir)"
        if [[ -n "$runtime_dir" && -f "$runtime_dir/VERSION" ]]; then
            head -1 "$runtime_dir/VERSION" | tr -d '[:space:]'
            return
        elif [[ -f "$VERSION_FILE_REPO" ]]; then
            get_repo_version
            return
        fi
    fi

    local version_file
    local value=""
    version_file="$(get_installed_version_file)"
    if [[ -n "$version_file" ]] && command -v jq &>/dev/null; then
        value=$(jq -r '.version // empty' "$version_file" 2>/dev/null || true)
        if [[ -n "$value" && "$value" != "null" ]]; then
            printf '%s\n' "$value"
            return
        fi
    fi

    if [[ -f "${CONFIG_DIR}/version" ]]; then
        # Fallback to old format
        cat "${CONFIG_DIR}/version"
    else
        echo "0.0.0"
    fi
}

# Get installed commit hash
get_installed_commit() {
    # For repo-link mode the runtime IS the repo — use live git HEAD,
    # not the stale commit frozen in version.json at last ./setup update.
    if [[ "$(get_installed_install_mode)" == "repo-link" ]]; then
        local runtime_dir
        runtime_dir="$(get_runtime_shell_dir)"
        if [[ -n "$runtime_dir" && -e "$runtime_dir/.git" ]]; then
            git -C "$runtime_dir" rev-parse --short HEAD 2>/dev/null || echo "unknown"
            return
        elif [[ -e "${REPO_ROOT}/.git" ]]; then
            get_repo_commit
            return
        fi
    fi

    local version_file
    local value=""
    version_file="$(get_installed_version_file)"
    if [[ -n "$version_file" ]] && command -v jq &>/dev/null; then
        value=$(jq -r '.commit // empty' "$version_file" 2>/dev/null || true)
        if [[ -n "$value" && "$value" != "null" ]]; then
            printf '%s\n' "$value"
            return
        fi
    fi

    echo "unknown"
}

version_file_has_core_metadata() {
    local version_file="$1"

    [[ -n "$version_file" && -f "$version_file" ]] || return 1

    if command -v jq &>/dev/null; then
        local version_value=""
        local commit_value=""
        version_value=$(jq -r '.version // empty' "$version_file" 2>/dev/null || true)
        commit_value=$(jq -r '.commit // empty' "$version_file" 2>/dev/null || true)
        [[ -n "$version_value" && "$version_value" != "null" && -n "$commit_value" && "$commit_value" != "null" ]]
        return
    fi

    grep -Eq '"version"[[:space:]]*:[[:space:]]*"[^"]+"' "$version_file" 2>/dev/null \
        && grep -Eq '"commit"[[:space:]]*:[[:space:]]*"[^"]+"' "$version_file" 2>/dev/null
}

read_installed_version_field() {
    local expr="$1"
    local default="${2:-}"
    local version_file
    version_file="$(get_installed_version_file)"

    if [[ -n "$version_file" ]] && command -v jq &>/dev/null; then
        local value
        value=$(jq -r "(${expr}) // empty" "$version_file" 2>/dev/null || true)
        if [[ -n "$value" && "$value" != "null" ]]; then
            printf '%s' "$value"
            return
        fi
    fi

    printf '%s' "$default"
}

get_stored_repo_path() {
    read_installed_version_field '.repoPath // .repo_path' ""
}

get_installed_package_manager() {
    local stored
    stored=$(read_installed_version_field '.packageManager // .package_manager' "")
    if [[ -n "$stored" ]]; then
        printf '%s' "$stored"
        return
    fi

    if declare -F get_package_manager >/dev/null; then
        get_package_manager
        return
    fi

    if command -v pacman &>/dev/null; then
        echo "pacman"
    elif command -v dnf &>/dev/null; then
        echo "dnf"
    elif command -v rpm-ostree &>/dev/null; then
        echo "rpm-ostree"
    elif command -v apt &>/dev/null; then
        echo "apt"
    elif command -v zypper &>/dev/null; then
        echo "zypper"
    elif command -v xbps-install &>/dev/null; then
        echo "xbps"
    elif command -v moss &>/dev/null; then
        echo "moss"
    elif command -v emerge &>/dev/null; then
        echo "emerge"
    elif command -v nixos-rebuild &>/dev/null || command -v nix &>/dev/null; then
        echo "nix"
    elif command -v apk &>/dev/null; then
        echo "apk"
    else
        echo "unknown"
    fi
}

get_installed_package_name() {
    read_installed_version_field '.packageName // .package_name' ""
}

get_default_package_update_hint() {
    case "$(get_installed_package_manager)" in
        pacman) echo "sudo pacman -Syu" ;;
        apt) echo "sudo apt update && sudo apt upgrade" ;;
        dnf) echo "sudo dnf upgrade" ;;
        rpm-ostree) echo "rpm-ostree upgrade" ;;
        zypper) echo "sudo zypper dup" ;;
        xbps) echo "sudo xbps-install -Su" ;;
        moss) echo "sudo moss sync -u" ;;
        emerge) echo "sudo emerge --sync && sudo emerge -avuDN @world" ;;
        nix) echo "nixos-rebuild switch" ;;
        apk) echo "sudo apk upgrade" ;;
        *) echo "use your package manager to update iNiR" ;;
    esac
}

get_installed_package_update_hint() {
    local stored
    stored=$(read_installed_version_field '.packageUpdateHint // .package_update_hint' "")
    if [[ -n "$stored" ]]; then
        printf '%s' "$stored"
        return
    fi

    if [[ "$(get_installed_update_strategy)" == "package-manager" ]]; then
        get_default_package_update_hint
        return
    fi

    printf '%s' ""
}

get_installed_install_mode() {
    local stored
    stored=$(read_installed_version_field '.installMode // .install_mode' "")
    if [[ -n "$stored" ]]; then
        printf '%s' "$stored"
        return
    fi

    local package_name
    package_name=$(get_installed_package_name)
    if [[ -n "$package_name" ]]; then
        echo "package-managed"
        return
    fi

    local stored_repo_path
    stored_repo_path="$(get_stored_repo_path)"

    local target
    local target_real=""
    local repo_real=""
    target="$(get_runtime_shell_dir)"
    target_real=$(realpath "$target" 2>/dev/null || printf '%s' "$target")

    if [[ -n "${REPO_ROOT:-}" ]]; then
        repo_real=$(realpath "$REPO_ROOT" 2>/dev/null || printf '%s' "$REPO_ROOT")
    fi

    if [[ -n "$repo_real" && -n "$target_real" && "$repo_real" == "$target_real" ]]; then
        echo "repo-link"
        return
    fi

    if [[ -n "$stored_repo_path" ]]; then
        echo "repo-copy"
        return
    fi

    echo "unknown"
}

get_installed_update_strategy() {
    local stored
    stored=$(read_installed_version_field '.updateStrategy // .update_strategy' "")
    if [[ -n "$stored" ]]; then
        printf '%s' "$stored"
        return
    fi

    case "$(get_installed_install_mode)" in
        repo-copy|repo-link) echo "repo-setup" ;;
        package-managed) echo "package-manager" ;;
        *) echo "unknown" ;;
    esac
}

get_installed_repo_path() {
    local stored
    stored="$(get_stored_repo_path)"
    if [[ -n "$stored" ]]; then
        printf '%s' "$stored"
        return
    fi

    printf '%s' ""
}

get_install_mode() {
    if [[ -n "${INIR_INSTALL_MODE:-}" ]]; then
        echo "$INIR_INSTALL_MODE"
        return
    fi
    if is_packaged_setup; then
        echo "package-managed"
        return
    fi

    local target="${XDG_CONFIG_HOME_RESOLVED}/quickshell/inir"
    local repo_real=""
    local target_real=""

    if [[ -n "${REPO_ROOT:-}" ]]; then
        repo_real=$(realpath "$REPO_ROOT" 2>/dev/null || printf '%s' "$REPO_ROOT")
    fi

    target_real=$(realpath "$target" 2>/dev/null || printf '%s' "$target")

    if [[ -n "$repo_real" && -n "$target_real" && "$repo_real" == "$target_real" ]]; then
        echo "repo-link"
        return
    fi

    if [[ -e "${REPO_ROOT:-}/.git" && -f "${REPO_ROOT:-}/setup" && -f "${REPO_ROOT:-}/shell.qml" ]]; then
        echo "repo-copy"
        return
    fi

    echo "unknown"
}

_native_version_record() {
    INIR_INSTALL_MODE="${INIR_INSTALL_MODE:-}" INIR_UPDATE_STRATEGY="${INIR_UPDATE_STRATEGY:-}" \
        INIR_REPO_PATH="${INIR_REPO_PATH:-}" INIR_PACKAGE_MANAGER="${INIR_PACKAGE_MANAGER:-}" \
        INIR_PACKAGE_NAME="${INIR_PACKAGE_NAME:-}" INIR_PACKAGE_UPDATE_HINT="${INIR_PACKAGE_UPDATE_HINT:-}" \
        INIR_DEPENDENCIES="${INIR_DEPENDENCIES:-}" inir_native_cli version-record "$@"
}

write_version_info_json() {
    local file="$1" version="$2" commit="$3" source="$4"
    _native_version_record write "$file" "$REPO_ROOT" "$XDG_CONFIG_HOME_RESOLVED" "$CONFIG_DIR" "$version" "$commit" "$source"
}

# Save installed version info
set_installed_version() {
    local version="${1:-$(get_repo_version)}"
    local commit="${2:-$(get_repo_commit)}"
    local source="${3:-git}"
    _native_version_record set "$VERSION_FILE_LOCAL" "$REPO_ROOT" "$XDG_CONFIG_HOME_RESOLVED" "$CONFIG_DIR" "$version" "$commit" "$source"
}

#####################################################################################
# Remote Version Checking
#####################################################################################

#####################################################################################
# Version Comparison
#####################################################################################

#####################################################################################
# Display Functions
#####################################################################################
