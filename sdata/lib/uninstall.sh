# Uninstall command for iNiR
# Safely removes iNiR while preserving user data and shared resources
# This script is meant to be sourced.

# shellcheck shell=bash

INIR_CONFIG_DIR="${DOTS_CORE_CONFDIR:-${XDG_CONFIG_HOME}/inir}"

uninstall_native_files() {
    declare -F inir_native_cli >/dev/null || return 127
    local capability=uninstall-files
    case "$1" in stop|remove|shared) capability=uninstall-cleanup ;; esac
    inir_native_cli "$capability" "$1" "$HOME" "$XDG_CONFIG_HOME" "$INIR_CONFIG_DIR" \
        "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "${XDG_DATA_HOME:-$HOME/.local/share}" \
        "${XDG_BIN_HOME:-$HOME/.local/bin}" "${BACKUP_DIR:-$HOME/inir-backup}" "${@:2}"
}

###############################################################################
# Configuration - What iNiR installs/manages
###############################################################################

# Categories of files:
# - inir_only: Files created exclusively by iNiR, safe to remove
# - shared: Files that may be used by other apps, ask before removing
# - user_data: User's personal data, preserve by default

# iNiR-exclusive files (safe to remove)
declare -A INIR_ONLY_PATHS=(
    ["${XDG_CONFIG_HOME}/quickshell/inir"]="iNiR shell configuration"
    ["${INIR_CONFIG_DIR}"]="iNiR user preferences"
    ["${XDG_STATE_HOME}/quickshell/user"]="iNiR state (notifications, todo)"
    ["${XDG_CACHE_HOME}/quickshell/inir"]="iNiR cache"
    ["${XDG_BIN_HOME}/inir"]="iNiR launcher"
    ["${HOME}/.local/bin/inir_super_overview_daemon.py"]="iNiR super daemon"
    ["${XDG_CONFIG_HOME}/systemd/user/inir.service"]="iNiR user service"
    ["${XDG_CONFIG_HOME}/systemd/user/inir-super-overview.service"]="iNiR daemon service"
    ["${XDG_CONFIG_HOME}/service/inir"]="iNiR runit user service"
    ["${XDG_CONFIG_HOME}/service/inir-xembedsniproxy"]="iNiR XEmbed runit service"
    ["${XDG_CONFIG_HOME}/service/inir-super-overview"]="iNiR Super-tap runit service"
    ["${XDG_CONFIG_HOME}/vesktop/themes/system24.theme.css"]="iNiR Vesktop Material theme"
    ["${XDG_CONFIG_HOME}/vesktop/themes/inir-tui.theme.css"]="iNiR Vesktop TUI theme"
    ["${XDG_CONFIG_HOME}/vesktop/themes/inir-midnight.theme.css"]="iNiR Vesktop Midnight theme"
    ["${XDG_CONFIG_HOME}/vesktop/themes/ii-colors.css"]="iNiR Vesktop colors"
    ["${XDG_CONFIG_HOME}/Vesktop/themes/system24.theme.css"]="iNiR Vesktop Material theme (alt)"
    ["${XDG_CONFIG_HOME}/Vesktop/themes/inir-tui.theme.css"]="iNiR Vesktop TUI theme (alt)"
    ["${XDG_CONFIG_HOME}/Vesktop/themes/inir-midnight.theme.css"]="iNiR Vesktop Midnight theme (alt)"
    ["${XDG_CONFIG_HOME}/Vesktop/themes/ii-colors.css"]="iNiR Vesktop colors (alt)"
    ["${XDG_DATA_HOME}/applications/inir.desktop"]="iNiR desktop entry"
    ["${XDG_DATA_HOME}/applications/inir-settings.desktop"]="iNiR settings desktop entry"
    ["${XDG_DATA_HOME}/icons/hicolor/scalable/apps/inir.svg"]="iNiR launcher icon"
    ["${HOME}/.local/bin/sync-pixel-sddm.py"]="iNiR SDDM theme sync helper"
    ["${XDG_CONFIG_HOME}/environment.d/inir.conf"]="iNiR session environment"
    ["${XDG_DATA_HOME:-$HOME/.local/share}/inir"]="iNiR data (qs-rs, inir-accel, the inir command, plugins, yt-dlp, OCR models)"
)

# Shared configs - may be used by other apps or user customizations
# Format: path -> "description|app_command|critical_level"
# critical_level: essential (user likely needs), optional (can remove), inir_default (iNiR created)
declare -A SHARED_PATHS=(
    ["${XDG_CONFIG_HOME}/niri/config.kdl"]="Niri compositor config|niri|essential"
    ["${XDG_CONFIG_HOME}/matugen"]="iNiR theming templates|python3|optional"
    ["${XDG_CONFIG_HOME}/fuzzel"]="Fuzzel launcher config|fuzzel|optional"
    ["${XDG_CONFIG_HOME}/Kvantum"]="Kvantum Qt theme|kvantummanager|optional"
    ["${XDG_CONFIG_HOME}/kdeglobals"]="KDE global settings||optional"
    ["${XDG_CONFIG_HOME}/dolphinrc"]="Dolphin file manager config|dolphin|optional"
    ["${XDG_CONFIG_HOME}/gtk-3.0/gtk.css"]="GTK3 custom styles||optional"
    ["${XDG_CONFIG_HOME}/gtk-4.0/gtk.css"]="GTK4 custom styles||optional"
    ["${XDG_CONFIG_HOME}/fontconfig/conf.d/90-inir-shell.conf"]="iNiR shell font rendering||inir_default"
    ["${XDG_CONFIG_HOME}/fontconfig/conf.d/60-inir-void-font-aliases.conf"]="iNiR font aliases (Void)||inir_default"
    ["${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/Darkly.colors"]="Darkly color scheme||inir_default"
    ["${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/iNiR-qtct.conf"]="qt5ct/qt6ct palette||inir_default"
)

# Quickshell state that may be shared with other quickshell configs
declare -A QUICKSHELL_SHARED=(
    ["${XDG_STATE_HOME}/quickshell/.venv"]="Python virtual environment"
    ["${XDG_STATE_HOME}/quickshell/themes"]="Generated themes"
)

declare -A INIR_PREINSTALL_RESTORE_FILES=(
    ["${XDG_CONFIG_HOME}/starship.toml"]="Starship config"
    ["${XDG_CONFIG_HOME}/fish/config.fish"]="Fish config"
    ["${XDG_CONFIG_HOME}/fish/auto-Niri.fish"]="Fish Niri integration"
    ["${XDG_CONFIG_HOME}/foot/foot.ini"]="Foot config"
    ["${XDG_CONFIG_HOME}/kitty/kitty.conf"]="Kitty config"
    ["${XDG_CONFIG_HOME}/konsolerc"]="Konsole config"
    ["${XDG_CONFIG_HOME}/chrome-flags.conf"]="Chrome flags"
    ["${XDG_CONFIG_HOME}/code-flags.conf"]="VS Code flags"
    ["${XDG_CONFIG_HOME}/mpv/mpv.conf"]="MPV config"
)

# Packages that iNiR may have installed - with usage context
# Format: command -> "package_name|description|shared_usage"
# shared_usage: inir_only, compositor, system_tool, optional_tool
declare -A INIR_PACKAGES=(
    ["qs"]="quickshell|Shell framework|inir_only"
    ["niri"]="niri|Wayland compositor|compositor"
    ["cliphist"]="cliphist|Clipboard history|system_tool"
    ["fuzzel"]="fuzzel|Application launcher|system_tool"
    ["swaylock"]="swaylock|Screen locker|system_tool"
    ["grim"]="grim|Screenshot tool|system_tool"
    ["slurp"]="slurp|Region selector|system_tool"
    ["wl-copy"]="wl-clipboard|Clipboard utilities|system_tool"
    ["brightnessctl"]="brightnessctl|Brightness control|system_tool"
    ["playerctl"]="playerctl|Media control|system_tool"
    ["plasma-browser-integration-host"]="plasma-browser-integration|Browser media integration|system_tool"
    ["dunstify"]="dunst|Notification daemon|system_tool"
    ["cava"]="cava|Audio visualizer|optional_tool"
    ["easyeffects"]="easyeffects|Audio effects|optional_tool"
)

###############################################################################
# Detection functions
###############################################################################

# Check if user has other quickshell configurations
has_other_quickshell_configs() {
    local qs_dir="${XDG_CONFIG_HOME}/quickshell"
    if [[ -d "$qs_dir" ]]; then
        local other_configs
        other_configs=$(find "$qs_dir" -mindepth 2 -maxdepth 2 -type f -name "shell.qml" \
            ! -path "${qs_dir}/inir/shell.qml" \
            ! -path "${qs_dir}/ii/shell.qml" 2>/dev/null | wc -l)
        [[ "$other_configs" -gt 0 ]]
    else
        return 1
    fi
}

# Check if user is currently running Niri (would break their session)
is_running_niri_session() {
    [[ -n "$NIRI_SOCKET" ]] || pgrep -x niri &>/dev/null
}

# Check if user has other dotfiles that use niri
has_other_niri_usage() {
    # Check for niri in other common dotfile locations
    local niri_refs=0
    
    # Check if niri is in user's shell startup
    grep -q "niri" "${HOME}/.bashrc" 2>/dev/null && ((niri_refs++))
    grep -q "niri" "${HOME}/.zshrc" 2>/dev/null && ((niri_refs++))
    grep -q "niri" "${XDG_CONFIG_HOME}/fish/config.fish" 2>/dev/null && ((niri_refs++))
    
    # Check for niri in display manager configs
    [[ -f "/usr/share/wayland-sessions/niri.desktop" ]] && ((niri_refs++))
    
    # If niri is referenced elsewhere, user likely uses it independently
    [[ $niri_refs -gt 0 ]]
}

# Check if niri config has iNiR-specific content or is user-customized
niri_config_is_inir_default() {
    local config="${XDG_CONFIG_HOME}/niri/config.kdl"
    [[ -f "$config" ]] && grep -qE 'spawn-at-startup "([^"]*/)?inir" "start"|spawn-at-startup "qs" "-c" "inir"|quickshell:iiBackdrop' "$config" 2>/dev/null
}

# Check if niri config has user customizations beyond iNiR defaults
niri_config_has_user_customizations() {
    local config="${XDG_CONFIG_HOME}/niri/config.kdl"
    [[ ! -f "$config" ]] && return 1
    
    # Check for common user customizations
    local custom_markers=(
        "// Custom"
        "# Custom"
        "// My "
        "# My "
        "// User"
        "# User"
    )
    
    for marker in "${custom_markers[@]}"; do
        grep -qi "$marker" "$config" 2>/dev/null && return 0
    done
    
    # Check if file was modified after iNiR install
    local install_marker="${INIR_CONFIG_DIR}/installed_true"
    if [[ -f "$install_marker" && -f "$config" ]]; then
        [[ "$config" -nt "$install_marker" ]] && return 0
    fi
    
    return 1
}

# Check if a config file was modified by user (compare to defaults if available)
config_was_user_modified() {
    local config_path="$1"
    local runtime_dir
    runtime_dir="$(get_runtime_shell_dir)"
    local repo_dots="${runtime_dir:+${runtime_dir}/dots}"
    local default_path="${repo_dots:+${repo_dots}/.config/${config_path#${XDG_CONFIG_HOME}/}}"
    
    if [[ -n "$default_path" && -f "$default_path" && -f "$config_path" ]]; then
        ! diff -q "$config_path" "$default_path" &>/dev/null
    else
        # If no default to compare, assume user modified
        return 0
    fi
}

# Parse shared path metadata
# Returns: description, app_command, critical_level
parse_shared_path_meta() {
    local meta="$1"
    IFS='|' read -r SHARED_DESC SHARED_APP SHARED_LEVEL <<< "$meta"
}

# Check if an app is installed and might use a config
app_uses_config() {
    local path="$1"
    local meta="${SHARED_PATHS[$path]}"
    
    parse_shared_path_meta "$meta"
    
    # If no app command specified, check by path pattern
    if [[ -z "$SHARED_APP" ]]; then
        case "$path" in
            *gtk*) return 0 ;; # GTK is always present
            *fontconfig*) return 0 ;; # fontconfig is always present
            *) return 1 ;;
        esac
    fi
    
    command -v "$SHARED_APP" &>/dev/null
}

# Check if a package is used by other applications (reverse dependency check)
package_has_dependents() {
    local pkg="$1"
    local distro="${OS_GROUP_ID:-unknown}"
    
    case "$distro" in
        arch)
            # Check if anything depends on this package
            local deps=$(pacman -Qi "$pkg" 2>/dev/null | grep "Required By" | cut -d: -f2)
            [[ "$deps" != " None" && -n "$deps" ]]
            ;;
        fedora)
            # Check reverse dependencies
            local deps=$(dnf repoquery --whatrequires "$pkg" 2>/dev/null | head -1)
            [[ -n "$deps" ]]
            ;;
        debian|ubuntu)
            # Check reverse dependencies
            local deps=$(apt-cache rdepends "$pkg" 2>/dev/null | grep -v "^$pkg$" | head -1)
            [[ -n "$deps" ]]
            ;;
        void)
            # XBPS prints reverse dependencies one per line; no output means none.
            local deps=$(xbps-query -X "$pkg" 2>/dev/null | head -1)
            [[ -n "$deps" ]]
            ;;
        *)
            # Can't check, assume it might have dependents
            return 0
            ;;
    esac
}

# Determine if a package is safe to suggest removal
get_package_removal_safety() {
    local cmd="$1"
    local meta="${INIR_PACKAGES[$cmd]}"
    
    [[ -z "$meta" ]] && echo "unknown" && return
    
    IFS='|' read -r pkg_name pkg_desc pkg_usage <<< "$meta"
    
    case "$pkg_usage" in
        inir_only)
            # Only used by iNiR - safe to remove if no other qs configs
            if has_other_quickshell_configs; then
                echo "keep_qs"
            else
                echo "safe"
            fi
            ;;
        compositor)
            # Niri - check if user is in a Niri session or uses it elsewhere
            if is_running_niri_session; then
                echo "keep_session"
            elif has_other_niri_usage; then
                echo "keep_user"
            else
                echo "ask"
            fi
            ;;
        system_tool)
            # Tools that might be used by other apps
            if package_has_dependents "$pkg_name"; then
                echo "keep_deps"
            else
                echo "ask"
            fi
            ;;
        optional_tool)
            # Optional tools - generally safe to remove
            echo "safe"
            ;;
        *)
            echo "unknown"
            ;;
    esac
}

###############################################################################
# Uninstall functions
###############################################################################

uninstall_stop_services() {
    local native_status=0
    uninstall_native_files stop || native_status=$?
    if [[ "$native_status" != 127 ]]; then
        return "$native_status"
    fi
    tui_info "Stopping iNiR services..."

    local user_service_root="${XDG_CONFIG_HOME:-$HOME/.config}/service"
    local service_dir
    if command -v sv >/dev/null 2>&1; then
        for service_dir in inir inir-xembedsniproxy inir-super-overview; do
            [[ -d "$user_service_root/$service_dir" ]] || continue
            sv down "$user_service_root/$service_dir" >/dev/null 2>&1 || true
        done
        if [[ -f "$user_service_root/ydotool/run" ]] \
                && grep -q '^# Managed by iNiR\.' "$user_service_root/ydotool/run"; then
            sv down "$user_service_root/ydotool" >/dev/null 2>&1 || true
        fi
    fi

    # Stop quickshell inir config
    local runtime_target="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/inir"
    qs -p "$runtime_target" kill 2>/dev/null || true

    # Stop super daemon if running
    if has_usable_systemd_user_manager; then
        # Stop the service
        systemctl --user stop inir.service 2>/dev/null || true
        # Remove all wants links (compositor-specific and legacy graphical-session)
        local _sd_user="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
        for _wd in "$_sd_user"/*.wants; do
            [[ -d "$_wd" ]] || continue
            rm -f "$_wd/inir.service" 2>/dev/null || true
        done
        # Also try legacy disable in case old [Install] symlinks exist
        systemctl --user disable inir.service 2>/dev/null || true
        systemctl --user reset-failed inir.service 2>/dev/null || true

        if systemctl --user is-active inir-super-overview.service &>/dev/null; then
            systemctl --user disable --now inir-super-overview.service 2>/dev/null || true
        fi
        systemctl --user reset-failed inir-super-overview.service 2>/dev/null || true
    fi

    tui_success "Services stopped"
}

uninstall_reload_user_systemd() {
    if has_usable_systemd_user_manager; then
        systemctl --user daemon-reload 2>/dev/null || true
    fi
}

uninstall_backup_restorable_configs() {
    local backup_dir="$1" target candidate rel destination

    for target in "${!INIR_PREINSTALL_RESTORE_FILES[@]}"; do
        for candidate in "$target" "$target.old"; do
            [[ -e "$candidate" || -L "$candidate" ]] || continue
            rel="${candidate#${XDG_CONFIG_HOME}/}"
            destination="$backup_dir/shared-configs/$rel"
            mkdir -p "$(dirname "$destination")" || return 1
            cp -a -- "$candidate" "$destination" || return 1
        done
    done
}

uninstall_backup_shell_integration() {
    local backup_dir="$1" profile destination
    mkdir -p "$backup_dir/shell-integration" || return 1

    for profile in "$HOME/.profile" "$HOME/.bash_profile" "$HOME/.bashrc" \
                   "$HOME/.zprofile" "$HOME/.zshrc"; do
        [[ -f "$profile" ]] || continue
        destination="$backup_dir/shell-integration/$(basename "$profile")"
        cp -a -- "$profile" "$destination" || return 1
    done

    for profile in "${XDG_CONFIG_HOME}/fish/conf.d/inir-path.fish" \
                   "${XDG_CONFIG_HOME}/fish/conf.d/inir-env.fish"; do
        [[ -e "$profile" || -L "$profile" ]] || continue
        destination="$backup_dir/shell-integration/$(basename "$profile")"
        cp -a -- "$profile" "$destination" || return 1
    done
}

uninstall_remove_shell_integration() {
    local native_status=0
    uninstall_native_files shell-integration || native_status=$?
    [[ "$native_status" == 127 ]] || return "$native_status"
    local profile tmp changed=0

    for profile in "$HOME/.profile" "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.bashrc" \
                   "$HOME/.zprofile" "$HOME/.zshrc"; do
        [[ -f "$profile" ]] || continue
        tmp="$(cat -- "$profile")"
        inir_rc_block remove "$profile" || return 1
        if [[ ! -f "$profile" || "$(cat -- "$profile")" != "$tmp" ]]; then
            ((changed++)) || true
        fi
    done

    for profile in "${XDG_CONFIG_HOME}/fish/conf.d/inir-path.fish" \
                   "${XDG_CONFIG_HOME}/fish/conf.d/inir-env.fish"; do
        if [[ -e "$profile" || -L "$profile" ]]; then
            rm -f -- "$profile" || return 1
            ((changed++)) || true
        fi
    done

    # `inir completions install` makes links (bash launcher) or files that carry the
    # inir binary's marker; any other regular file is the user's.
    for profile in "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/inir" \
                   "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions/_inir" \
                   "${XDG_CONFIG_HOME}/fish/completions/inir.fish"; do
        if [[ -L "$profile" ]] || grep -qsF 'answered by the inir binary on every Tab' "$profile"; then
            rm -f -- "$profile" || return 1
            ((changed++)) || true
        fi
    done

    if [[ "$changed" -gt 0 ]]; then
        tui_success "Removed iNiR shell profile integration"
    fi
}

uninstall_restore_backup_path() {
    local relative="$1" target source
    target="${XDG_CONFIG_HOME}/$relative"
    source="${BACKUP_DIR}/.config/$relative"
    [[ -e "$source" || -L "$source" ]] || return 1
    mkdir -p "$(dirname "$target")"
    rm -f -- "$target"
    cp -a -- "$source" "$target"
}

uninstall_restore_preinstall_configs() {
    local native_status=0
    uninstall_native_files restore || native_status=$?
    [[ "$native_status" == 127 ]] || return "$native_status"
    local target old relative desc restored=0

    echo ""
    tui_section_start "Restoring pre-iNiR configs"
    for target in "${!INIR_PREINSTALL_RESTORE_FILES[@]}"; do
        old="$target.old"
        relative="${target#${XDG_CONFIG_HOME}/}"
        desc="${INIR_PREINSTALL_RESTORE_FILES[$target]}"

        if [[ -e "$old" || -L "$old" ]]; then
            mkdir -p "$(dirname "$target")"
            rm -f -- "$target"
            mv -- "$old" "$target"
            echo -e "  ${STY_GREEN}✓${STY_RST} Restored: $desc"
            ((restored++)) || true
        elif [[ -e "${BACKUP_DIR}/.config/$relative" || -L "${BACKUP_DIR}/.config/$relative" ]]; then
            uninstall_restore_backup_path "$relative"
            echo -e "  ${STY_GREEN}✓${STY_RST} Restored from install backup: $desc"
            ((restored++)) || true
        fi
    done

    local kitty_theme="${XDG_CONFIG_HOME}/kitty/theme.conf"
    local kitty_link="${XDG_CONFIG_HOME}/kitty/current-theme.conf"
    if [[ -f "$kitty_theme" ]] && grep -Fq 'Auto-generated by ii wallpaper theming system' "$kitty_theme" 2>/dev/null; then
        [[ -L "$kitty_link" && "$(readlink "$kitty_link" 2>/dev/null || true)" == "theme.conf" ]] && rm -f "$kitty_link"
        rm -f "$kitty_theme"
        uninstall_restore_backup_path "kitty/theme.conf" 2>/dev/null || true
        uninstall_restore_backup_path "kitty/current-theme.conf" 2>/dev/null || true
    fi

    local foot_colors foot_colors_rel
    for foot_colors_rel in "foot/inir-colors.ini" "foot/colors.ini"; do
        foot_colors="${XDG_CONFIG_HOME}/${foot_colors_rel}"
        if [[ -f "$foot_colors" ]] && grep -Fq 'Auto-generated by ii wallpaper theming system' "$foot_colors" 2>/dev/null; then
            rm -f "$foot_colors"
            uninstall_restore_backup_path "$foot_colors_rel" 2>/dev/null || true
        fi
    done

    if [[ $restored -eq 0 ]]; then
        tui_info "No pre-iNiR exact-file backups were found"
    else
        tui_success "Restored $restored pre-iNiR config(s)"
    fi
    [[ -d "$BACKUP_DIR" ]] && echo -e "  ${STY_FAINT}Original install backup: $BACKUP_DIR${STY_RST}"
    tui_section_end
}

uninstall_create_backup() {
    local native_status=0
    uninstall_native_files backup || native_status=$?
    [[ "$native_status" == 127 ]] || return "$native_status"
    local backup_dir="${HOME}/.local/share/inir-uninstall-backup-$(date +%Y%m%d-%H%M%S)"

    tui_info "Creating backup before uninstall..." >&2
    mkdir -p "$backup_dir" || return 1

    # Backup iNiR-specific files
    if [[ -d "${XDG_CONFIG_HOME}/quickshell/inir" ]]; then
        cp -r "${XDG_CONFIG_HOME}/quickshell/inir" "$backup_dir/quickshell-inir" || return 1
    fi

    if [[ -d "${INIR_CONFIG_DIR}" ]]; then
        cp -r "${INIR_CONFIG_DIR}" "$backup_dir/$(basename "$INIR_CONFIG_DIR")" || return 1
    fi

    # Backup niri config
    if [[ -f "${XDG_CONFIG_HOME}/niri/config.kdl" ]]; then
        cp "${XDG_CONFIG_HOME}/niri/config.kdl" "$backup_dir/" || return 1
    fi

    # Backup user state
    if [[ -d "${XDG_STATE_HOME}/quickshell/user" ]]; then
        cp -r "${XDG_STATE_HOME}/quickshell/user" "$backup_dir/quickshell-state" || return 1
    fi

    uninstall_backup_restorable_configs "$backup_dir" || return 1
    uninstall_backup_shell_integration "$backup_dir" || return 1

    tui_success "Backup created: $backup_dir" >&2
    echo "$backup_dir"
}

uninstall_remove_inir_only() {
    local native_status=0
    uninstall_native_files remove || native_status=$?
    if [[ "$native_status" != 127 ]]; then
        return "$native_status"
    fi
    local removed=0
    local _start=$SECONDS

    tui_info "Removing iNiR-exclusive files..."
    echo ""

    # the venv may stay (Quickshell shared resources): its python3 goes back to the real one before accel/ goes
    rm -f "$(_prebuilt_home)/accel/current" && prebuilt_accel_hooks
    rm -f "$(_prebuilt_home)/files/current" && prebuilt_files_hooks

    # Pre-count existing items for N/M progress display
    local total=0
    for path in "${!INIR_ONLY_PATHS[@]}"; do
        local ep
        ep="$path"
        [[ -e "$ep" ]] && ((total++))
    done

    if [[ $total -eq 0 ]]; then
        echo -e "  ${STY_FAINT}Nothing to remove — already clean.${STY_RST}"
    else
        local idx=0
        for path in "${!INIR_ONLY_PATHS[@]}"; do
            local ep
            ep="$path"
            local desc="${INIR_ONLY_PATHS[$path]}"

            if [[ -d "$ep" ]]; then
                ((idx++))
                rm -rf "$ep"
                echo -e "  ${STY_FAINT}[$idx/$total]${STY_RST} ${STY_RED}✗${STY_RST} Removed: $desc"
                ((removed++))
            elif [[ -f "$ep" ]]; then
                ((idx++))
                rm -f "$ep"
                echo -e "  ${STY_FAINT}[$idx/$total]${STY_RST} ${STY_RED}✗${STY_RST} Removed: $desc"
                ((removed++))
            fi
        done
    fi

    # Recolored icon overlays from scripts/colors/icon-theme-polarity.sh: a stamp
    # and no index.theme means iNiR wrote every file in there.
    local overlay
    for overlay in "${XDG_DATA_HOME:-$HOME/.local/share}"/icons/*/; do
        overlay="${overlay%/}"
        if [[ -f "$overlay/.inir-polarity" && ! -e "$overlay/index.theme" ]]; then
            rm -rf -- "$overlay"
            ((removed++)) || true
        fi
    done

    # The legacy name is a compatibility link to the preferences removed above.
    local legacy_config="${XDG_CONFIG_HOME}/illogical-impulse"
    if [[ -L "$legacy_config" && ! -e "$legacy_config" ]]; then
        rm -f -- "$legacy_config"
        ((removed++)) || true
    fi

    # Clean up empty quickshell directory only if no other configs exist
    if ! has_other_quickshell_configs; then
        rmdir "${XDG_CONFIG_HOME}/quickshell" 2>/dev/null || true
    fi
    # rmdir only takes them when nothing else is inside.
    rmdir "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell" "${XDG_CACHE_HOME:-$HOME/.cache}/quickshell" 2>/dev/null || true

    echo ""
    local _elapsed=$(( SECONDS - _start ))
    tui_success "Removed $removed iNiR-exclusive item(s)  (${_elapsed}s)"
}

uninstall_remove_shared() {
    local native_status=0
    uninstall_native_files shared "$1" || native_status=$?
    if [[ "$native_status" == 127 ]]; then
        rm -rf -- "$1"
    else
        return "$native_status"
    fi
}

uninstall_handle_shared_configs() {
    local removed=0
    local kept=0
    local _start=$SECONDS

    echo ""
    tui_section_start "Shared configurations"
    echo ""
    echo -e "  ${STY_FAINT}These configs may be used by other applications.${STY_RST}"
    echo ""

    # ── Phase 1: pre-scan all existing shared paths ────────────────────────
    local -a _paths=()
    local -A _desc=() _rec=() _reason=() _level=()

    for path in "${!SHARED_PATHS[@]}"; do
        local ep
        ep="$path"
        [[ ! -e "$ep" ]] && continue

        parse_shared_path_meta "${SHARED_PATHS[$path]}"
        local desc="$SHARED_DESC"
        local app_cmd="$SHARED_APP"
        local level="$SHARED_LEVEL"

        local app_installed=false
        [[ -n "$app_cmd" ]] && command -v "$app_cmd" &>/dev/null && app_installed=true

        local rec="keep"
        local reason=""

        case "$level" in
            essential)
                $app_installed \
                    && reason="app installed, essential" \
                    || reason="essential system config"
                ;;
            optional)
                if $app_installed; then
                    reason="app installed"
                elif config_was_user_modified "$ep"; then
                    reason="has custom changes"
                else
                    rec="remove"
                    reason="app not found, iNiR default"
                fi
                ;;
            inir_default)
                rec="remove"
                reason="created by iNiR"
                ;;
        esac

        # Special niri override
        if [[ "$path" == *"niri"* ]]; then
            if is_running_niri_session; then
                rec="keep"
                reason="YOU ARE IN A NIRI SESSION!"
            elif niri_config_has_user_customizations; then
                rec="keep"
                reason="has your customizations"
            fi
        fi

        _paths+=("$ep")
        _desc["$ep"]="$desc"
        _rec["$ep"]="$rec"
        _reason["$ep"]="$reason"
        _level["$ep"]="$level"
    done

    if [[ ${#_paths[@]} -eq 0 ]]; then
        tui_info "No shared configs found (already clean)"
        tui_section_end
        return 0
    fi

    # ── Phase 2: summary overview ──────────────────────────────────────────
    local _keep_count=0
    local _remove_count=0
    for ep in "${_paths[@]}"; do
        [[ "${_rec[$ep]}" == "keep" ]] && ((_keep_count++)) || ((_remove_count++))
    done

    echo -e "  Found ${STY_BOLD}${#_paths[@]}${STY_RST} shared config(s):  ${STY_YELLOW}${_keep_count} keep${STY_RST}  ${STY_RED}${_remove_count} remove${STY_RST}  ${STY_FAINT}(recommended)${STY_RST}"
    echo ""

    for ep in "${_paths[@]}"; do
        local rec="${_rec[$ep]}"
        local reason="${_reason[$ep]}"
        local desc="${_desc[$ep]}"
        local reason_color="${STY_FAINT}"
        [[ "$reason" == *"SESSION"* ]] && reason_color="${STY_RED}"
        [[ "$reason" == *"custom"* || "$reason" == *"customiz"* ]] && reason_color="${STY_YELLOW}"
        [[ "$reason" == *"installed"* ]] && reason_color="${STY_GREEN}"
        if [[ "$rec" == "keep" ]]; then
            echo -e "  ${STY_YELLOW}⊘${STY_RST} ${STY_BOLD}$desc${STY_RST}  ${reason_color}($reason)${STY_RST}"
        else
            echo -e "  ${STY_RED}✗${STY_RST} ${STY_BOLD}$desc${STY_RST}  ${STY_FAINT}($reason)${STY_RST}"
        fi
        echo -e "    ${STY_FAINT}$ep${STY_RST}"
    done

    echo ""
    tui_divider

    # ── Phase 3: interactive decisions ────────────────────────────────────
    if $ask; then
        echo ""
        echo -e "  ${STY_FAINT}Press Enter to accept the recommendation, or choose the opposite action.${STY_RST}"
        echo ""

        local idx=0
        local total=${#_paths[@]}

        for ep in "${_paths[@]}"; do
            ((idx++))
            local desc="${_desc[$ep]}"
            local rec="${_rec[$ep]}"
            local reason="${_reason[$ep]}"
            local reason_color="${STY_FAINT}"
            [[ "$reason" == *"SESSION"* ]] && reason_color="${STY_RED}"
            [[ "$reason" == *"custom"* || "$reason" == *"customiz"* ]] && reason_color="${STY_YELLOW}"
            [[ "$reason" == *"installed"* ]] && reason_color="${STY_GREEN}"

            echo -e "  ${STY_FAINT}[$idx/$total]${STY_RST} ${STY_CYAN}${STY_BOLD}${desc}${STY_RST}"
            echo -e "    ${reason_color}${reason}${STY_RST}"
            echo -e "    ${STY_FAINT}${ep}${STY_RST}"
            echo ""

            local user_wants_keep
            if [[ "$rec" == "keep" ]]; then
                if tui_confirm "    Keep this config?" "yes"; then
                    user_wants_keep=true
                else
                    user_wants_keep=false
                fi
            else
                if tui_confirm "    Remove this config?" "yes"; then
                    user_wants_keep=false
                else
                    user_wants_keep=true
                fi
            fi

            if $user_wants_keep; then
                echo -e "    ${STY_YELLOW}⊘${STY_RST} Keeping"
                ((kept++))
            else
                uninstall_remove_shared "$ep" || return 1
                echo -e "    ${STY_RED}✗${STY_RST} Removed"
                ((removed++))
            fi
            echo ""
        done

    else
        # Non-interactive: apply recommendations strictly
        for ep in "${_paths[@]}"; do
            local desc="${_desc[$ep]}"
            local rec="${_rec[$ep]}"
            local reason="${_reason[$ep]}"
            local level="${_level[$ep]}"
            if [[ "$level" == "inir_default" ]]; then
                uninstall_remove_shared "$ep" || return 1
                echo -e "  ${STY_RED}✗${STY_RST} Removed: $desc ($reason)"
                ((removed++))
            else
                echo -e "  ${STY_YELLOW}⊘${STY_RST} Keeping: $desc ($reason)"
                ((kept++))
            fi
        done
    fi

    local _elapsed=$(( SECONDS - _start ))
    echo ""
    tui_info "Shared configs: ${removed} removed, ${kept} kept  (${_elapsed}s)"
    tui_section_end
}

uninstall_handle_quickshell_shared() {
    echo ""
    tui_section_start "Quickshell shared resources"
    echo ""

    # Check if other quickshell configs exist
    if has_other_quickshell_configs; then
        tui_warn "Other Quickshell configurations detected — keeping shared resources."
        echo ""
        for path in "${!QUICKSHELL_SHARED[@]}"; do
            local ep
            ep="$path"
            local desc="${QUICKSHELL_SHARED[$path]}"
            [[ -e "$ep" ]] && echo -e "  ${STY_YELLOW}⊘${STY_RST} Keeping: $desc"
        done
    else
        echo -e "  ${STY_FAINT}No other Quickshell configs found.${STY_RST}"
        echo ""

        # Removing is the recommended answer, so -y takes it too.
        if { $ask && tui_confirm "  Remove Quickshell shared resources (venv, themes)?" "yes"; } \
            || { ! $ask && ${assume_yes:-false}; }; then
            local _removed=0
            for path in "${!QUICKSHELL_SHARED[@]}"; do
                local ep
                ep="$path"
                local desc="${QUICKSHELL_SHARED[$path]}"
                if [[ -d "$ep" ]]; then
                    uninstall_remove_shared "$ep" || return 1
                    echo -e "  ${STY_RED}✗${STY_RST} Removed: $desc"
                    ((_removed++))
                elif [[ -f "$ep" ]]; then
                    uninstall_remove_shared "$ep" || return 1
                    echo -e "  ${STY_RED}✗${STY_RST} Removed: $desc"
                    ((_removed++))
                fi
            done
            # Clean up empty state directory
            rmdir "${XDG_STATE_HOME}/quickshell" 2>/dev/null || true
            rmdir "${XDG_CACHE_HOME}/quickshell" 2>/dev/null || true
            echo ""
            tui_success "Removed $_removed shared resource(s)"
        else
            for path in "${!QUICKSHELL_SHARED[@]}"; do
                local ep
                ep="$path"
                local desc="${QUICKSHELL_SHARED[$path]}"
                [[ -e "$ep" ]] && echo -e "  ${STY_YELLOW}⊘${STY_RST} Keeping: $desc"
            done
        fi
    fi
    tui_section_end
}

uninstall_show_manual_steps() {
    echo ""
    tui_subtitle "Manual cleanup (optional)"
    echo ""
    echo -e "${STY_FAINT}These system changes were made during install.${STY_RST}"
    echo -e "${STY_FAINT}They may be used by other apps - only remove if not needed:${STY_RST}"
    echo ""

    echo -e "  ${STY_YELLOW}•${STY_RST} User groups: video, i2c, input"
    echo -e "    ${STY_FAINT}Used by: screen brightness, DDC monitor control, input devices${STY_RST}"
    echo ""
    echo -e "  ${STY_YELLOW}•${STY_RST} i2c-dev module: /etc/modules-load.d/i2c-dev.conf"
    echo -e "    ${STY_FAINT}Used by: ddcutil (external monitor brightness)${STY_RST}"
    echo ""
    echo -e "  ${STY_YELLOW}•${STY_RST} ydotool service"
    echo -e "    ${STY_FAINT}Used by: automation tools, some Wayland apps${STY_RST}"
    echo ""
    echo -e "  ${STY_YELLOW}•${STY_RST} SDDM theme: /usr/share/sddm/themes/ii-pixel"
    echo -e "    ${STY_FAINT}Used by: SDDM login screen${STY_RST}"
    echo ""
    echo -e "  ${STY_YELLOW}•${STY_RST} SDDM theme drop-in: /etc/sddm.conf.d/99-inir-theme.conf"
    echo -e "    ${STY_FAINT}Used by: sets Current=ii-pixel (legacy path: /etc/sddm.conf.d/inir-theme.conf)${STY_RST}"
    if [[ -f /etc/sddm.conf.d/98-inir-greeter.conf ]]; then
        echo -e "  ${STY_YELLOW}•${STY_RST} SDDM greeter drop-in: /etc/sddm.conf.d/98-inir-greeter.conf"
        echo -e "    ${STY_FAINT}Used by: login screen on Wayland with Niri (/usr/share/inir/sddm/niri-greeter.kdl)${STY_RST}"
    fi
    echo ""

    if $ask && tui_confirm "Show commands to revert these changes?" "no"; then
        echo ""
        echo -e "  ${STY_CYAN}# Remove user from i2c group${STY_RST}"
        echo -e "  sudo gpasswd -d \$(whoami) i2c"
        echo ""
        echo -e "  ${STY_CYAN}# Remove i2c module autoload${STY_RST}"
        echo -e "  sudo rm /etc/modules-load.d/i2c-dev.conf"
        echo ""
        if has_usable_systemd_user_manager; then
            echo -e "  ${STY_CYAN}# Disable ydotool${STY_RST}"
            echo -e "  systemctl --user disable ydotool"
        elif command -v sv &>/dev/null; then
            echo -e "  ${STY_CYAN}# Disable ydotool user service${STY_RST}"
            echo -e "  sv down ~/.config/service/ydotool"
        fi
        echo ""
        echo -e "  ${STY_CYAN}# Remove SDDM theme${STY_RST}"
        echo -e "  sudo rm -rf /usr/share/sddm/themes/ii-pixel"
        if [[ -f /etc/tmpfiles.d/inir-sddm.conf ]]; then
            echo -e "  sudo rm -rf /etc/tmpfiles.d/inir-sddm.conf /var/lib/inir/sddm"
        fi
        echo ""
        echo -e "  ${STY_CYAN}# Remove SDDM theme config drop-in${STY_RST}"
        echo -e "  sudo rm -f /etc/sddm.conf.d/99-inir-theme.conf /etc/sddm.conf.d/inir-theme.conf"
        if [[ -f /etc/sddm.conf.d/98-inir-greeter.conf ]]; then
            echo -e "  ${STY_CYAN}# Put the login screen back on the distribution's display server${STY_RST}"
            echo -e "  sudo rm -f /etc/sddm.conf.d/98-inir-greeter.conf && sudo rm -rf /usr/share/inir/sddm"
        fi
        echo ""
    fi
}

uninstall_show_packages() {
    echo ""
    tui_subtitle "Installed packages"
    echo ""
    echo -e "${STY_FAINT}iNiR may have installed these packages. Review before removing.${STY_RST}"
    echo ""

    # Detect distro
    local distro="${OS_GROUP_ID:-unknown}"
    [[ -z "$distro" || "$distro" == "unknown" ]] && detect_distro 2>/dev/null

    # Categorize packages by safety
    local safe_to_remove=()
    local ask_before_remove=()
    local keep_packages=()

    echo -e "${STY_CYAN}Package analysis:${STY_RST}"
    echo ""

    for cmd in "${!INIR_PACKAGES[@]}"; do
        # Skip if not installed
        command -v "$cmd" &>/dev/null || continue

        local meta="${INIR_PACKAGES[$cmd]}"
        IFS='|' read -r pkg_name pkg_desc pkg_usage <<< "$meta"
        
        local safety=$(get_package_removal_safety "$cmd")
        
        case "$safety" in
            safe)
                safe_to_remove+=("$pkg_name")
                echo -e "  ${STY_GREEN}✓${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_FAINT}Safe to remove (only used by iNiR)${STY_RST}"
                ;;
            ask)
                ask_before_remove+=("$pkg_name")
                echo -e "  ${STY_YELLOW}?${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_FAINT}May be used by other apps - check before removing${STY_RST}"
                ;;
            keep_qs)
                keep_packages+=("$pkg_name")
                echo -e "  ${STY_CYAN}⊘${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_YELLOW}KEEP: Other Quickshell configs detected${STY_RST}"
                ;;
            keep_session)
                keep_packages+=("$pkg_name")
                echo -e "  ${STY_RED}⊘${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_RED}KEEP: You are currently in a Niri session!${STY_RST}"
                ;;
            keep_user)
                keep_packages+=("$pkg_name")
                echo -e "  ${STY_CYAN}⊘${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_YELLOW}KEEP: Used by your system configuration${STY_RST}"
                ;;
            keep_deps)
                keep_packages+=("$pkg_name")
                echo -e "  ${STY_CYAN}⊘${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_YELLOW}KEEP: Required by other installed packages${STY_RST}"
                ;;
            *)
                ask_before_remove+=("$pkg_name")
                echo -e "  ${STY_YELLOW}?${STY_RST} $pkg_name - $pkg_desc"
                echo -e "    ${STY_FAINT}Unknown usage - check before removing${STY_RST}"
                ;;
        esac
    done

    echo ""
    
    # Show removal commands based on distro
    if [[ ${#safe_to_remove[@]} -gt 0 || ${#ask_before_remove[@]} -gt 0 ]]; then
        echo -e "${STY_CYAN}Removal commands:${STY_RST}"
        echo ""
        
        case "$distro" in
            arch)
                if [[ ${#safe_to_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_GREEN}# Safe to remove:${STY_RST}"
                    echo -e "  yay -R ${safe_to_remove[*]}"
                    echo ""
                fi
                if [[ ${#ask_before_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_YELLOW}# Check before removing:${STY_RST}"
                    echo -e "  # yay -R ${ask_before_remove[*]}"
                    echo ""
                fi
                ;;
            fedora)
                if [[ ${#safe_to_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_GREEN}# Safe to remove:${STY_RST}"
                    echo -e "  sudo dnf remove ${safe_to_remove[*]}"
                    echo ""
                fi
                if [[ ${#ask_before_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_YELLOW}# Check before removing:${STY_RST}"
                    echo -e "  # sudo dnf remove ${ask_before_remove[*]}"
                    echo ""
                fi
                echo -e "  ${STY_FAINT}# To disable COPRs:${STY_RST}"
                echo -e "  sudo dnf copr disable errornointernet/quickshell"
                echo -e "  sudo dnf copr disable yalter/niri"
                echo ""
                ;;
            debian|ubuntu)
                if [[ ${#safe_to_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_GREEN}# Safe to remove:${STY_RST}"
                    echo -e "  sudo apt remove ${safe_to_remove[*]}"
                    echo ""
                fi
                if [[ ${#ask_before_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_YELLOW}# Check before removing:${STY_RST}"
                    echo -e "  # sudo apt remove ${ask_before_remove[*]}"
                    echo ""
                fi
                echo -e "  ${STY_FAINT}# Compiled packages (in /usr/local/bin):${STY_RST}"
                echo -e "  # sudo rm /usr/local/bin/qs"
                echo -e "  # sudo rm /usr/local/bin/niri"
                echo ""
                ;;
            void)
                if [[ ${#safe_to_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_GREEN}# Safe to remove:${STY_RST}"
                    echo -e "  sudo xbps-remove -R ${safe_to_remove[*]}"
                    echo ""
                fi
                if [[ ${#ask_before_remove[@]} -gt 0 ]]; then
                    echo -e "  ${STY_YELLOW}# Check before removing:${STY_RST}"
                    echo -e "  # sudo xbps-remove -R ${ask_before_remove[*]}"
                    echo ""
                fi
                ;;
            aerynos)
                # One name moss does not know fails the whole removal: only what moss installed goes there.
                local moss_have=() home_built=() name
                local installed_list
                installed_list="$(moss pkg list --installed 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | awk '{print $1}')"
                for name in "${safe_to_remove[@]}" "${ask_before_remove[@]}"; do
                    grep -qxF "$name" <<< "$installed_list" && moss_have+=("$name")
                done
                if [[ ${#moss_have[@]} -gt 0 ]]; then
                    echo -e "  ${STY_YELLOW}# Check before removing:${STY_RST}"
                    echo -e "  # sudo moss pkg remove ${moss_have[*]}"
                    echo ""
                fi
                for name in "${XDG_DATA_HOME:-$HOME/.local/share}"/inir/providers/*; do
                    [[ -f "$name" ]] && home_built+=("${name##*/}")
                done
                if [[ ${#home_built[@]} -gt 0 ]]; then
                    echo -e "  ${STY_FAINT}# Built by iNiR into ~/.local (bin, lib, share): ${home_built[*]}${STY_RST}"
                    echo ""
                fi
                ;;
            *)
                echo -e "${STY_FAINT}Remove packages using your package manager.${STY_RST}"
                echo -e "${STY_FAINT}Check ~/.cargo/bin and ~/go/bin for tools installed there.${STY_RST}"
                echo ""
                ;;
        esac
    fi

    if [[ ${#keep_packages[@]} -gt 0 ]]; then
        echo -e "${STY_YELLOW}Packages marked KEEP should not be removed:${STY_RST}"
        echo -e "  ${keep_packages[*]}"
        echo ""
    fi

    case "$distro" in
        void) echo -e "${STY_FAINT}Tip: Run 'xbps-query -X <package>' to see reverse dependencies.${STY_RST}" ;;
        aerynos) echo -e "${STY_FAINT}Tip: Run 'moss pkg list --explicit' to see what you added yourself.${STY_RST}" ;;
        arch) echo -e "${STY_FAINT}Tip: Run 'pacman -Qi <package>' to inspect package dependencies.${STY_RST}" ;;
        debian|ubuntu) echo -e "${STY_FAINT}Tip: Run 'apt-cache rdepends <package>' to see reverse dependencies.${STY_RST}" ;;
        *) echo -e "${STY_FAINT}Review reverse dependencies with your package manager before removing shared tools.${STY_RST}" ;;
    esac
    echo ""
}

###############################################################################
# Main uninstall flow
###############################################################################

run_uninstall() {
    local _uninstall_start=$SECONDS
    local installed_mode
    local update_strategy
    local package_name
    echo ""
    tui_title "iNiR Uninstaller"
    echo ""

    # Safety: if no TTY available, force non-interactive safe mode
    # This prevents catastrophic removal when piped or run via SSH
    if $ask && ! tty -s 2>/dev/null; then
        echo -e "${STY_YELLOW}No interactive terminal detected — using safe mode${STY_RST}"
        echo -e "${STY_FAINT}(All shared configs will be preserved. Use -y flag for non-interactive uninstall.)${STY_RST}"
        echo ""
        ask=false
    fi

    # Check if installed
    if [[ ! -f "${INIR_CONFIG_DIR}/installed_true" ]] && \
       [[ ! -d "${XDG_CONFIG_HOME}/quickshell/inir" ]] && \
       [[ ! -f "${INIR_CONFIG_DIR}/version.json" ]] && \
       [[ ! -f "${XDG_BIN_HOME}/inir" ]]; then
        tui_warn "iNiR does not appear to be installed"
        return 1
    fi

    # Detect distro for package info
    detect_distro 2>/dev/null || true
    installed_mode=$(get_installed_install_mode)
    update_strategy=$(get_installed_update_strategy)
    package_name=$(get_installed_package_name)

    # Check for critical conditions
    local warnings=()
    
    if is_running_niri_session; then
        warnings+=("You are currently running a Niri session")
    fi
    
    if has_other_quickshell_configs; then
        warnings+=("Other Quickshell configurations detected")
    fi

    if [[ "$update_strategy" == "package-manager" ]]; then
        if [[ -n "$package_name" ]]; then
            warnings+=("Shell payload is externally managed by package: ${package_name}")
        else
            warnings+=("Shell payload is externally managed by your package manager")
        fi
    fi

    # Warning
    echo -e "${STY_RED}${STY_BOLD}⚠ WARNING${STY_RST}"
    echo ""
    echo "This will remove iNiR from your system."
    echo ""
    
    if [[ ${#warnings[@]} -gt 0 ]]; then
        echo -e "${STY_YELLOW}Important notices:${STY_RST}"
        for warn in "${warnings[@]}"; do
            echo -e "  ${STY_YELLOW}•${STY_RST} $warn"
        done
        echo ""
    fi
    
    echo -e "${STY_FAINT}What will happen:${STY_RST}"
    echo "  • iNiR shell configuration will be removed"
    if is_running_niri_session; then
        echo -e "  • ${STY_YELLOW}Your Niri session will continue (without the shell UI)${STY_RST}"
        echo -e "  • ${STY_YELLOW}Niri config will be preserved (you're using it!)${STY_RST}"
    else
        echo "  • Shared configs will be preserved unless you choose to remove them"
    fi
    if [[ "$update_strategy" == "package-manager" ]]; then
        echo "  • Externally managed shell packages will NOT be removed automatically"
        if [[ -n "$package_name" ]]; then
            echo "  • Remove package-managed payload separately: $package_name"
        fi
    else
        echo "  • System packages will NOT be removed automatically"
    fi
    echo ""

    # Confirm — in non-interactive mode (-y), skip confirmation
    if $ask; then
        if ! tui_confirm "Continue with uninstall?" "no"; then
            echo "Cancelled."
            return 0
        fi
    else
        echo -e "${STY_CYAN}Non-interactive mode: proceeding with safe uninstall...${STY_RST}"
    fi

    echo ""
    tui_divider
    echo ""

    # Create backup first
    local backup_dir
    if ! backup_dir=$(uninstall_create_backup) || [[ -z "$backup_dir" || ! -d "$backup_dir" ]]; then
        tui_warn "Backup failed; nothing was removed."
        return 1
    fi

    # Stop services
    uninstall_stop_services || return 1

    # Restore while the native CLI still exists. Keep the backup on any failure.
    uninstall_restore_preinstall_configs || return 1
    uninstall_remove_shell_integration || return 1

    uninstall_handle_shared_configs || return 1
    uninstall_handle_quickshell_shared || return 1
    uninstall_remove_inir_only || return 1
    uninstall_reload_user_systemd

    # Show manual steps (interactive only — don't overwhelm non-interactive output)
    if $ask; then
        uninstall_show_manual_steps
        uninstall_show_packages
    else
        echo ""
        echo -e "${STY_FAINT}Run './setup uninstall' interactively for package removal guidance.${STY_RST}"
    fi

    # Final message
    echo ""
    tui_divider
    echo ""

    printf "${STY_GREEN}${STY_BOLD}"
    cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║                                                              ║
║                  ✓ Uninstall Complete                        ║
║                                                              ║
╚══════════════════════════════════════════════════════════════╝
EOF
    printf "${STY_RST}"
    echo ""

    echo -e "${STY_CYAN}Safety backup from just before uninstall:${STY_RST}"
    echo -e "  $backup_dir"
    if [[ -d "$BACKUP_DIR" ]]; then
        echo -e "${STY_CYAN}Original pre-install backup:${STY_RST}"
        echo -e "  $BACKUP_DIR"
    fi
    echo ""
    echo -e "${STY_FAINT}To restore from backup:${STY_RST}"
    echo -e "  cp -r $backup_dir/quickshell-inir ${XDG_CONFIG_HOME}/quickshell/inir"
    echo ""
    local _total_elapsed=$(( SECONDS - _uninstall_start ))
    echo -e "${STY_FAINT}To reinstall iNiR:${STY_RST}"
    echo -e "  git clone https://github.com/snowarch/inir.git && cd inir && ./setup install"
    echo ""
    echo -e "${STY_FAINT}Total time: ${_total_elapsed}s${STY_RST}"
    echo ""
}

###############################################################################
# Quick uninstall (non-interactive, safe defaults)
###############################################################################

run_uninstall_quick() {
    echo ""
    tui_title "iNiR Quick Uninstall"
    echo ""

    echo -e "${STY_YELLOW}Quick uninstall will:${STY_RST}"
    echo "  • Remove iNiR-exclusive files only"
    echo "  • Keep all shared configs (Niri, themes, etc.)"
    echo "  • Keep all system packages"
    echo "  • Create a backup first"
    echo ""

    # -y is the go-ahead for the uninstall it was given to
    if $ask && ! tui_confirm "Continue?" "no"; then
        echo "Cancelled."
        return 0
    fi

    # Backup
    local backup_dir
    if ! backup_dir=$(uninstall_create_backup) || [[ -z "$backup_dir" || ! -d "$backup_dir" ]]; then
        tui_warn "Backup failed; nothing was removed."
        return 1
    fi

    # Stop services
    uninstall_stop_services || return 1

    # Remove only iNiR-exclusive files
    ask=false  # Disable prompts for shared configs
    uninstall_restore_preinstall_configs || return 1
    uninstall_remove_shell_integration || return 1
    uninstall_remove_inir_only || return 1
    uninstall_reload_user_systemd

    echo ""
    tui_success "iNiR removed. All shared configs and packages preserved."
    echo ""
    echo -e "${STY_CYAN}Backup:${STY_RST} $backup_dir"
    echo ""
}
