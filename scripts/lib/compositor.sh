# Which compositor runs this session, and the few facts scripts ask it for, on Niri and on Umbriel alike.
# Source it; nothing runs on load.

# ── Which compositors iNiR sets itself up on ──────────────────────────────────────────────────────────────────────
# The person's pick, the file "compositor" in iNiR's config dir: "niri" (Umbriel is left as it is: no config,
# the shell does not start there), "umbriel" or "both". No file means nobody asked (an update from v2.33, an
# unattended install): Niri, and Umbriel too the moment it is installed or logged into.
compositor_choice_file() {
    local h="${XDG_CONFIG_HOME:-$HOME/.config}" d
    # resolve_inir_config_dir's rule (sdata/lib/environment-variables.sh, inir-cli's Env.configDir)
    if [[ -L "$h/illogical-impulse" && -d "$h/inir" ]]; then d="$h/inir"
    elif [[ -d "$h/illogical-impulse" ]]; then d="$h/illogical-impulse"
    else d="$h/inir"
    fi
    echo "${DOTS_CORE_CONFDIR:-$d}/compositor"
}

compositor_choice() {
    _compositor_native compositor-policy choice "$(dirname "$(compositor_choice_file)")"
}

compositor_set_choice() {
    case "$1" in niri|umbriel|both|jay|hyprland) ;; *) return 2 ;; esac
    _compositor_native compositor-policy choose "$(dirname "$(compositor_choice_file)")" "$1"
}

# Whether iNiR may set itself up on Umbriel (config, colours, the shell at login).
compositor_umbriel_wanted() { case "$(compositor_choice)" in niri|jay|hyprland) return 1 ;; *) return 0 ;; esac; }

compositor_hyprland_supported() {
    local version major minor
    version="$(Hyprland --version 2>/dev/null | head -1)" || return 1
    [[ "$version" =~ Hyprland[[:space:]]+([0-9]+)\.([0-9]+) ]] || return 1
    major="${BASH_REMATCH[1]}" minor="${BASH_REMATCH[2]}"
    (( major > 0 || minor >= 55 ))
}

_compositor_payload() { (cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd); }

# _compositor_run WORDS: a command of the inir binary about this tree, not the installed one
_compositor_run() (
    declare -F inir_cli_run >/dev/null || source "$(_compositor_payload)/sdata/lib/native-cli.sh" || return 1
    INIR_RUNTIME_DIR="$(_compositor_payload)"
    export INIR_RUNTIME_DIR
    inir_cli_run "$@"
)

_compositor_native() (
    if ! declare -F inir_native_cli >/dev/null; then
        source "$(dirname "${BASH_SOURCE[0]}")/../../sdata/lib/native-cli.sh" || return 1
    fi
    SKIP_ALLDEPS="${SKIP_ALLDEPS:-false}" USE_ELEVATE="${USE_ELEVATE:-false}" \
        inir_native_cli "$@"
)

_compositor_native_package() (
    local payload
    payload="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || return 1
    _compositor_native compositor-package install "$payload" "$1"
)

compositor_install_hyprland_package() {
    _compositor_native_package hyprland
}

compositor_install_jay_package() {
    _compositor_native_package jay
}

compositor_jay_config_path() {
    _compositor_native compositor-policy jay-path
}

compositor_install_jay_config() {
    local src="$1" dest="${2:-$(compositor_jay_config_path)}"
    [[ -f "$src/config.toml" && "$dest" == /* ]] || return 1
    COMPOSITOR_CONFIG_RESULT="$(_compositor_native compositor-policy install-jay "$(realpath "$src")" "$dest")" && [[ -n "$COMPOSITOR_CONFIG_RESULT" ]]
}

compositor_hyprland_off_file() { printf '%s/hyprland-off\n' "$(dirname "$(compositor_choice_file)")"; }
compositor_hyprland_wanted() {
    _compositor_native compositor-policy hyprland-wanted "$(dirname "$(compositor_choice_file)")" "${XDG_CONFIG_HOME:-$HOME/.config}"
}

compositor_enable_hyprland() {
    _compositor_native compositor-policy hyprland-enable "$(dirname "$(compositor_choice_file)")"
}

# The units inir.service is wired under, one per line: every compositor as soon as one is installed (one added later
# starts the shell too), Umbriel's only when the person did not pick Niri alone. Nothing when none is installed.
compositor_units() {
    local unit
    for unit in niri.service umbriel.service rin-session.target hyprland-session.target; do
        systemctl --user cat "$unit" &>/dev/null || continue
        echo niri.service
        compositor_umbriel_wanted && echo umbriel.service
        systemctl --user cat rin-session.target &>/dev/null && echo rin-session.target
        compositor_hyprland_wanted && echo hyprland-session.target
        return 0
    done
    return 1
}

# niri, umbriel, hyprland or nothing. Umbriel first: a nested one inherits the outer NIRI_SOCKET.
compositor_name() {
    local desktop="${XDG_CURRENT_DESKTOP:-}"
    local token
    local -a desktops
    IFS=: read -ra desktops <<< "${desktop,,}"
    for token in "${desktops[@]}"; do
        case "$token" in niri|umbriel|hyprland|jay|rin) echo "$token"; return 0 ;; esac
    done
    [[ -z "$desktop" ]] || return 0
    if [ -n "${RIN_SOCKET:-}" ] && [ -S "$RIN_SOCKET" ] && command -v rin >/dev/null 2>&1; then
        echo rin
    elif [ -n "${UMBRIEL_SOCKET:-}" ] && [ -S "$UMBRIEL_SOCKET" ] && command -v umbriel >/dev/null 2>&1; then
        echo umbriel
    elif [ -n "${NIRI_SOCKET:-}" ] && command -v niri >/dev/null 2>&1; then
        echo niri
    elif [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1; then
        echo hyprland
    fi
}

# A session start under Rin: iNiR's keys, hot corner and default window rules live in their own files in Rin's
# binds.d and rules.d, brought up to date on every login (Rin reloads them live). The person's overrides go in later
# files, such as 90-user.toml, which win. A README beside them says which file does what.
compositor_rin_session_start() {
    [[ "$(compositor_name)" == rin ]] || return 0
    local base="${XDG_CONFIG_HOME:-$HOME/.config}/rin"
    local src dest name
    for pair in "binds.d:70-inir.toml" "rules.d:30-inir.toml" ".:README.md"; do
        dest="$base/${pair%%:*}"
        name="${pair#*:}"
        src="$1/${pair%%:*}/$name"
        [[ -f "$src" ]] || continue
        cmp -s "$src" "$dest/$name" && continue
        # written beside it and renamed: Rin never reads half a file
        mkdir -p "$dest" && install -m 644 "$src" "$dest/.${name}.part" && mv -f "$dest/.${name}.part" "$dest/$name"
    done
    # Rin's title bars, outlines, switcher and overview take the current theme now, not at the next theme change.
    local root_dir="${1%/defaults/rin}"
    local colors="$root_dir/scripts/lib/apply-targets.sh"
    [[ -f "$colors" ]] && bash "$colors" rin >/dev/null 2>&1 || true
    # Keep clipboard history populated on Rin just as Niri and Umbriel startup configs do.
    if command -v wl-paste >/dev/null 2>&1 && command -v cliphist >/dev/null 2>&1; then
        if ! pgrep -u "$USER" -f 'wl-paste.*clipboard-store' >/dev/null 2>&1; then
            systemd-run --user --quiet --unit="inir-cliphist-text" --collect --service-type=simple \
                wl-paste --no-newline --type text --watch "$root_dir/scripts/lib/accel-run" clipboard-store >/dev/null 2>&1 || true
        fi
        if ! pgrep -u "$USER" -f 'wl-paste.*(__clipboard-image-store|clipboard-image-store.sh)' >/dev/null 2>&1; then
            systemd-run --user --quiet --unit="inir-cliphist-image" --collect --service-type=simple \
                wl-paste --type image --watch inir __clipboard-image-store >/dev/null 2>&1 || true
        fi
    fi
}

# ── Umbriel's config ──────────────────────────────────────────────────────────────────────────────────────────────
# Puts iNiR's Umbriel config (defaults/umbriel: config.toml and config.d; effects/ is read from the shell's own
# folder, never installed) in ~/.config/umbriel. A file of ours the person never changed is
# refreshed; one they changed is kept (`.inir-sums` remembers what we wrote); config.d/90-user-extra.toml is theirs
# and only created. A config.toml that is not iNiR's is their own setup: nothing is touched. The one the early
# iNiR-Umbriel port wrote ("# iNiR defaults for Umbriel") no longer loads in today's Umbriel: it is moved aside
# whole to umbriel.inir-old-<time> and replaced.
# Sets COMPOSITOR_CONFIG_RESULT (installed | replaced | updated | current | foreign), COMPOSITOR_CONFIG_KEPT (files
# kept) and COMPOSITOR_CONFIG_BACKUP (where a replaced config went).
compositor_umbriel_config_state() {
    _compositor_native compositor-policy state umbriel "${1:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}"
}

compositor_install_umbriel_config() {
    _compositor_install_config umbriel "$1" "${2:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}" ""
}

compositor_install_hyprland_config() {
    _compositor_install_config hyprland "$1" "${2:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}" "${3:-}"
}

# Writes MAIN and config.d/*.EXT from SRC into DEST by the rules above.
_compositor_install_config() {
    local output
    local -a result
    COMPOSITOR_CONFIG_RESULT="" COMPOSITOR_CONFIG_KEPT="" COMPOSITOR_CONFIG_BACKUP=""
    output="$(_compositor_run __compositor-install "$@")" || return
    mapfile -t result <<< "$output"
    COMPOSITOR_CONFIG_RESULT="${result[0]:-}"
    COMPOSITOR_CONFIG_KEPT="${result[1]:-}"
    COMPOSITOR_CONFIG_BACKUP="${result[2]:-}"
    [[ -n "$COMPOSITOR_CONFIG_RESULT" ]]
}

# Installs Umbriel and its screen-sharing portal where iNiR knows how: a distribution repository first (CachyOS ships
# it), then the AUR; Terra on Fedora; Noctalia's APT repository on Debian and Ubuntu; AerynOS and Void, which don't
# package it, build both (provider_umbriel). Elsewhere it prints where Umbriel's own guide is and fails.
compositor_install_umbriel_package() {
    _compositor_native_package umbriel
}

# ── Niri → Umbriel ────────────────────────────────────────────────────────────────────────────────────────────────
# Brings the person's Niri habits to Umbriel: every keybind (a spawn as is, a Niri action through the pair iNiR's
# own defaults give for the same key), the keys they removed from iNiR's defaults, keyboard layout and repeat.
# Writes config.d/60-from-niri.toml (iNiR's config includes it, 90-user-extra still wins). Needs inir-accel and jq.
compositor_sync_umbriel_from_niri() {
    _compositor_run __compositor-sync umbriel "$(_compositor_payload)" "${1:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}"
}

compositor_sync_hyprland_from_niri() {
    _compositor_run __compositor-sync hyprland "$(_compositor_payload)" "${1:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}"
}
