# What the inir binary's doctor asks setup for (./setup repair-provider): installing packages and fonts, and where the
# installed runtime is. The checks and every other repair are the binary's (inir doctor).
# This script is meant to be sourced.

# shellcheck shell=bash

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

doctor_runtime_dir() {
    local target
    target="$(get_runtime_shell_dir)"
    if [[ -n "$target" && -f "$target/shell.qml" ]]; then
        printf '%s' "$target"
    fi
}

# Repairs of a copied installation must use its own assets and binary pins.
# The Git checkout may already contain an update that did not get installed.
doctor_payload_root() {
    local payload
    payload="$(doctor_runtime_dir)"
    if [[ -n "$payload" ]]; then
        printf '%s' "$payload"
        return
    fi
    case "$(get_installed_install_mode)" in
        repo-copy|package-managed) return 1 ;;
        *) doctor_repo_root ;;
    esac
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

# Shared provider actions. Go Doctor supplies the diagnosed missing IDs or
# font names; the bootstrap Doctor uses the same installation functions.
doctor_install_missing_dependencies() {
    [[ $# -gt 0 ]] || return 2
    local id
    for id; do [[ "$id" =~ ^[a-zA-Z0-9][a-zA-Z0-9._+-]*$ ]] || return 2; done
    case "$OS_GROUP_ID" in arch|fedora|debian|ubuntu|void|aerynos) ;; *) return 2 ;; esac
    if $ask && ! tui_confirm "Install missing dependencies now?"; then return 1; fi
    (
        SKIP_SYSUPDATE=true
        ONLY_MISSING_DEPS="$*"
        source ./sdata/subcmd-install/1.deps-router.sh
    ) || return 1
    if [[ "$OS_GROUP_ID" == void ]]; then
        configure_void_ydotool_uinput && reconcile_inir_supervisor >/dev/null || return 1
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
                "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbols${glyph_set}%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf" 2>/dev/null && return 0
            ;;
        "JetBrainsMono Nerd Font")
            install_user_jetbrains_nerd
            return $?
            ;;
        "Roboto Flex")
            install_user_roboto_flex
            return $?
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

doctor_install_fonts() {
    local font package failed=0
    doctor_fonts_fixed=0
    for font; do
        case "$font" in
            "Material Symbols Rounded") package=ttf-material-symbols-variable ;;
            "JetBrainsMono Nerd Font") package=ttf-jetbrains-mono-nerd ;;
            "Roboto Flex") package=ttf-roboto-flex ;;
            "Rubik") package=ttf-rubik-vf ;;
            "Space Grotesk") package=otf-space-grotesk ;;
            "Readex Pro") package=ttf-readex-pro ;;
            "Gabarito") package=ttf-gabarito-git ;;
            "Oxanium") package=ttf-oxanium ;;
            "Noto Color Emoji") package=noto-fonts-emoji ;;
            *) return 2 ;;
        esac
        if _try_install_font_package "$package" "$font"; then
            ((doctor_fonts_fixed++)) || true
        else
            failed=1
        fi
    done
    if ((doctor_fonts_fixed > 0)); then
        fc-cache -f "${XDG_DATA_HOME}/fonts" 2>/dev/null || true
        fc-cache -f 2>/dev/null || true
    fi
    return "$failed"
}
