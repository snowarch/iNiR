# Doctor command for iNiR
# Diagnoses AND FIXES common issues
# This script is meant to be sourced.

# shellcheck shell=bash

doctor_passed=0
doctor_failed=0
doctor_fixed=0
doctor_missing_deps=()

# Ensure XDG paths are always defined (doctor can be sourced outside setup bootstrap)
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_BIN_HOME="${XDG_BIN_HOME:-$HOME/.local/bin}"
# Where Nix installs what a person or the system has: NixOS has no /usr/lib for plugins, and sets no LV2_PATH
DOCTOR_NIX_PROFILES=("$HOME/.nix-profile" "/etc/profiles/per-user/${USER:-$(id -un)}" /run/current-system/sw /nix/var/nix/profiles/default)

doctor_pass() {
    tui_success "$1"
    ((doctor_passed++)) || true
}

doctor_fail() {
    tui_error "$1"
    ((doctor_failed++)) || true
}

doctor_fix() {
    tui_warn "Fixed: $1"
    ((doctor_fixed++)) || true
}

doctor_detect_compositor_service() {
    if ! declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
            || ! has_usable_systemd_user_manager; then
        return 1
    fi

    # Both compositors iNiR runs on, one per line, as soon as either is installed
    # (the one installed later starts the shell too); only Niri's when the person
    # picked Niri alone.
    source "${REPO_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/compositor.sh" 2>/dev/null || return 1
    compositor_units
}

###############################################################################
# Checks
###############################################################################

check_dependencies() {
    local missing=()
    local missing_cmds=()
    # the list differs by distro (Void has no niri-session, Arch adds checkupdates): an update reaches here before
    # anything detected it, and Void then asked xbps for a niri-session package that doesn't exist
    detect_distro_quietly || true
    
    # Commands to check (command:friendly_name)
    # These are distro-agnostic - we check for the command, not the package
    # ALL dependencies are required — optional features still need their tools
    # installed to avoid user confusion when things silently don't work.
    local cmds=(
        "qs:Quickshell"
        "niri:Niri"
        "nmcli:NetworkManager"
        "wpctl:WirePlumber"
        "pw-dump:PipeWire tools"
        "jq:jq"
        "file:file"
        "rsync:rsync"
        "curl:curl"
        "unzip:unzip"
        "git:git"
        "python3:python3"
        "fish:fish"
        "magick:ImageMagick"
        "grim:grim"
        "cliphist:cliphist"
        "wl-copy:wl-clipboard"
        "wl-paste:wl-clipboard"
        "awww:awww"
        "awww-daemon:awww"
        "hyprpicker:hyprpicker"
        "playerctl:playerctl"
        "notify-send:libnotify"
        "flock:util-linux"
        "wlsunset:wlsunset"
        "easyeffects:EasyEffects"
        "cava:cava"
        "qalc:qalculate"
        "yt-dlp:yt-dlp"
        "socat:socat"
        "brightnessctl:brightnessctl"
        "slurp:slurp"
        "wf-recorder:wf-recorder"
        "ffmpeg:ffmpeg"
        "swappy:swappy"
        "tesseract:tesseract"
        "blueman-manager:Blueman"
        "gowall:gowall"
        "kwriteconfig6:KConfig"
        "ddcutil:ddcutil"
        "missioncenter:mission-center"
        "nm-connection-editor:nm-connection-editor"
        "xdg-settings:xdg-utils"
        "mpv:mpv"
        "swaylock:swaylock"
        "swayidle:swayidle"
        "songrec:SongRec"
        "trans:translate-shell"
    )

    # Arch's update service uses checkupdates from pacman-contrib. Other
    # distros have their own package managers, so treating it as a universal
    # runtime dependency creates a permanently-failing Doctor result.
    if [[ "${OS_GROUP_ID:-unknown}" == "arch" ]]; then
        cmds+=("checkupdates:pacman-contrib")
    fi
    # the login starts the shell through niri-session and niri.service; Void starts niri itself (docs/VOID.md)
    [[ "${OS_GROUP_ID:-unknown}" == "void" ]] || cmds+=("niri-session:Niri session")
    if [[ "${OS_GROUP_ID:-unknown}" == "void" ]]; then
        cmds+=(
            "ydotool:ydotool"
            "secret-tool:libsecret"
            "gnome-keyring-daemon:gnome-keyring"
            "powerprofilesctl:power-profiles-daemon"
        )
    fi

    # Check required commands
    for item in "${cmds[@]}"; do
        local cmd="${item%%:*}"
        local name="${item##*:}"
        # the shell's runtime is qs-rs as setup installs it, or Quickshell
        [[ "$cmd" == qs ]] && shell_qs >/dev/null && continue
        if ! command -v "$cmd" &>/dev/null; then
            missing+=("$name")
            missing_cmds+=("$cmd")
        fi
    done

    # the profile buttons' daemon where nothing manages power yet; Void lists it above
    case "${OS_GROUP_ID:-unknown}" in
        arch|fedora|debian|ubuntu|aerynos)
            if power_profiles_wanted; then
                missing+=("power-profiles-daemon")
                missing_cmds+=("power-profiles")
            fi
            ;;
    esac

    # AerynOS: what setup built into the home links against a /usr that moss replaces whole; a library that moved
    # leaves the command there but unable to start, so it is missing too
    if [[ "${OS_GROUP_ID:-unknown}" == "aerynos" ]]; then
        local built_path
        for cmd in hyprpicker swappy songrec blueman-manager; do
            built_path="$(command -v "$cmd" 2>/dev/null || true)"
            if [[ "$built_path" == "$HOME/"* ]] && ! home_build_runs "$built_path"; then
                missing+=("$cmd (rebuild)")
                missing_cmds+=("$cmd")
            fi
        done
    fi

    # Umbriel where setup built it (its record exists, sdata/lib/user-providers.sh): again once iNiR pins newer
    # commits, or when it or its portal stopped starting
    case "${OS_GROUP_ID:-unknown}" in
        aerynos|void)
            local repo="${REPO_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}"
            if [[ -f "$(umbriel_build_record)" ]] && source "$repo/scripts/lib/compositor.sh" 2>/dev/null \
                && compositor_umbriel_wanted && ! umbriel_build_current; then
                missing+=("umbriel (rebuild)")
                missing_cmds+=("umbriel")
            fi
            ;;
    esac

    # Void's source provider is version-pinned, so an old binary is also a
    # repairable dependency rather than merely an available command.
    if [[ "${OS_GROUP_ID:-unknown}" == "void" ]]; then
        local qml_root webengine_qml_found=false layershell_qml_found=false
        for qml_root in /usr/lib/qt6/qml /usr/lib64/qt6/qml /usr/local/lib/qt6/qml /usr/local/lib64/qt6/qml; do
            [[ -f "$qml_root/QtWebEngine/qmldir" ]] && webengine_qml_found=true
            [[ -f "$qml_root/org/kde/layershell/qmldir" ]] && layershell_qml_found=true
        done
        if [[ "$webengine_qml_found" != true ]]; then
            missing+=("Qt WebEngine QML")
            missing_cmds+=("qt-webengine")
        fi
        if [[ "$layershell_qml_found" != true ]]; then
            missing+=("LayerShellQt QML")
            missing_cmds+=("layer-shell-qt")
        fi

        # Older Void Darkly provider builds disabled KDecoration support. The
        # style itself still loaded, but darkly-settings6 then failed when it
        # tried to load the decoration settings KCM. Treat that partial install
        # as repairable so normal updates can rebuild the complete provider.
        local darkly_kcm_found=false darkly_plugin_root
        for darkly_plugin_root in \
            "$(qtpaths6 --plugin-dir 2>/dev/null || true)" \
            /usr/lib64/qt6/plugins \
            /usr/lib/qt6/plugins \
            /usr/lib/x86_64-linux-gnu/qt6/plugins; do
            [[ -n "$darkly_plugin_root" ]] || continue
            if [[ -f "$darkly_plugin_root/org.kde.kdecoration3.kcm/kcm_darklydecoration.so" ]]; then
                darkly_kcm_found=true
                break
            fi
        done
        if [[ "$darkly_kcm_found" != true ]]; then
            missing+=("Darkly settings KCM")
            missing_cmds+=("darkly")
        fi

        local doctor_repo_root void_ydotool_version installed_ydotool_version
        doctor_repo_root="${REPO_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)}"
        void_ydotool_version="$(sed -n 's/^YDOTOOL_VERSION="\([^"]*\)"/\1/p' "$doctor_repo_root/sdata/dist-void/install-deps.sh")"
        installed_ydotool_version="$(ydotoold --version 2>/dev/null || true)"
        if [[ -n "$void_ydotool_version" && "$installed_ydotool_version" != "v${void_ydotool_version}" ]] \
                && [[ " ${missing_cmds[*]} " != *" ydotool "* ]]; then
            missing+=("ydotool v${void_ydotool_version}")
            missing_cmds+=("ydotool")
        fi
    fi

    # EasyEffects can expose Equalizer settings through its local server even
    # when the actual LSP LV2 DSP backend is absent. Check the bundle itself so
    # Doctor repairs the capability the native iNiR equalizer depends on.
    local lsp_lv2_found=false lsp_dir
    # LV2_PATH first, as LV2 hosts read it, then the Nix profiles (NixOS sets no LV2_PATH and has no /usr/lib/lv2)
    local -a lv2_dirs=() nix_profile
    IFS=: read -r -a lv2_dirs <<<"${LV2_PATH:-}"
    for nix_profile in "${DOCTOR_NIX_PROFILES[@]}"; do lv2_dirs+=("$nix_profile/lib/lv2"); done
    for lsp_dir in "${lv2_dirs[@]}" /usr/lib/lv2 /usr/lib64/lv2 /usr/local/lib/lv2 /usr/local/lib64/lv2; do
        if compgen -G "$lsp_dir/lsp-plugins*.lv2" >/dev/null \
                || compgen -G "$lsp_dir/lsp*.lv2" >/dev/null; then
            lsp_lv2_found=true
            break
        fi
    done
    # The upstream EasyEffects Flatpak bundles its plugin set inside the sandbox,
    # so a Flatpak-only install must not be diagnosed from the host LV2 paths.
    if [[ "$lsp_lv2_found" != true ]] \
            && ! command -v easyeffects >/dev/null 2>&1 \
            && command -v flatpak >/dev/null 2>&1 \
            && flatpak info com.github.wwmm.easyeffects >/dev/null 2>&1; then
        lsp_lv2_found=true
    fi
    if [[ "$lsp_lv2_found" != true ]]; then
        missing+=("Linux Studio Plugins LV2")
        missing_cmds+=("lsp-plugins-lv2")
    fi

    # Not commands either: Qt apps take the theme's colors through plasma-integration's platform theme, and emoji
    # need a color font (the Qt theming and font steps say why). Here an update installs them.
    local qt_plugins qt_theme_found=false
    local -a qt_path=()
    IFS=: read -r -a qt_path <<<"${QT_PLUGIN_PATH:-}"
    for nix_profile in "${DOCTOR_NIX_PROFILES[@]}"; do qt_path+=("$nix_profile/lib/qt-6/plugins"); done
    for qt_plugins in "$(qtpaths6 --plugin-dir 2>/dev/null || qtpaths --plugin-dir 2>/dev/null || true)" \
            "${qt_path[@]}" "$HOME/.local/lib/qt6/plugins" /usr/lib/qt6/plugins /usr/lib64/qt6/plugins /usr/lib/x86_64-linux-gnu/qt6/plugins; do
        if [[ -n "$qt_plugins" && -f "$qt_plugins/platformthemes/KDEPlasmaPlatformTheme6.so" ]]; then
            qt_theme_found=true
            break
        fi
    done
    if [[ "$qt_theme_found" != true ]]; then
        missing+=("plasma-integration")
        missing_cmds+=("plasma-integration")
    fi
    # The platform theme opens KDE apps' Open With dialog through keditfiletype (the Qt theming step fails without it).
    if ! command -v keditfiletype &>/dev/null && ! command -v keditfiletype6 &>/dev/null; then
        missing+=("kde-cli-tools")
        missing_cmds+=("kde-cli-tools")
    fi
    if command -v fc-list &>/dev/null && ! fc-list : family 2>/dev/null | grep -qi 'Noto Color Emoji'; then
        missing+=("Noto Color Emoji")
        missing_cmds+=("font-noto-color-emoji")
    fi

    # Tesseract itself can be installed while the language data iNiR exposes in
    # Settings is absent. Treat those models as first-class dependencies so an
    # existing install can be repaired instead of failing every OCR attempt.
    local tesseract_langs=""
    if command -v tesseract &>/dev/null; then
        tesseract_langs="$(tesseract --list-langs 2>/dev/null | tail -n +2)"
        local inir_tessdata="${XDG_DATA_HOME:-$HOME/.local/share}/inir/tessdata"
        if [[ -d "$inir_tessdata" ]]; then
            local cached_model
            for cached_model in "$inir_tessdata"/*.traineddata; do
                [[ -e "$cached_model" ]] || continue
                tesseract_langs+=$'\n'"$(basename "$cached_model" .traineddata)"
            done
        fi
    fi
    local ocr_models=(
        "eng:ocr-eng:OCR English data"
        "spa:ocr-spa:OCR Spanish data"
        "rus:ocr-rus:OCR Russian data"
        "jpn:ocr-jpn:OCR Japanese data"
        "jpn_vert:ocr-jpn-vert:OCR Japanese vertical data"
        "chi_sim:ocr-chi-sim:OCR Simplified Chinese data"
        "chi_sim_vert:ocr-chi-sim-vert:OCR Simplified Chinese vertical data"
        "chi_tra:ocr-chi-tra:OCR Traditional Chinese data"
        "chi_tra_vert:ocr-chi-tra-vert:OCR Traditional Chinese vertical data"
    )
    local ocr_spec ocr_lang ocr_id ocr_name
    for ocr_spec in "${ocr_models[@]}"; do
        IFS=: read -r ocr_lang ocr_id ocr_name <<<"$ocr_spec"
        if ! grep -Fxq "$ocr_lang" <<<"$tesseract_langs"; then
            missing+=("$ocr_name")
            missing_cmds+=("$ocr_id")
        fi
    done
    
    if [[ ${#missing[@]} -eq 0 ]]; then
        doctor_missing_deps=()
        doctor_pass "All dependencies available"
    else
        # Keep command identifiers here (qs, niri, wl-copy, etc.) because
        # setup/update installers map these keys to distro package names.
        doctor_missing_deps=("${missing_cmds[@]}")
        doctor_fail "Missing: ${missing[*]}"
        
        # Provide distro-specific install hints
        case "${OS_GROUP_ID:-unknown}" in
            arch)
                echo -e "    ${STY_FAINT}Run: ./setup install (installs the matching Arch packages)${STY_RST}"
                ;;
            fedora)
                echo -e "    ${STY_FAINT}Run: sudo dnf install ... (see ./setup install)${STY_RST}"
                ;;
            debian|ubuntu)
                echo -e "    ${STY_FAINT}Run: sudo apt install ... (see ./setup install)${STY_RST}"
                ;;
            void)
                echo -e "    ${STY_FAINT}Run: ./setup install (repairs the matching XBPS providers)${STY_RST}"
                ;;
            aerynos)
                echo -e "    ${STY_FAINT}Run: ./setup install (installs the matching moss packages)${STY_RST}"
                ;;
            *)
                echo -e "    ${STY_FAINT}Install these tools using your package manager${STY_RST}"
                ;;
        esac
    fi
}

check_graphics_stack() {
    if [[ "${OS_GROUP_ID:-unknown}" != "void" ]]; then
        doctor_pass "Graphics preflight not required for ${OS_GROUP_ID:-this distro}"
        return 0
    fi

    local probe="${DOTS_CORE_CONFDIR:-.}/scripts/check-void-graphics.sh"
    if [[ ! -f "$probe" && -f ./scripts/check-void-graphics.sh ]]; then
        probe="./scripts/check-void-graphics.sh"
    fi
    if [[ ! -f "$probe" ]]; then
        doctor_fail "Void graphics preflight helper is missing"
        return 1
    fi

    local output rc=0
    output="$(bash "$probe" 2>&1)" || rc=$?
    if [[ $rc -eq 0 ]]; then
        doctor_pass "${output%%$'\n'*}"
        return 0
    fi

    doctor_fail "${output%%$'\n'*}"
    if [[ "$output" == *$'\n'* ]]; then
        printf '%s\n' "${output#*$'\n'}"
    fi
    return "$rc"
}

get_missing_dependencies() {
    doctor_missing_deps=()
    check_dependencies
    printf '%s\n' "${doctor_missing_deps[*]}"
}

doctor_runtime_missing_reported=false

doctor_repo_root() {
    if [[ -n "${REPO_ROOT:-}" && -f "${REPO_ROOT}/shell.qml" ]]; then
        printf '%s' "$REPO_ROOT"
        return 0
    fi

    local guessed
    guessed="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd)"
    if [[ -n "$guessed" && -f "$guessed/shell.qml" ]]; then
        printf '%s' "$guessed"
        return 0
    fi

    return 1
}

doctor_fallback_wallpaper() {
    local runtime_dir
    local repo_root
    local search_dirs=()

    runtime_dir="$(doctor_runtime_dir)"
    [[ -n "$runtime_dir" ]] && search_dirs+=("$runtime_dir/assets/wallpapers")

    repo_root="$(doctor_repo_root || true)"
    [[ -n "$repo_root" ]] && search_dirs+=("$repo_root/assets/wallpapers")

    local dir
    local candidate
    for dir in "${search_dirs[@]}"; do
        [[ -d "$dir" ]] || continue
        while IFS= read -r -d '' candidate; do
            if [[ -f "$candidate" && -s "$candidate" ]]; then
                printf '%s' "$candidate"
                return 0
            fi
        done < <(find "$dir" -maxdepth 1 -type f \
            \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) \
            -print0 2>/dev/null)
    done

    return 1
}

doctor_runtime_dir() {
    local target
    target="$(get_runtime_shell_dir)"
    if [[ -n "$target" && -f "$target/shell.qml" ]]; then
        printf '%s' "$target"
    fi
}

doctor_runtime_dir_or_fail() {
    local check_name="${1:-}"
    local target
    target="$(doctor_runtime_dir)"
    if [[ -n "$target" ]]; then
        printf '%s' "$target"
        return 0
    fi

    if [[ "$doctor_runtime_missing_reported" != true ]]; then
        tui_error "Runtime payload missing (run ./setup install)"
        ((doctor_failed++)) || true
        doctor_runtime_missing_reported=true
    fi

    if [[ -n "$check_name" ]]; then
        tui_info "$check_name skipped (runtime payload missing)"
    fi

    return 1
}

check_critical_files() {
    local target
    target="$(doctor_runtime_dir)"
    if [[ -z "$target" ]]; then
        doctor_runtime_dir_or_fail "Critical files"
        return 0
    fi
    local critical=("shell.qml" "GlobalStates.qml" "modules/common/Config.qml" "services/NiriService.qml")
    local missing=0
    
    for file in "${critical[@]}"; do
        [[ ! -f "$target/$file" ]] && { doctor_fail "Missing: $file"; ((missing++)) || true; }
    done

    # families come from the hub: the one in use, and every plugin linked in, must reach its plugin.json
    local family="ii" config="${DOTS_CORE_CONFDIR}/config.json" link
    if [[ -f "$config" ]]; then
        # no jq or a broken config: the family can't be told, so it isn't judged
        command -v jq &>/dev/null \
            && family="$(jq -r 'if (.panelFamily | type) == "string" and .panelFamily != "" then .panelFamily else "ii" end' \
                "$config" 2>/dev/null)" || family=""
    fi
    if [[ -n "$family" && ! -f "$target/modules/$family/plugin.json" ]]; then
        doctor_fail "Desktop family not installed: $family (run: inir hub install $family)"
        ((missing++)) || true
    fi
    for link in "$target"/modules/*; do
        [[ -L "$link" && ! -e "$link" ]] || continue
        doctor_fail "Plugin link broken: modules/${link##*/} (run: inir hub install ${link##*/})"
        ((missing++)) || true
    done

    [[ $missing -eq 0 ]] && doctor_pass "Critical files present"
}

check_script_permissions() {
    local target
    target="$(doctor_runtime_dir)"
    if [[ -z "$target" ]]; then
        doctor_runtime_dir_or_fail "Script permissions"
        return 0
    fi
    target="${target}/scripts"
    [[ ! -d "$target" ]] && return 0
    
    local bad=$(find "$target" \( -name "*.sh" -o -name "*.fish" -o \( -name "*.py" ! -name "test-*.py" \) \) ! -executable 2>/dev/null | wc -l)
    
    if [[ $bad -gt 0 ]]; then
        find "$target" \( -name "*.sh" -o -name "*.fish" -o \( -name "*.py" ! -name "test-*.py" \) \) -exec chmod +x {} \;
        doctor_fix "Fixed permissions on $bad script(s)"
    else
        doctor_pass "Script permissions OK"
    fi
}

check_repo_checkout_state() {
    local installed_strategy
    installed_strategy="$(get_installed_update_strategy)"

    if [[ "$installed_strategy" == "package-manager" ]]; then
        doctor_pass "Repo checkout state not required for package-managed installs"
        return 0
    fi

    if [[ ! -e "${REPO_ROOT}/.git" ]]; then
        doctor_fail "Repo checkout is missing git metadata"
        echo -e "    ${STY_FAINT}Run setup from a real iNiR checkout, not a random copy${STY_RST}"
        return 1
    fi

    local branch tracked_branch update_rc=0
    branch="$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")"
    tracked_branch="$(get_update_tracking_branch 2>/dev/null || echo "main")"

    if [[ "$branch" == "HEAD" ]]; then
        doctor_fail "Repo checkout is detached HEAD"
        echo -e "    ${STY_FAINT}setup update cannot pull automatically until you check out a branch${STY_RST}"
        return 1
    fi

    if declare -F check_remote_updates >/dev/null 2>&1; then
        check_remote_updates || update_rc=$?
        case "$update_rc" in
            0)
                doctor_pass "Repo checkout behind origin/${tracked_branch} (update available)"
                echo -e "    ${STY_FAINT}Run: ./setup update${STY_RST}"
                ;;
            1)
                doctor_pass "Repo checkout tracks origin/${tracked_branch}"
                ;;
            2)
                doctor_pass "Repo remote check skipped"
                ;;
            3)
                doctor_pass "Repo checkout has local commits ahead of origin/${tracked_branch}"
                ;;
            4)
                doctor_fail "Repo checkout diverged from origin/${tracked_branch}"
                if declare -F is_upstream_rewrite_divergence >/dev/null 2>&1 \
                        && is_upstream_rewrite_divergence "$tracked_branch"; then
                    echo -e "    ${STY_FAINT}Git recorded an upstream force-push; a clean checkout can be recovered automatically.${STY_RST}"
                fi
                if declare -F show_repo_realign_guidance >/dev/null 2>&1; then
                    show_repo_realign_guidance "$tracked_branch"
                else
                    echo -e "    ${STY_FAINT}Run: inir update --realign${STY_RST}"
                fi
                ;;
        esac
    else
        doctor_pass "Repo remote check unavailable in this context"
    fi

    if [[ "$branch" != "main" && "$branch" != "master" && "$branch" != "prerelease" ]]; then
        tui_warn "Tracking neither stable nor prerelease: ${branch}"
    fi
}

check_launcher_health() {
    # The shell runs the inir binary (docs/adr/0007), the one this base was proved with or a newer one.
    if declare -F inir_cli_outdated >/dev/null 2>&1 && inir_cli_outdated; then
        if install_inir_cli_binary >/dev/null 2>&1 && ! inir_cli_outdated; then
            doctor_fix "Installed the inir command"
        else
            doctor_fail "The inir command is missing or older than this iNiR; iNiR runs on it"
            echo -e "    ${STY_FAINT}Run: ./setup update (it downloads it from github.com)${STY_RST}"
            return 1
        fi
    fi

    local installed_strategy
    installed_strategy="$(get_installed_update_strategy)"

    local launcher_cmd expected_launcher repo_launcher runtime_launcher
    launcher_cmd="$(command -v inir 2>/dev/null || true)"
    expected_launcher="${XDG_BIN_HOME}/inir"
    repo_launcher="${REPO_ROOT}/scripts/inir"
    runtime_launcher="$(doctor_runtime_dir 2>/dev/null)/scripts/inir"

    if [[ "$installed_strategy" == "package-manager" ]]; then
        if [[ -n "$launcher_cmd" ]]; then
            doctor_pass "Launcher available"
        else
            doctor_fail "inir launcher not found in PATH"
            echo -e "    ${STY_FAINT}Run the package install flow again, or install the launcher manually${STY_RST}"
        fi
        return 0
    fi

    if [[ ! -f "$repo_launcher" ]]; then
        if [[ -n "$launcher_cmd" || -x "$runtime_launcher" ]]; then
            doctor_pass "Launcher available"
        else
            doctor_fail "Launcher missing"
        fi
        return 0
    fi

    if [[ ! -x "$expected_launcher" ]]; then
        if declare -F sync_launcher_from_repo >/dev/null 2>&1; then
            sync_launcher_from_repo >/dev/null 2>&1 || true
        fi
        if [[ -x "$expected_launcher" ]]; then
            doctor_fix "Installed launcher to ${expected_launcher}"
        else
            doctor_fail "Launcher missing: ${expected_launcher}"
            echo -e "    ${STY_FAINT}Run: ./setup install${STY_RST}"
            return 1
        fi
    fi

    if ! cmp -s "$repo_launcher" "$expected_launcher" 2>/dev/null; then
        if declare -F sync_launcher_from_repo >/dev/null 2>&1; then
            sync_launcher_from_repo >/dev/null 2>&1 || true
        fi
        if cmp -s "$repo_launcher" "$expected_launcher" 2>/dev/null; then
            doctor_fix "Refreshed launcher from repo"
        else
            doctor_fail "Launcher content differs from repo"
            echo -e "    ${STY_FAINT}Expected: ${expected_launcher}${STY_RST}"
            return 1
        fi
    fi

    if [[ -z "$launcher_cmd" ]]; then
        doctor_fail "Launcher not in PATH"
        echo -e "    ${STY_FAINT}Installed launcher exists at ${expected_launcher}${STY_RST}"
        return 1
    fi

    local launcher_real
    launcher_real="$(readlink -f "$launcher_cmd" 2>/dev/null || printf '%s' "$launcher_cmd")"
    if ! cmp -s "$repo_launcher" "$launcher_real" 2>/dev/null; then
        doctor_fail "PATH resolves an outdated launcher: ${launcher_cmd}"
        echo -e "    ${STY_FAINT}Expected launcher content from ${repo_launcher}${STY_RST}"
        return 1
    fi

    if declare -F sync_user_desktop_integration_from_repo >/dev/null 2>&1; then
        if sync_user_desktop_integration_from_repo; then
            if [[ "${INIR_DESKTOP_INTEGRATION_CHANGED:-0}" -gt 0 ]]; then
                doctor_fix "Refreshed desktop integration"
            fi
        else
            doctor_fail "Could not refresh desktop integration"
            return 1
        fi
    fi

    doctor_pass "Launcher current"
}

check_user_config() {
    local config="${DOTS_CORE_CONFDIR}/config.json"
    
    if [[ ! -f "$config" ]]; then
        doctor_pass "User config (using defaults)"
        return 0
    fi
    
    if command -v jq &>/dev/null && ! jq empty "$config" 2>/dev/null; then
        doctor_fail "Invalid JSON: $config"
        echo -e "    ${STY_FAINT}Backup and delete to reset${STY_RST}"
    else
        doctor_pass "User config valid"
    fi
}

check_state_directories() {
    local dirs=("${XDG_STATE_HOME}/quickshell/user" "${XDG_CACHE_HOME}/quickshell" "${DOTS_CORE_CONFDIR}")
    local created=0
    
    for dir in "${dirs[@]}"; do
        [[ ! -d "$dir" ]] && { mkdir -p "$dir"; ((created++)) || true; }
    done
    
    [[ $created -gt 0 ]] && doctor_fix "Created $created directory(ies)" || doctor_pass "State directories exist"
}

check_helpers() {
    # inir-accel answers the Go helpers v2.33 compiled: an accel that moved leaves a hook
    if ! prebuilt_accel_hooks_ok; then
        prebuilt_accel_hooks
        doctor_fix "inir-accel hooks match what is installed again"
    fi

    if [[ -x "$(ytdlp_dir)/yt-dlp" ]]; then
        doctor_pass "yt-dlp OK"
    elif install-ytdlp >/dev/null 2>&1 && [[ -x "$(ytdlp_dir)/yt-dlp" ]]; then
        doctor_fix "Installed current yt-dlp for YT Music"
    elif ! ytdlp_build >/dev/null && command -v yt-dlp >/dev/null 2>&1; then
        doctor_pass "yt-dlp OK (the distro's: no upstream build for this machine)"
    else
        doctor_fail "yt-dlp missing for YT Music (inir doctor installs it once online)"
    fi

    local deno_bin
    deno_bin="$(command -v deno 2>/dev/null || true)"
    if ytmusic-deno-compatible "$deno_bin"; then
        doctor_pass "YT Music JS runtime OK"
    elif ensure-ytmusic-js-runtime; then
        doctor_fix "Installed current Deno runtime for YT Music"
    else
        doctor_fail "YT Music JS runtime unavailable"
    fi
}

check_fonts() {
    # Font families required by the shell at runtime.
    # Derived from Appearance.qml font.family.* and Looks.qml font.family.*.
    #
    # Format: "fc-list query pattern : display name : criticality"
    #   criticality: critical  = shell UI is broken without it (icons unreadable)
    #                important = significant visual degradation
    #                optional  = nice-to-have, fallback acceptable

    local critical_fonts=(
        "Material Symbols Rounded:Material Symbols Rounded:critical"
        "JetBrainsMono Nerd:JetBrainsMono Nerd Font:critical"
    )

    local important_fonts=(
        "Roboto Flex:Roboto Flex:important"
        "Gabarito:Gabarito:important"
        "Oxanium:Oxanium:important"
        "Noto Color Emoji:Noto Color Emoji:important"
    )

    local optional_fonts=(
        "Rubik:Rubik:optional"
        "Space Grotesk:Space Grotesk:optional"
        "Readex Pro:Readex Pro:optional"
    )

    if ! command -v fc-list &>/dev/null; then
        doctor_fail "fontconfig not installed (cannot verify fonts)"
        return 1
    fi

    # the faces the runtime and its plugins ship, linked first: an update checks here before the new shell has done
    # it, and every update said "Configured fonts unavailable: Geist" for a family it had just installed (11-04)
    local runtime_fonts
    runtime_fonts="$(doctor_runtime_dir)"
    if [[ -n "$runtime_fonts" && -f "$runtime_fonts/scripts/colors/link-bundled-fonts.sh" ]]; then
        bash "$runtime_fonts/scripts/colors/link-bundled-fonts.sh" >/dev/null 2>&1 || true
    fi

    local fc_cache
    fc_cache="$(fc-list : family 2>/dev/null)"
    local user_font_dir="${XDG_DATA_HOME}/fonts"

    mkdir -p "$user_font_dir"

    local missing_critical=()
    local missing_important=()
    local missing_optional=()
    local missing_configured=()

    _font_installed() {
        echo "$fc_cache" | grep -qi "$1"
    }

    for entry in "${critical_fonts[@]}"; do
        local pattern="${entry%%:*}"
        local rest="${entry#*:}"
        local display="${rest%%:*}"
        _font_installed "$pattern" || missing_critical+=("$display")
    done

    for entry in "${important_fonts[@]}"; do
        local pattern="${entry%%:*}"
        local rest="${entry#*:}"
        local display="${rest%%:*}"
        _font_installed "$pattern" || missing_important+=("$display")
    done

    for entry in "${optional_fonts[@]}"; do
        local pattern="${entry%%:*}"
        local rest="${entry#*:}"
        local display="${rest%%:*}"
        _font_installed "$pattern" || missing_optional+=("$display")
    done

    local config_file="${DOTS_CORE_CONFDIR}/config.json"
    if [[ -f "$config_file" ]] && command -v jq &>/dev/null; then
        local configured_font font_keys runtime manifest
        # Material's fonts are the base config's; every other family names its setting and the font it falls back to
        # in plugin.json (settings.font); one broken manifest costs only its own family
        runtime="$(doctor_runtime_dir)"
        font_keys="$(for manifest in ${runtime:+"$runtime"/modules/*/plugin.json}; do
            jq -c '.settings.font? | select(type == "object" and (.key | type) == "string" and .key != "")' \
                "$manifest" 2>/dev/null
        done | jq -sc . 2>/dev/null)"
        while IFS= read -r configured_font; do
            [[ -n "$configured_font" ]] || continue
            case "${configured_font,,}" in
                sans|sans-serif|serif|monospace|system-ui|auto) continue ;;
            esac
            _font_installed "$configured_font" || missing_configured+=("$configured_font")
        done < <(jq -r --argjson keys "${font_keys:-[]}" '[
            .appearance.typography.mainFont,
            .appearance.typography.titleFont,
            .appearance.typography.monospaceFont,
            ($keys[] as $f | (try getpath($f.key | split(".")) catch null) as $v
                | if ($v | type) == "string" and $v != "" then $v else $f.fallback end)
        ] | .[] | select(type == "string" and length > 0)' "$config_file" 2>/dev/null | sort -u)
    fi

    local total_missing=$(( ${#missing_critical[@]} + ${#missing_important[@]} + ${#missing_configured[@]} ))

    if [[ $total_missing -eq 0 && ${#missing_optional[@]} -eq 0 ]]; then
        doctor_pass "All fonts installed"
        return 0
    fi

    if [[ ${#missing_optional[@]} -gt 0 && $total_missing -eq 0 ]]; then
        tui_warn "Optional fonts missing: ${missing_optional[*]}"
        doctor_pass "Required and configured fonts OK"
        return 0
    fi

    # Try to auto-fix before reporting failures
    local can_fix=false
    if declare -F _try_install_font_package &>/dev/null; then
        can_fix=true
    fi

    if $can_fix && [[ $total_missing -gt 0 ]]; then
        local fixed=0

        for font in "${missing_critical[@]}" "${missing_important[@]}"; do
            case "$font" in
                "Material Symbols Rounded")
                    _try_install_font_package "ttf-material-symbols-variable" "Material Symbols Rounded" && ((fixed++)) || true ;;
                "JetBrainsMono Nerd Font")
                    _try_install_font_package "ttf-jetbrains-mono-nerd" "JetBrainsMono Nerd Font" && ((fixed++)) || true ;;
                "Roboto Flex")
                    _try_install_font_package "ttf-roboto-flex" "Roboto Flex" && ((fixed++)) || true ;;
                "Rubik")
                    _try_install_font_package "ttf-rubik-vf" "Rubik" && ((fixed++)) || true ;;
                "Space Grotesk")
                    _try_install_font_package "otf-space-grotesk" "Space Grotesk" && ((fixed++)) || true ;;
                "Readex Pro")
                    _try_install_font_package "ttf-readex-pro" "Readex Pro" && ((fixed++)) || true ;;
                "Gabarito")
                    _try_install_font_package "ttf-gabarito-git" "Gabarito" && ((fixed++)) || true ;;
                "Oxanium")
                    _try_install_font_package "ttf-oxanium" "Oxanium" && ((fixed++)) || true ;;
                "Noto Color Emoji")
                    _try_install_font_package "noto-fonts-emoji" "Noto Color Emoji" && ((fixed++)) || true ;;
            esac
        done

        if [[ $fixed -gt 0 ]]; then
            fc-cache -f "$user_font_dir" 2>/dev/null || true
            fc-cache -f 2>/dev/null || true
            doctor_fix "Installed $fixed font(s)"
        fi
    fi

    # Re-check all fonts after fix attempt
    fc_cache="$(fc-list : family 2>/dev/null)"
    local still_critical=()
    local still_important=()
    local still_configured=()

    for entry in "${critical_fonts[@]}"; do
        local pattern="${entry%%:*}"
        local rest="${entry#*:}"
        local display="${rest%%:*}"
        _font_installed "$pattern" || still_critical+=("$display")
    done

    for entry in "${important_fonts[@]}"; do
        local pattern="${entry%%:*}"
        local rest="${entry#*:}"
        local display="${rest%%:*}"
        _font_installed "$pattern" || still_important+=("$display")
    done

    local configured_font
    for configured_font in "${missing_configured[@]}"; do
        _font_installed "$configured_font" || still_configured+=("$configured_font")
    done

    if [[ ${#still_critical[@]} -gt 0 ]]; then
        doctor_fail "CRITICAL fonts missing: ${still_critical[*]}"
        echo -e "    ${STY_FAINT}Shell icons will be broken without these${STY_RST}"
    fi

    if [[ ${#still_important[@]} -gt 0 ]]; then
        doctor_fail "Important fonts missing: ${still_important[*]}"
        echo -e "    ${STY_FAINT}Install manually or run: ./setup install${STY_RST}"
    fi

    if [[ ${#still_configured[@]} -gt 0 ]]; then
        doctor_fail "Configured fonts unavailable: ${still_configured[*]}"
        echo -e "    ${STY_FAINT}Choose an installed family or install the selected font${STY_RST}"
    fi

    if [[ ${#still_critical[@]} -eq 0 && ${#still_important[@]} -eq 0 && ${#still_configured[@]} -eq 0 ]]; then
        doctor_pass "All required and configured fonts OK"
    fi

    if [[ ${#missing_optional[@]} -gt 0 ]]; then
        tui_warn "Optional fonts missing: ${missing_optional[*]}"
    fi
}

_try_install_font_package() {
    local pkg_name="$1"
    local display_name="$2"

    if [[ "${OS_GROUP_ID:-unknown}" == "arch" ]]; then
        local helper=""
        command -v yay &>/dev/null && helper="yay"
        command -v paru &>/dev/null && helper="paru"
        if [[ -n "$helper" ]]; then
            $helper -S --noconfirm --needed "$pkg_name" &>/dev/null && return 0
        fi
    fi

    local font_dir="${XDG_DATA_HOME}/fonts"
    mkdir -p "$font_dir"

    case "$display_name" in
        "Material Symbols "*)
            local glyph_set="${display_name##* }"
            curl -fsSL -o "$font_dir/MaterialSymbols${glyph_set}.ttf" \
                "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbols${glyph_set}%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf" 2>/dev/null
            ;;
        "JetBrainsMono Nerd Font")
            local tmp_nf="${TMPDIR:-/tmp}/nerdfonts-$$"
            mkdir -p "$tmp_nf"
            if curl -fsSL -o "$tmp_nf/JetBrainsMono.zip" \
                "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip" 2>/dev/null; then
                unzip -o "$tmp_nf/JetBrainsMono.zip" -d "$font_dir" >/dev/null 2>&1
                rm -rf "$tmp_nf"
                return 0
            fi
            rm -rf "$tmp_nf"
            ;;
        "Roboto Flex")
            local tmp="${TMPDIR:-/tmp}/roboto-flex-$$"
            mkdir -p "$tmp"
            if curl -fsSL -o "$tmp/roboto-flex.zip" \
                "https://github.com/googlefonts/roboto-flex/releases/download/3.200/roboto-flex-fonts.zip" 2>/dev/null; then
                unzip -o -j "$tmp/roboto-flex.zip" "roboto-flex-fonts/fonts/variable/*.ttf" -d "$font_dir" >/dev/null 2>&1
                rm -rf "$tmp"
                return 0
            fi
            rm -rf "$tmp"
            ;;
        "Readex Pro")
            curl -fsSL -o "$font_dir/ReadexPro.ttf" \
                "https://github.com/google/fonts/raw/main/ofl/readexpro/ReadexPro%5BHEXP%2Cwght%5D.ttf" 2>/dev/null && return 0
            ;;
        "Space Grotesk")
            curl -fsSL -o "$font_dir/SpaceGrotesk.ttf" \
                "https://github.com/google/fonts/raw/main/ofl/spacegrotesk/SpaceGrotesk%5Bwght%5D.ttf" 2>/dev/null && return 0
            ;;
        "Rubik")
            curl -fsSL -o "$font_dir/Rubik.ttf" \
                "https://github.com/google/fonts/raw/main/ofl/rubik/Rubik%5Bwght%5D.ttf" 2>/dev/null && return 0
            ;;
        "Gabarito")
            curl -fsSL -o "$font_dir/Gabarito.ttf" \
                "https://github.com/google/fonts/raw/main/ofl/gabarito/Gabarito%5Bwght%5D.ttf" 2>/dev/null && return 0
            ;;
        "Oxanium")
            curl -fsSL -o "$font_dir/Oxanium.ttf" \
                "https://github.com/google/fonts/raw/main/ofl/oxanium/Oxanium%5Bwght%5D.ttf" 2>/dev/null && return 0
            ;;
    esac

    return 1
}

check_niri_running() {
    local current_socket="${NIRI_SOCKET:-}"
    local desktop="${XDG_CURRENT_DESKTOP:-}"
    if [[ ":${desktop,,}:" == *:jay:* ]]; then
        if timeout 5 jay pid >/dev/null 2>&1; then
            doctor_pass "Jay compositor running"
        else
            doctor_fail "Jay session detected but its compositor did not respond"
        fi
        return 0
    fi
    if [[ ":${desktop,,}:" == *:hyprland:* || -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        if timeout 5 hyprctl -j monitors >/dev/null 2>&1; then
            doctor_pass "Hyprland compositor running"
        else
            doctor_fail "Hyprland session detected but its compositor did not respond"
        fi
        return 0
    fi

    # Umbriel is the other compositor iNiR runs on.
    if [[ -n "${UMBRIEL_SOCKET:-}" && -S "${UMBRIEL_SOCKET}" ]] \
            || { declare -F has_usable_systemd_user_manager >/dev/null 2>&1 && has_usable_systemd_user_manager \
                && systemctl --user is-active --quiet umbriel.service >/dev/null 2>&1; }; then
        doctor_pass "Umbriel compositor running"
        return 0
    fi

    if declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
            && has_usable_systemd_user_manager \
            && systemctl --user is-active --quiet niri.service >/dev/null 2>&1 \
            && declare -F inir_resolve_niri_service_environment >/dev/null 2>&1; then
        if ! inir_resolve_niri_service_environment; then
            doctor_fail "niri.service is running but its session sockets could not be verified"
            return 0
        fi

        export NIRI_SOCKET="$INIR_RESOLVED_NIRI_SOCKET"
        export WAYLAND_DISPLAY="$INIR_RESOLVED_WAYLAND_DISPLAY"

        local manager_env manager_socket manager_wayland
        manager_env="$(systemctl --user show-environment 2>/dev/null || true)"
        manager_socket="$(grep '^NIRI_SOCKET=' <<< "$manager_env" | head -1 | cut -d= -f2- || true)"
        manager_wayland="$(grep '^WAYLAND_DISPLAY=' <<< "$manager_env" | head -1 | cut -d= -f2- || true)"

        if [[ "$manager_socket" != "$INIR_RESOLVED_NIRI_SOCKET" \
                || "$manager_wayland" != "$INIR_RESOLVED_WAYLAND_DISPLAY" ]]; then
            if systemctl --user set-environment \
                    "NIRI_SOCKET=$INIR_RESOLVED_NIRI_SOCKET" \
                    "WAYLAND_DISPLAY=$INIR_RESOLVED_WAYLAND_DISPLAY" >/dev/null 2>&1; then
                doctor_fix "Repaired Niri session environment in the user manager"
            else
                doctor_fail "Niri session environment is missing from the user manager"
            fi
            return 0
        fi

        doctor_pass "Niri compositor running"
        return 0
    fi

    if [[ -n "$current_socket" && -S "$current_socket" ]]; then
        doctor_pass "Niri compositor running"
    else
        doctor_fail "Neither Niri nor Umbriel detected (run inside a Niri or Umbriel session)"
    fi
}

check_version_tracking() {
    local version_file="${DOTS_CORE_CONFDIR}/version.json"
    local legacy_version_file="${XDG_CONFIG_HOME}/illogical-impulse/version.json"
    local runtime_version_file
    local installed_marker="${DOTS_CORE_CONFDIR}/installed_true"
    local repair_source=""
    runtime_version_file="$(get_runtime_version_file)"

    if [[ ! -f "$version_file" && -f "$legacy_version_file" ]]; then
        mkdir -p "${DOTS_CORE_CONFDIR}"
        cp "$legacy_version_file" "$version_file"
        doctor_fix "Migrated version tracking to active config directory"
    fi
    
    if [[ -f "$installed_marker" && -f "$version_file" ]] && ! version_file_has_core_metadata "$version_file"; then
        repair_source="incomplete"
    elif [[ -f "$installed_marker" && ! -f "$version_file" ]]; then
        repair_source="missing"
    fi

    if [[ -n "$repair_source" ]]; then
        if [[ -f "$runtime_version_file" ]] && version_file_has_core_metadata "$runtime_version_file"; then
            mkdir -p "$(dirname "$version_file")"
            cp "$runtime_version_file" "$version_file"
            if [[ "$repair_source" == "incomplete" ]]; then
                doctor_fix "Repaired version tracking from runtime metadata"
            else
                doctor_fix "Created version tracking from runtime metadata"
            fi
        else
            local repo_ver=$(get_repo_version 2>/dev/null || echo "unknown")
            local repo_commit=$(get_repo_commit 2>/dev/null || echo "unknown")
            set_installed_version "$repo_ver" "$repo_commit" "doctor"
            if [[ "$repair_source" == "incomplete" ]]; then
                doctor_fix "Repaired incomplete version tracking"
            else
                doctor_fix "Created version tracking"
            fi
        fi
    else
        doctor_pass "Version tracking OK"
    fi
}

check_manifest() {
    local target
    target="$(doctor_runtime_dir)"
    if [[ -z "$target" ]]; then
        doctor_runtime_dir_or_fail "File manifest"
        return 0
    fi
    local manifest="${target}/.inir-manifest"
    local installed_marker="${DOTS_CORE_CONFDIR}/installed_true"
    local installed_strategy
    installed_strategy=$(get_installed_update_strategy)

    if [[ "$installed_strategy" == "package-manager" ]]; then
        doctor_pass "File manifest not required for externally managed install"
        return 0
    fi
    
    if [[ -f "$installed_marker" && ! -f "$manifest" ]]; then
        # Generate manifest from current state
        if [[ -d "$target" ]]; then
            generate_manifest "$target" "$manifest" 2>/dev/null || true
            doctor_fix "Created file manifest"
        fi
    else
        doctor_pass "File manifest OK"
    fi
}

check_service_unit_health() {
    if ! declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
            || ! has_usable_systemd_user_manager; then
        if [[ "${OS_GROUP_ID:-unknown}" == void ]]; then
            if command -v nmcli >/dev/null 2>&1 \
                    && nmcli -t -f STATE general >/dev/null 2>&1; then
                doctor_pass "Void NetworkManager provider running"
            else
                doctor_fail "NetworkManager is installed but its Void runit service is not running"
                echo -e "    ${STY_FAINT}Run: ./setup install and accept the NetworkManager migration prompt${STY_RST}"
            fi
            return 0
        fi
        doctor_pass "User service checks skipped (no usable systemd user manager)"
        return 0
    fi

    local installed_strategy service_path expected_target
    installed_strategy="$(get_installed_update_strategy)"
    service_path="${XDG_CONFIG_HOME}/systemd/user/inir.service"
    expected_target="$(doctor_detect_compositor_service 2>/dev/null || true)"

    if inir_user_service_is_masked; then
        doctor_fail "User inir.service is masked"
        echo -e "    ${STY_FAINT}Run: inir service install && inir service enable${STY_RST}"
        return 0
    fi

    if [[ "$installed_strategy" == "package-manager" ]]; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
        service_path="$(systemctl --user show -p FragmentPath --value inir.service 2>/dev/null || true)"
        if [[ ! -f "$service_path" ]]; then
            doctor_fail "Packaged inir.service is missing"
            echo -e "    ${STY_FAINT}Reinstall the iNiR shell package${STY_RST}"
            return 0
        fi

        local user_service="${XDG_CONFIG_HOME}/systemd/user/inir.service"
        # Home Manager's unit is the package's own, linked from the store
        if [[ "$service_path" == "$user_service" ]] && ! nix_managed "$user_service"; then
            local packaged_asset="${REPO_ROOT}/assets/systemd/inir.service"
            local packaged_unit=""
            local candidate
            for candidate in /usr/lib/systemd/user/inir.service /usr/local/lib/systemd/user/inir.service /lib/systemd/user/inir.service; do
                if [[ -f "$candidate" ]]; then
                    packaged_unit="$candidate"
                    break
                fi
            done
            if [[ -n "$packaged_unit" && -f "$packaged_asset" ]] \
                    && cmp -s "$user_service" "$packaged_asset" \
                    && cmp -s "$packaged_unit" "$packaged_asset"; then
                rm -f "$user_service"
                systemctl --user daemon-reload >/dev/null 2>&1 || true
                service_path="$(systemctl --user show -p FragmentPath --value inir.service 2>/dev/null || true)"
                if [[ "$service_path" == "$packaged_unit" ]]; then
                    doctor_fix "Removed redundant user service shadowing the package"
                else
                    doctor_fail "Packaged inir.service did not become active after removing the duplicate"
                    return 0
                fi
            else
                doctor_fail "Local inir.service shadows the package-managed unit"
                echo -e "    ${STY_FAINT}Review ${user_service}, then run: inir service uninstall && inir service enable${STY_RST}"
                return 0
            fi
        fi
    elif [[ ! -f "$service_path" ]]; then
        if declare -F sync_user_inir_service_from_repo_if_present >/dev/null 2>&1 \
                && sync_user_inir_service_from_repo_if_present >/dev/null 2>&1 \
                && [[ -f "$service_path" ]]; then
            ensure_user_inir_service_enabled >/dev/null 2>&1 || true
            doctor_fix "Restored missing user inir.service"
        else
            doctor_fail "User inir.service missing"
            echo -e "    ${STY_FAINT}Run: inir service install${STY_RST}"
            return 0
        fi
    fi

    if [[ "$installed_strategy" != "package-manager" ]] && declare -F repair_legacy_niri_shell_startup >/dev/null 2>&1; then
        if repair_legacy_niri_shell_startup; then
            [[ "${INIR_LEGACY_NIRI_STARTUP_REPAIRED:-0}" -gt 0 ]] && doctor_fix "Removed legacy Niri shell startup"
        fi
    fi

    if [[ "$installed_strategy" != "package-manager" ]] && declare -F sync_user_inir_service_from_repo_if_present >/dev/null 2>&1; then
        if sync_user_inir_service_from_repo_if_present >/dev/null 2>&1; then
            [[ "${INIR_SERVICE_SYNC_CHANGED:-0}" -gt 0 ]] && doctor_fix "Refreshed user inir.service from repo"
        else
            doctor_fail "Could not refresh user inir.service from repo"
            return 0
        fi
    fi

    if declare -F ensure_user_inir_service_enabled >/dev/null 2>&1 \
            && ensure_user_inir_service_enabled >/dev/null 2>&1 \
            && [[ "${INIR_SERVICE_WIRING_CHANGED:-0}" -gt 0 ]]; then
        doctor_fix "Repaired inir.service Niri wiring"
    fi

    local active_state service_result kill_mode fragment_path
    active_state="$(systemctl --user show -p ActiveState --value inir.service 2>/dev/null || true)"
    service_result="$(systemctl --user show -p Result --value inir.service 2>/dev/null || true)"
    kill_mode="$(systemctl --user show -p KillMode inir.service 2>/dev/null | cut -d= -f2)"
    fragment_path="$(systemctl --user show -p FragmentPath inir.service 2>/dev/null | cut -d= -f2)"

    if [[ "$active_state" == "failed" || "$service_result" == "start-limit-hit" ]]; then
        doctor_fail "Shell service failed (${service_result:-unknown result})"
        echo -e "    ${STY_FAINT}Run: inir logs${STY_RST}"
    fi

    if [[ -n "$kill_mode" && "$kill_mode" != "process" ]]; then
        doctor_fail "inir.service KillMode is '${kill_mode}'"
        echo -e "    ${STY_FAINT}Run: inir service install${STY_RST}"
    else
        doctor_pass "User service file present"
    fi

    if [[ -n "$fragment_path" && "$fragment_path" != "$service_path" ]]; then
        tui_warn "systemd is loading inir.service from ${fragment_path}"
    fi

    local missing_links=()
    local stale_links=()
    local wants_dir target_name
    for wants_dir in "${XDG_CONFIG_HOME}/systemd/user"/*.wants; do
        [[ -d "$wants_dir" ]] || continue
        [[ -e "$wants_dir/inir.service" || -L "$wants_dir/inir.service" ]] || continue
        target_name="$(basename "${wants_dir%.wants}")"
        grep -qxF "$target_name" <<< "$expected_target" || stale_links+=("$target_name")
    done
    while read -r target_name; do
        [[ -n "$target_name" ]] || continue
        local link="${XDG_CONFIG_HOME}/systemd/user/${target_name}.wants/inir.service"
        [[ -e "$link" || -L "$link" ]] && continue
        [[ "$installed_strategy" == "package-manager" ]] && declare -F compositor_wants_inir >/dev/null \
            && compositor_wants_inir "$target_name" && continue
        missing_links+=("$target_name")
    done <<< "$expected_target"

    if [[ ${#missing_links[@]} -gt 0 ]]; then
        if declare -F ensure_user_inir_service_enabled >/dev/null 2>&1 && ensure_user_inir_service_enabled >/dev/null 2>&1; then
            doctor_fix "Enabled inir.service for ${missing_links[*]}"
        else
            doctor_fail "inir.service not wired to ${missing_links[*]}"
            echo -e "    ${STY_FAINT}Run: inir service enable${STY_RST}"
        fi
    fi

    if [[ ${#stale_links[@]} -gt 0 ]]; then
        doctor_fail "Stale service links found: ${stale_links[*]}"
        echo -e "    ${STY_FAINT}Run: inir service disable && inir service enable${STY_RST}"
    fi

    if [[ -z "$expected_target" ]]; then
        tui_warn "No supported compositor service detected for enablement wiring"
    fi
}

check_stale_local_quickshell() {
    # Detect a stale quickshell binary in ~/.local/bin or /usr/local/bin that
    # shadows the system package. This is the #1 cause of "qs --version always
    # reports 0.2" even after the system package was updated.
    local qs_path
    qs_path="$(command -v qs 2>/dev/null || true)"
    [[ -z "$qs_path" ]] && { doctor_pass "No stale local quickshell"; return 0; }

    local qs_real
    qs_real="$(readlink -f "$qs_path" 2>/dev/null || printf '%s' "$qs_path")"

    # Only flag local builds
    case "$qs_real" in
        "$HOME"/.local/bin/*|/usr/local/bin/*) ;;
        *) doctor_pass "No stale local quickshell"; return 0 ;;
    esac

    # Check if a system quickshell also exists
    local system_qs=""
    if [[ -x /usr/bin/qs ]]; then
        system_qs="/usr/bin/qs"
    elif [[ -x /usr/bin/quickshell ]]; then
        system_qs="/usr/bin/quickshell"
    fi
    [[ -z "$system_qs" ]] && { doctor_pass "No stale local quickshell"; return 0; }

    # Compare versions
    if command -v strings >/dev/null 2>&1; then
        local local_ver system_ver
        local_ver="$(strings "$qs_real" 2>/dev/null | grep -oP '\b0\.\d+\.\d+\b' | head -1 || true)"
        system_ver="$(strings "$system_qs" 2>/dev/null | grep -oP '\b0\.\d+\.\d+\b' | head -1 || true)"
        if [[ -n "$local_ver" && -n "$system_ver" && "$local_ver" != "$system_ver" ]]; then
            doctor_fail "Stale local quickshell shadows system package"
            echo -e "  ${STY_YELLOW}Local:  $qs_real ($local_ver)${STY_RST}"
            echo -e "  ${STY_YELLOW}System: $system_qs ($system_ver)${STY_RST}"
            echo -e "  ${STY_FAINT}Fix: rm $qs_real${STY_RST}"
            if [[ -L "$qs_path" && "$qs_path" != "$qs_real" ]]; then
                echo -e "  ${STY_FAINT}Also: rm $qs_path${STY_RST}"
            fi
            return 1
        fi
    fi

    doctor_pass "No stale local quickshell"
}

# Pure ABI detection: returns 0 if compatible, 1 if mismatch.
# Sets globals: _doctor_abi_msg, _doctor_abi_buildtime, _doctor_abi_runtime
_doctor_abi_detect() {
    _doctor_abi_msg=""
    _doctor_abi_buildtime=""
    _doctor_abi_runtime=""
    # qs-rs from the pin carries the Qt it was built with (check_quickshell_abi)
    _doctor_own_runtime >/dev/null && return 0

    if ! command -v qs >/dev/null 2>&1; then
        return 0
    fi

    local qs_stderr qs_combined mismatch_detected mismatch_msg
    # Use timeout + offscreen platform to prevent hangs when Qt tries to
    # initialize display plugins (Wayland/X11) during --version. Some systems
    # block indefinitely waiting for a display server that may not respond.
    qs_stderr="$(timeout 5 env QT_QPA_PLATFORM=offscreen qs --version 2>&1 >/dev/null || true)"
    qs_combined="$(timeout 5 env QT_QPA_PLATFORM=offscreen qs --version 2>&1 || true)"

    mismatch_detected=false
    mismatch_msg=""

    if echo "$qs_stderr" | grep -qiE "built against Qt|Qt.*mismatch|incompatible Qt"; then
        mismatch_detected=true
        mismatch_msg="$(echo "$qs_stderr" | grep -iE "built against Qt|Qt.*mismatch|incompatible Qt" | head -1)"
    elif echo "$qs_combined" | grep -qiE "built against Qt|Qt.*mismatch|incompatible Qt"; then
        mismatch_detected=true
        mismatch_msg="$(echo "$qs_combined" | grep -iE "built against Qt|Qt.*mismatch|incompatible Qt" | head -1)"
    fi

    if ! $mismatch_detected; then
        local qs_path buildtime_qt runtime_qt
        qs_path="$(command -v qs 2>/dev/null || true)"
        if [[ -n "$qs_path" ]]; then
            if command -v strings >/dev/null 2>&1; then
                buildtime_qt="$(strings "$qs_path" 2>/dev/null | grep -P '^6\.\d+\.\d+$' | head -1 || true)"
            fi
            if [[ -L /usr/lib/libQt6Core.so.6 ]]; then
                runtime_qt="$(readlink -f /usr/lib/libQt6Core.so.6 2>/dev/null | grep -oP '[0-9]+\.[0-9]+\.[0-9]+$' || true)"
            fi
            if [[ -z "$runtime_qt" ]] && command -v pkg-config >/dev/null 2>&1; then
                runtime_qt="$(pkg-config --modversion Qt6Core 2>/dev/null || true)"
            fi
            if [[ -n "$buildtime_qt" && -n "$runtime_qt" && "$buildtime_qt" != "$runtime_qt" ]]; then
                mismatch_detected=true
                mismatch_msg="Quickshell built against Qt $buildtime_qt but system has Qt $runtime_qt"
            fi
            _doctor_abi_buildtime="$buildtime_qt"
            _doctor_abi_runtime="$runtime_qt"
        fi
    fi

    if $mismatch_detected; then
        _doctor_abi_msg="$mismatch_msg"
        return 1
    fi
    return 0
}

# runtime/current when setup put qs-rs there (sdata/lib/prebuilt.sh): the launcher starts it before any qs in PATH
_doctor_own_runtime() {
    local own
    own="$(_prebuilt_home)/runtime/current"
    [[ -L "$own" ]] && printf '%s\n' "$own"
}

# the qs the shell runs on, or the one the launcher starts when none runs (sdata/lib/prebuilt.sh shell_qs)
_doctor_qs() { shell_qs; }

check_quickshell_abi() {
    local own ver
    if own="$(_doctor_own_runtime)"; then
        ver="$(readlink "$own")"
        if timeout 20 env QT_QPA_PLATFORM=offscreen "$own/bin/qs" --version >/dev/null 2>&1; then
            doctor_pass "qs-rs $ver runs on its own Qt"
            # an add-on that came to be wanted since the last update (Qt WebEngine once the Web Apps tab is on)
            local addons
            addons="$(prebuilt_pending_addons | paste -sd, - | sed 's/,/, /g')"
            [[ -n "$addons" ]] || return 0
            if prebuilt_fetch; then
                doctor_fix "Got $addons"
                return 0
            fi
            doctor_fail "Could not get $addons; inir doctor tries again once online"
            return 1
        fi
        prebuilt_runtime_off
        doctor_fix "qs-rs $ver does not start here, so the shell runs on Quickshell; inir update tries qs-rs again"
        return 0
    fi


    # Quickshell uses Qt private APIs — any Qt minor version bump (e.g. 6.10→6.11)
    # breaks ABI and requires rebuilding quickshell. This is the #1 cause of
    # "quickshell crashes on any UI interaction" after system updates.
    # See: https://github.com/snowarch/iNiR/issues/93

    if ! command -v qs >/dev/null 2>&1; then
        # No qs binary — dependency check will catch this
        return 0
    fi

    if _doctor_abi_detect; then
        doctor_pass "Quickshell/Qt ABI compatible"
        return 0
    fi

    doctor_fail "Quickshell was built for another Qt version: $_doctor_abi_msg"
    echo -e "  ${STY_YELLOW}Quickshell uses Qt internals and asks to be rebuilt after every Qt update. Until then it can crash.${STY_RST}"
    echo -e "  ${STY_FAINT}Fix: inir doctor --fix-abi${STY_RST}"
    return 1
}

check_polkit_agent() {
    # Nothing else answers polkit: without Quickshell's Polkit module, app password prompts fail silently.
    local config="${DOTS_CORE_CONFDIR}/config.json" qs_bin own_agent
    own_agent="$(pidof -s polkit-gnome-authentication-agent-1 lxqt-policykit-agent polkit-kde-authentication-agent-1 \
        polkit-mate-authentication-agent-1 lxpolkit 2>/dev/null || true)"
    if [[ -n "$own_agent" ]]; then
        doctor_pass "Password prompts: your own agent ($(ps -o comm= -p "$own_agent" 2>/dev/null))"
        return 0
    fi
    if [[ -f "$config" ]] && [[ "$(jq -r '.modules.polkit == false' "$config" 2>/dev/null)" == "true" ]]; then
        doctor_pass "Password prompts: the shell's agent is off (modules.polkit)"
        return 0
    fi

    if _doctor_own_runtime >/dev/null; then
        doctor_pass "Password prompts: answered by the shell"
        return 0
    fi
    qs_bin="$(readlink -f "$(command -v qs 2>/dev/null)" 2>/dev/null || true)"
    # ldd reads ELF binaries only; a wrapper script (Nix) proves nothing either way.
    if [[ -z "$qs_bin" ]] || ! ldd "$qs_bin" >/dev/null 2>&1; then
        return 0
    fi
    if ldd "$qs_bin" 2>/dev/null | grep -q 'libpolkit-agent-1'; then
        doctor_pass "Password prompts: answered by the shell"
        return 0
    fi

    doctor_fail "Quickshell was built without Polkit: apps asking for your password get no prompt"
    echo -e "  ${STY_YELLOW}Install a Quickshell built with Polkit (your distribution's package has it), or run an agent of your own.${STY_RST}"
    return 1
}

check_quickshell_loads() {
    local target
    local running_output qs_bin
    target="$(doctor_runtime_dir)"
    if [[ -z "$target" ]]; then
        doctor_runtime_dir_or_fail "Quickshell"
        return 0
    fi

    # Resolve symlinks — Quickshell stores the real path internally, so
    # `qs -p <symlink>` won't match the running instance.
    target="$(readlink -f "$target")"

    # Skip if no graphical session
    if [[ -z "$WAYLAND_DISPLAY" && -z "$DISPLAY" && -z "$NIRI_SOCKET" ]]; then
        doctor_pass "Quickshell (skipped - no display)"
        return 0
    fi
    
    # If already running, just check it's responsive
    qs_bin="$(_doctor_qs)"
    running_output="$("$qs_bin" -p "$target" list 2>/dev/null || true)"
    if [[ -n "$running_output" && "$running_output" != No\ running\ instances* ]]; then
        doctor_pass "Quickshell running"
        return 0
    fi
    
    # Not running - try to start and check for errors
    echo -e "${STY_FAINT}Starting quickshell...${STY_RST}"
    
    # Start in background and capture initial output
    local logfile="${TMPDIR:-/tmp}/qs-doctor-$$.log"
    nohup "$qs_bin" -p "$target" >"$logfile" 2>&1 &
    local qs_pid=$!
    disown
    
    # Wait a bit for startup
    sleep 2
    
    # Check if it's still running
    if ! kill -0 "$qs_pid" 2>/dev/null; then
        # Crashed - check why
        local output=$(cat "$logfile" 2>/dev/null)
        rm -f "$logfile"
        
        if echo "$output" | grep -qE "(could not connect to display|no Qt platform plugin)"; then
            doctor_fail "Quickshell cannot connect to display"
            return 1
        fi
        
        # The Qt warning prints on every start of a mismatched build, so it is a lead, not the cause.
        if echo "$output" | grep -qiE "built against Qt|Qt.*mismatch|incompatible Qt"; then
            doctor_fail "Quickshell failed to load, and it was built for another Qt version"
            echo -e "  ${STY_YELLOW}Rebuild it first (inir doctor --fix-abi), then run inir doctor again.${STY_RST}"
            return 1
        fi
        
        local errors=$(echo "$output" | grep -E "(ERROR|error:)" | head -1)
        if [[ -n "$errors" ]]; then
            doctor_fail "Quickshell crashed: $errors"
            return 1
        fi
        
        doctor_fail "Quickshell crashed on startup"
        return 1
    fi
    
    rm -f "$logfile"
    doctor_pass "Quickshell started"
    return 0
}

check_matugen_colors() {
    local colors_json="${XDG_STATE_HOME}/quickshell/user/generated/colors.json"
    local colors_scss="${XDG_STATE_HOME}/quickshell/user/generated/material_colors.scss"
    local darkly_file="${XDG_DATA_HOME}/color-schemes/Darkly.colors"
    
    # Check if colors exist (colors.json is primary, scss is legacy)
    if [[ ! -f "$colors_json" && ! -f "$colors_scss" ]]; then
        # Try to auto-generate from current wallpaper
        local wallpaper=""
        local wallpaper_source="configured wallpaper"
        local config="${DOTS_CORE_CONFDIR}/config.json"
        if [[ -f "$config" ]] && command -v jq &>/dev/null; then
            wallpaper=$(jq -r '.background.wallpaperPath // empty' "$config" 2>/dev/null)
        fi

        if [[ -z "$wallpaper" || ! -f "$wallpaper" || ! -s "$wallpaper" ]]; then
            wallpaper="$(doctor_fallback_wallpaper || true)"
            [[ -n "$wallpaper" ]] && wallpaper_source="bundled fallback wallpaper"
        fi
        
        if [[ -n "$wallpaper" && -f "$wallpaper" && -s "$wallpaper" ]]; then
            local template_dir="${XDG_CONFIG_HOME}/matugen"

            local accel
            accel="$(prebuilt_accel_bin)"
            if [[ -x "$accel" ]]; then
                mkdir -p "$(dirname "$colors_json")"
                local _render_args=()
                [[ -d "$template_dir" && -f "$template_dir/templates.json" ]] && _render_args+=(--render-templates "$template_dir")
                "$accel" material-colors \
                    --path "$wallpaper" \
                    --mode dark \
                    --json-output "$colors_json" \
                    "${_render_args[@]}" \
                    >/dev/null 2>&1 || true
            fi

            if [[ -f "$colors_json" || -f "$colors_scss" ]]; then
                doctor_fix "Regenerated theme colors from ${wallpaper_source}"
            else
                doctor_fail "Theme colors regeneration failed"
                echo -e "    ${STY_FAINT}inir-accel is missing or failed: run inir update${STY_RST}"
                return 1
            fi
        else
            doctor_fail "Theme colors not generated"
            echo -e "    ${STY_FAINT}Set a wallpaper via settings, then run: ./setup doctor${STY_RST}"
            return 1
        fi
    else
        doctor_pass "Theme colors generated"
    fi
    
    if [[ ! -f "$darkly_file" ]]; then
        # Try to regenerate Darkly colors
        local darkly_script
        local runtime_dir
        runtime_dir="$(doctor_runtime_dir)"
        darkly_script=""
        if [[ -n "$runtime_dir" && -f "${runtime_dir}/scripts/colors/apply-gtk-theme.sh" ]]; then
            darkly_script="${runtime_dir}/scripts/colors/apply-gtk-theme.sh"
        else
            local repo_root
            repo_root="$(doctor_repo_root || true)"
            if [[ -n "$repo_root" && -f "${repo_root}/scripts/colors/apply-gtk-theme.sh" ]]; then
                darkly_script="${repo_root}/scripts/colors/apply-gtk-theme.sh"
            else
                doctor_runtime_dir_or_fail "Darkly Qt colors"
                return 0
            fi
        fi

        if [[ -f "$darkly_script" ]]; then
            bash "$darkly_script" 2>/dev/null
            [[ -f "$darkly_file" ]] && doctor_fix "Regenerated Darkly Qt colors" || doctor_fail "Darkly Qt colors generation failed"
        else
            doctor_fail "Darkly Qt colors missing"
        fi
    else
        doctor_pass "Darkly Qt colors OK"
    fi
    return 0
}

check_conflicting_services() {
    local conflicts=("dunst" "mako" "swaync")
    local running=()
    
    for svc in "${conflicts[@]}"; do
        if pgrep -x "$svc" &>/dev/null; then
            running+=("$svc")
        fi
    done
    
    if [[ ${#running[@]} -gt 0 ]]; then
        for proc in "${running[@]}"; do
            pkill -x "$proc" 2>/dev/null
            if declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
                    && has_usable_systemd_user_manager; then
                systemctl --user disable --now "${proc}.service" 2>/dev/null || true
            fi
        done
        if declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
                && has_usable_systemd_user_manager; then
            doctor_fix "Stopped conflicting: ${running[*]} (iNiR has built-in notifications; re-enable with systemctl --user if desired)"
        else
            doctor_fix "Stopped conflicting: ${running[*]} (iNiR has built-in notifications; restart manually if desired)"
        fi
    else
        doctor_pass "No conflicting notification daemons"
    fi
}

check_conflicting_shells() {
    # Other Quickshell-based shells.
    local shell_pkgs=(
        "cachyos-niri-noctalia"
        "noctalia-shell"
        "noctalia-qs"
        "noctalia-qs-git"
        "dms-shell"
        "dms-shell-git"
        "caelestia-shell"
        "caelestia-shell-git"
        "bms-shell-bin"
    )
    local found=()

    if command -v pacman &>/dev/null; then
        for pkg in "${shell_pkgs[@]}"; do
            pacman -Qi "$pkg" &>/dev/null 2>&1 && found+=("$pkg")
        done
    elif command -v xbps-query &>/dev/null; then
        for pkg in "${shell_pkgs[@]}"; do
            xbps-query -p pkgver "$pkg" &>/dev/null 2>&1 && found+=("$pkg")
        done
    else
        doctor_pass "Conflicting shells (package manager unsupported, skipped)"
        return 0
    fi

    # They can stay: iNiR runs on its own runtime and config; only two shells in one session clash.
    if [[ ${#found[@]} -gt 0 ]]; then
        doctor_pass "Other shells installed: ${found[*]} (fine; don't start them in iNiR's session)"
    else
        doctor_pass "No other Quickshell shells"
    fi
}

check_wallpaper_health() {
    local wallpaper_dir
    wallpaper_dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Wallpapers"
    local assets_dir
    local runtime_dir
    runtime_dir="$(doctor_runtime_dir)"
    if [[ -n "$runtime_dir" ]]; then
        assets_dir="${runtime_dir}/assets/wallpapers"
    else
        local repo_root
        repo_root="$(doctor_repo_root || true)"
        if [[ -n "$repo_root" ]]; then
            assets_dir="${repo_root}/assets/wallpapers"
        else
            doctor_runtime_dir_or_fail "Wallpaper health"
            return 0
        fi
    fi
    
    [[ ! -d "$wallpaper_dir" ]] && { doctor_pass "Wallpapers (dir not created yet)"; return 0; }
    
    local zero_byte=0
    local fixed=0
    local _wp_files=()
    while IFS= read -r -d '' f; do
        _wp_files+=("$f")
    done < <(find "$wallpaper_dir" -maxdepth 1 -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) -print0 2>/dev/null)
    for f in "${_wp_files[@]}"; do
        if [[ ! -s "$f" ]]; then
            ((zero_byte++)) || true
            # Try to restore from assets
            local basename=$(basename "$f")
            if [[ -f "$assets_dir/$basename" && -s "$assets_dir/$basename" ]]; then
                cp -f "$assets_dir/$basename" "$f"
                ((fixed++)) || true
            else
                rm -f "$f"  # Remove corrupt 0-byte file
                ((fixed++)) || true
            fi
        fi
    done
    
    if [[ $zero_byte -gt 0 ]]; then
        doctor_fix "Repaired $fixed/$zero_byte corrupt wallpaper(s)"
    else
        doctor_pass "Wallpapers healthy"
    fi
}

check_environment_vars() {
    local fixed=0
    local legacy_malloc_repaired=0

    if repair_legacy_quickshell_malloc_environment; then
        legacy_malloc_repaired="${INIR_LEGACY_MALLOC_ENV_REPAIRED:-0}"
    else
        doctor_fail "Could not clean legacy Quickshell allocator environment"
    fi
    
    # bash and zsh carry the iNiR environment block (terminal colours, prompt)
    if [[ -f "$HOME/.bashrc" ]] && ! grep -qxF "# iNiR environment" "$HOME/.bashrc" 2>/dev/null; then
        write_inir_shell_env "$HOME/.bashrc" bash
        ((fixed++)) || true
    fi
    
    # Check zsh
    if [[ -f "$HOME/.zshrc" ]] && ! grep -qxF "# iNiR environment" "$HOME/.zshrc" 2>/dev/null; then
        write_inir_shell_env "$HOME/.zshrc" zsh
        ((fixed++)) || true
    fi
    
    if [[ $legacy_malloc_repaired -gt 0 ]]; then
        doctor_fix "Removed legacy global Quickshell allocator tuning"
        if [[ "${INIR_LEGACY_MALLOC_ENV_CURRENT_PROCESS:-0}" -gt 0 ]]; then
            tui_info "This Doctor process inherited the retired allocator values too; the file/user-manager sources are now cleaned for future launches."
        fi
    fi

    if [[ $fixed -gt 0 ]]; then
        doctor_fix "Added environment variables to $fixed shell profile(s)"
    else
        doctor_pass "Shell environment variables OK"
    fi
}

check_qt_theming() {
    # Check that plasma-integration is installed (required for kde platform theme)
    # Without it, Darkly style can't read kdeglobals colors → black text on dark bg
    local plugin_found=false
    
    # Try dynamic resolution first, then known paths as fallback
    local search_dirs=()
    if command -v qtpaths6 &>/dev/null; then
        local qt_plugin_dir
        qt_plugin_dir=$(qtpaths6 --plugin-dir 2>/dev/null || true)
        [[ -n "$qt_plugin_dir" ]] && search_dirs+=("${qt_plugin_dir}/platformthemes")
    elif command -v qtpaths &>/dev/null; then
        local qt_plugin_dir
        qt_plugin_dir=$(qtpaths --plugin-dir 2>/dev/null || true)
        [[ -n "$qt_plugin_dir" ]] && search_dirs+=("${qt_plugin_dir}/platformthemes")
    fi
    # QT_PLUGIN_PATH as Qt reads it (NixOS names its profiles' plugin dirs there), then the usual distro paths
    local -a qt_path=()
    IFS=: read -r -a qt_path <<<"${QT_PLUGIN_PATH:-}"
    for plugindir in "${DOCTOR_NIX_PROFILES[@]}"; do qt_path+=("$plugindir/lib/qt-6/plugins"); done
    for plugindir in "${qt_path[@]}"; do search_dirs+=("$plugindir/platformthemes"); done
    search_dirs+=(
        "$HOME/.local/lib/qt6/plugins/platformthemes"
        /usr/lib/qt6/plugins/platformthemes
        /usr/lib64/qt6/plugins/platformthemes
        /usr/lib/x86_64-linux-gnu/qt6/plugins/platformthemes
    )
    
    for plugindir in "${search_dirs[@]}"; do
        if [[ -f "${plugindir}/KDEPlasmaPlatformTheme6.so" ]]; then
            plugin_found=true
            break
        fi
    done

    if ! $plugin_found; then
        doctor_fail "plasma-integration not installed (Qt apps will have broken colors)"
        case "${OS_GROUP_ID:-unknown}" in
            arch) echo -e "    ${STY_FAINT}Run: sudo pacman -S plasma-integration${STY_RST}" ;;
            fedora) echo -e "    ${STY_FAINT}Run: sudo dnf install plasma-integration${STY_RST}" ;;
            debian|ubuntu) echo -e "    ${STY_FAINT}Run: sudo apt install plasma-integration${STY_RST}" ;;
            void) echo -e "    ${STY_FAINT}Run: ./setup install (repairs the managed Void provider)${STY_RST}" ;;
            aerynos) echo -e "    ${STY_FAINT}Run: sudo moss pkg add plasma-integration${STY_RST}" ;;
            *) echo -e "    ${STY_FAINT}Install plasma-integration using your package manager${STY_RST}" ;;
        esac
    else
        # Also check niri config isn't stuck on qt6ct when kde plugin is available
        local niri_cfg="${XDG_CONFIG_HOME}/niri/config.kdl"
        local modular_env_cfg="${XDG_CONFIG_HOME}/niri/config.d/40-environment.kdl"
        if [[ -f "$modular_env_cfg" ]] && { [[ ! -f "$niri_cfg" ]] \
                || grep -Eq '^[[:space:]]*include[[:space:]]+"config\.d/40-environment\.kdl"[[:space:]]*$' "$niri_cfg"; }; then
            niri_cfg="$modular_env_cfg"
        fi
        if [[ -f "$niri_cfg" ]] && grep -q 'QT_QPA_PLATFORMTHEME "qt6ct"' "$niri_cfg"; then
            sed -i 's/QT_QPA_PLATFORMTHEME "qt6ct"/QT_QPA_PLATFORMTHEME "kde"/' "$niri_cfg"
            doctor_fix "Switched QT_QPA_PLATFORMTHEME from qt6ct to kde"
        else
            doctor_pass "Qt theming OK (plasma-integration + kde platform)"
        fi
    fi

    # Check Darkly style is installed
    local darkly_found=false
    local style_dirs=()
    if command -v qtpaths6 &>/dev/null; then
        local qt_plugin_dir
        qt_plugin_dir=$(qtpaths6 --plugin-dir 2>/dev/null || true)
        [[ -n "$qt_plugin_dir" ]] && style_dirs+=("${qt_plugin_dir}/styles")
    elif command -v qtpaths &>/dev/null; then
        local qt_plugin_dir
        qt_plugin_dir=$(qtpaths --plugin-dir 2>/dev/null || true)
        [[ -n "$qt_plugin_dir" ]] && style_dirs+=("${qt_plugin_dir}/styles")
    fi
    local -a qt_style_path=()
    IFS=: read -r -a qt_style_path <<<"${QT_PLUGIN_PATH:-}"
    for styledir in "${DOCTOR_NIX_PROFILES[@]}"; do qt_style_path+=("$styledir/lib/qt-6/plugins"); done
    for styledir in "${qt_style_path[@]}"; do style_dirs+=("$styledir/styles"); done
    # where setup builds Darkly when /usr belongs to the package manager (AerynOS)
    style_dirs+=(
        "$HOME/.local/lib/qt6/plugins/styles"
        /usr/lib/qt6/plugins/styles
        /usr/lib64/qt6/plugins/styles
        /usr/lib/x86_64-linux-gnu/qt6/plugins/styles
    )
    for styledir in "${style_dirs[@]}"; do
        if [[ -f "${styledir}/darkly6.so" ]]; then
            darkly_found=true
            break
        fi
    done

    if ! $darkly_found; then
        doctor_fail "Darkly Qt style not installed (Qt apps won't have Material You style)"
        case "${OS_GROUP_ID:-unknown}" in
            arch) echo -e "    ${STY_FAINT}Run: yay -S darkly-bin${STY_RST}" ;;
            void|aerynos) echo -e "    ${STY_FAINT}Run: ./setup install (repairs the pinned Darkly provider)${STY_RST}" ;;
            *) echo -e "    ${STY_FAINT}Install darkly from: https://github.com/AlessioC31/darkly${STY_RST}" ;;
        esac
    else
        doctor_pass "Darkly Qt style OK"
    fi

    # Check kde-cli-tools when QT_QPA_PLATFORMTHEME=kde
    # Without it, Dolphin "Open With" and other KDE dialogs fail silently
    if $plugin_found; then
        if command -v keditfiletype &>/dev/null || command -v keditfiletype6 &>/dev/null; then
            doctor_pass "kde-cli-tools OK"
        else
            doctor_fail "kde-cli-tools not installed (Dolphin 'Open With' dialog won't work)"
            case "${OS_GROUP_ID:-unknown}" in
                arch) echo -e "    ${STY_FAINT}Run: sudo pacman -S kde-cli-tools${STY_RST}" ;;
                fedora) echo -e "    ${STY_FAINT}Run: sudo dnf install kde-cli-tools${STY_RST}" ;;
                debian|ubuntu) echo -e "    ${STY_FAINT}Run: sudo apt install kde-cli-tools${STY_RST}" ;;
                opensuse) echo -e "    ${STY_FAINT}Run: sudo zypper install kde-cli-tools6${STY_RST}" ;;
                void) echo -e "    ${STY_FAINT}Run: sudo xbps-install -S kde-cli-tools${STY_RST}" ;;
                aerynos) echo -e "    ${STY_FAINT}Run: sudo moss pkg add kde-cli-tools${STY_RST}" ;;
                *) echo -e "    ${STY_FAINT}Install kde-cli-tools using your package manager${STY_RST}" ;;
            esac
        fi
    fi
}

check_niri_config() {
    local niri_cfg="${XDG_CONFIG_HOME}/niri/config.kdl"
    [[ ! -f "$niri_cfg" ]] && { doctor_pass "Niri config (not installed)"; return 0; }
    
    if command -v niri &>/dev/null; then
        local output
        # Current niri releases are silent on successful validation. The exit
        # status is the contract; grepping for the word "valid" turns every
        # silent success into a false failure.
        if output=$(niri validate 2>&1); then
            doctor_pass "Niri config valid"
        else
            doctor_fail "Niri config has errors"
            echo -e "    ${STY_FAINT}$(echo "$output" | grep -i error | head -2)${STY_RST}"
        fi
    else
        doctor_pass "Niri config (niri not installed, skipping validation)"
    fi
}

###############################################################################
# Main
###############################################################################

# Run a doctor check as an animated step. Output is buffered while the
# spinner runs. Single-result steps show the result inline on the step
# line; multi-result steps expand details below.
# INIR_DOCTOR_ONLY="5,8" runs just those steps (the inir binary checks first and asks
# for the ones it found failing); with it the hero card and summary stay out.
_doctor_wants() {
    [[ -z "${INIR_DOCTOR_ONLY:-}" ]] || [[ ",${INIR_DOCTOR_ONLY}," == *",$1,"* ]]
}

_doctor_run_step() {
    local step="$1" total="$2" desc="$3"; shift 3
    _doctor_wants "$step" || return 0
    local tmpfile pre_failed pre_fixed
    tmpfile=$(mktemp)
    pre_failed=$doctor_failed
    pre_fixed=$doctor_fixed

    tui_step_start "$step" "$total" "$desc"
    "$@" > "$tmpfile" 2>&1

    local new_fails=$((doctor_failed - pre_failed))
    local new_fixes=$((doctor_fixed - pre_fixed))

    # Count non-empty output lines
    local lines=0
    [[ -s "$tmpfile" ]] && lines=$(grep -c '.' "$tmpfile" 2>/dev/null || true)

    # For single-result steps, extract the message for inline display
    local msg=""
    if [[ $lines -eq 1 ]]; then
        msg=$(sed 's/\x1b\[[0-9;]*m//g; s/^[[:space:]]*//; s/^[✓✗⚠→] //' "$tmpfile")
    fi

    local status=pass
    if [[ $new_fails -gt 0 ]]; then
        status=fail
        tui_step_fail "${msg:-$desc}"
    elif [[ $new_fixes -gt 0 ]]; then
        status=fixed
        tui_step_warn "${msg:-Fixed: $desc}"
    else
        tui_step_done "${msg:-$desc}"
    fi
    [[ -n "${INIR_DOCTOR_REPORT:-}" ]] && printf '%s %s\n' "$step" "$status" >>"$INIR_DOCTOR_REPORT"

    # Expand details for multi-result steps
    (( lines > 1 )) && sed 's/^/  /' "$tmpfile"
    rm -f "$tmpfile"
}

run_doctor_with_fixes() {
    local total_steps=25
    local doctor_started_at=$SECONDS
    doctor_passed=0
    doctor_failed=0
    doctor_fixed=0

    # Step 1: Dependencies (special — may trigger interactive install)
    _doctor_run_step 1 $total_steps "Checking dependencies" check_dependencies

    if _doctor_wants 1 && [[ ${#doctor_missing_deps[@]} -gt 0 ]]; then
        detect_distro
        case "$OS_GROUP_ID" in
            arch|fedora|debian|ubuntu|void|aerynos)
                if ! $ask || tui_confirm "Install missing dependencies now?"; then
                    SKIP_SYSUPDATE=true
                    ONLY_MISSING_DEPS="${doctor_missing_deps[*]}"
                    # a subshell: a package the distro refuses fails this step, the other checks still run
                    if ! (source ./sdata/subcmd-install/1.deps-router.sh); then
                        doctor_fail "Dependency installation failed"
                    elif [[ "$OS_GROUP_ID" == void ]] && ! configure_void_ydotool_uinput; then
                        doctor_fail "Could not configure the ydotool provider"
                    elif [[ "$OS_GROUP_ID" == void ]] && ! reconcile_inir_supervisor >/dev/null; then
                        doctor_fail "Could not activate the ydotool provider"
                    else
                        # Re-check after a successful repair.
                        doctor_passed=0; doctor_failed=0; doctor_fixed=0
                        [[ -n "${INIR_DOCTOR_REPORT:-}" ]] && sed -i '/^1 /d' "$INIR_DOCTOR_REPORT"
                        _doctor_run_step 1 $total_steps "Re-checking dependencies" check_dependencies
                    fi
                fi
                ;;
            *)
                echo -e "  ${STY_YELLOW}Automatic install not available for ${OS_GROUP_ID}. Install manually.${STY_RST}"
                ;;
        esac
    fi

    _doctor_run_step 2  $total_steps "Checking fonts"                check_fonts
    _doctor_run_step 3  $total_steps "Checking repo checkout"        check_repo_checkout_state
    _doctor_run_step 4  $total_steps "Checking critical files"       check_critical_files
    _doctor_run_step 5  $total_steps "Checking script permissions"   check_script_permissions
    _doctor_run_step 6  $total_steps "Checking launcher"             check_launcher_health
    _doctor_run_step 7  $total_steps "Checking user config"          check_user_config
    _doctor_run_step 8  $total_steps "Checking state directories"    check_state_directories
    _doctor_run_step 9  $total_steps "Checking version tracking"     check_version_tracking
    _doctor_run_step 10 $total_steps "Checking file manifest"        check_manifest
    _doctor_run_step 11 $total_steps "Checking user service"         check_service_unit_health
    _doctor_run_step 12 $total_steps "Checking the compositor"       check_niri_running
    _doctor_run_step 13 $total_steps "Checking helpers"              check_helpers
    _doctor_run_step 14 $total_steps "Checking stale local quickshell" check_stale_local_quickshell

    # Step 15 pre-check: the CLI owns the rebuild for every install kind (`inir doctor --fix-abi`).
    # It runs outside _doctor_run_step so the build and its prompts show live in the terminal; the binary asked
    # already when it hands one step over (--report).
    if _doctor_wants 15 && [[ -z "${INIR_DOCTOR_REPORT:-}" ]] && ! _doctor_abi_detect; then
        echo ""
        echo -e "  ${STY_YELLOW}Quickshell was built for another Qt version: $_doctor_abi_msg${STY_RST}"
        echo -e "  ${STY_FAINT}Quickshell uses Qt internals and asks to be rebuilt after every Qt update. Until then it can crash.${STY_RST}"
        local _inir_cli
        _inir_cli="$(doctor_repo_root)/scripts/inir"
        if $ask && [[ -t 0 && -t 1 && -f "$_inir_cli" ]]; then
            echo ""
            if bash "$_inir_cli" doctor --fix-abi && _doctor_abi_detect; then
                doctor_fixed=$((doctor_fixed + 1))
            fi
        fi
        echo ""
    fi

    _doctor_run_step 15 $total_steps "Checking Quickshell/Qt ABI"    check_quickshell_abi
    _doctor_run_step 16 $total_steps "Checking password prompts"     check_polkit_agent
    _doctor_run_step 17 $total_steps "Checking Quickshell"           check_quickshell_loads
    _doctor_run_step 18 $total_steps "Checking theme colors"         check_matugen_colors
    _doctor_run_step 19 $total_steps "Checking Qt theming"           check_qt_theming
    _doctor_run_step 20 $total_steps "Checking conflicting services" check_conflicting_services
    _doctor_run_step 21 $total_steps "Checking other shells"         check_conflicting_shells
    _doctor_run_step 22 $total_steps "Checking wallpaper health"     check_wallpaper_health
    _doctor_run_step 23 $total_steps "Checking environment variables" check_environment_vars
    _doctor_run_step 24 $total_steps "Checking Niri config"          check_niri_config
    _doctor_run_step 25 $total_steps "Checking graphics renderer"    check_graphics_stack

    if [[ -n "${INIR_DOCTOR_ONLY:-}" ]]; then
        [[ $doctor_failed -eq 0 ]]
        return
    fi

    echo ""
    tui_divider
    echo ""

    # Summary
    tui_title "Summary"
    echo ""
    tui_badge_row \
        "Passed" "$doctor_passed" "success" \
        "Fixed" "$doctor_fixed" "warning" \
        "Failed" "$doctor_failed" "error" \
        "Time" "$(tui_elapsed "$doctor_started_at")" "muted"

    echo ""
    if [[ $doctor_failed -gt 0 ]]; then
        tui_error "Some issues need manual attention."
        tui_info "Start with: ./setup status"
        tui_info "Then read logs: inir logs"
        return 1
    elif [[ $doctor_fixed -gt 0 ]]; then
        tui_success "All issues fixed automatically."
        tui_info "Restart the shell to apply: inir restart"
    else
        tui_success "Everything looks good!"
    fi
}

# Legacy function name for compatibility
run_doctor() {
    run_doctor_with_fixes
}
