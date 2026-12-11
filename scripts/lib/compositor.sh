# Which compositor runs this session, and the few facts scripts ask it for, on Niri and on Umbriel alike.
# Source it; nothing runs on load.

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

compositor_resolve_environment() {
    [[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}${XDG_CURRENT_DESKTOP:-}${NIRI_SOCKET:-}${UMBRIEL_SOCKET:-}${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 0
    local key value
    while IFS='=' read -r key value; do
        case "$key" in
            XDG_RUNTIME_DIR|XDG_CURRENT_DESKTOP|WAYLAND_DISPLAY|DISPLAY|NIRI_SOCKET|UMBRIEL_SOCKET|HYPRLAND_INSTANCE_SIGNATURE) [[ -n "$value" ]] && export "$key=$value" ;;
        esac
    done < <(timeout 3 systemctl --user show-environment 2>/dev/null || true)
    return 0
}

compositor_alive() {
    case "$(compositor_name)" in
        niri) timeout 5 niri msg -j outputs | jq -e 'type == "object"' >/dev/null ;;
        umbriel) timeout 5 umbriel outputs --json | jq -e 'type == "array"' >/dev/null ;;
        hyprland) timeout 5 hyprctl -j monitors | jq -e 'type == "array"' >/dev/null ;;
        jay) timeout 5 jay pid | grep -Eq '^[1-9][0-9]*$' ;;
        *) return 1 ;;
    esac
}

# The output the pointer and keyboard are on, by its connector name (DP-1).
compositor_focused_output() {
    case "$(compositor_name)" in
        rin) rin msg outputs 2>/dev/null | jq -r '.ok | map(select(.focused))[0].name // ""' ;;
        umbriel) umbriel outputs --json 2>/dev/null | jq -r 'map(select(.focused))[0].name // ""' ;;
        niri) niri msg -j focused-output 2>/dev/null | jq -r '.name // ""' ;;
        hyprland) hyprctl monitors -j 2>/dev/null | jq -r 'map(select(.focused))[0].name // ""' ;;
        jay) jay --json randr show 2>/dev/null | jq -r '[.drm_devices[].connectors[] | select(.output != null) | .name] | if length == 1 then .[0] else "" end' ;;
    esac
}

# First and last workspace index of an output, as "FIRST LAST".
compositor_workspace_range() {
    local output="$1"
    case "$(compositor_name)" in
        rin) rin msg workspaces 2>/dev/null | jq -r --arg o "$output" '[.ok[] | select(.output == $o) | .index] | sort | "\(first // "") \(last // "")"' ;;
        umbriel) umbriel workspaces --json 2>/dev/null | jq -r --arg o "$output" '[.[] | select(.output == $o) | .index] | sort | "\(first // "") \(last // "")"' ;;
        niri) niri msg -j workspaces 2>/dev/null | jq -r --arg o "$output" '[.[] | select(.output == $o) | .idx] | sort | "\(first // "") \(last // "")"' ;;
        hyprland) hyprctl workspaces -j 2>/dev/null | jq -r --arg o "$output" '[.[] | select(.monitor == $o and .id > 0) | .id] | sort | "\(first // "") \(last // "")"' ;;
        jay) jay --json tree query -r root 2>/dev/null | jq -r --arg o "$output" '[.. | objects | select(.type? == "workspace" and .output == $o and .workspace_type == "normal") | .workspace | select(test("^[1-9][0-9]*$")) | tonumber] | sort | "\(first // "") \(last // "")"' ;;
    esac
}

# The widest current mode across outputs, as WIDTHxHEIGHT.
compositor_max_resolution() {
    case "$(compositor_name)" in
        rin) rin msg outputs 2>/dev/null | jq -r '[.ok[] | .modes[]? | select(.current)] | max_by(.width * .height) // empty | "\(.width)x\(.height)"' ;;
        umbriel) umbriel outputs --json 2>/dev/null | jq -r '[.[] | .modes[]? | select(.current)] | max_by(.width * .height) // empty | "\(.width)x\(.height)"' ;;
        niri) niri msg -j outputs 2>/dev/null | jq -r '[.[] | .current_mode as $c | .modes[$c]? // empty] | max_by(.width * .height) // empty | "\(.width)x\(.height)"' ;;
        hyprland) hyprctl monitors -j 2>/dev/null | jq -r 'max_by(.width * .height) // empty | "\(.width)x\(.height)"' ;;
        jay) jay --json randr show 2>/dev/null | jq -r '[.drm_devices[].connectors[] | .output.mode? // empty] | max_by(.width * .height) // empty | "\(.width)x\(.height)"' ;;
    esac
}

compositor_layers() {
    case "$(compositor_name)" in
        niri) niri msg layers 2>/dev/null | awk -F'"' '/Namespace:/ { print $2 }' ;;
        umbriel) umbriel layers --json 2>/dev/null | jq -r '.. | objects | .namespace? // empty' ;;
        hyprland) hyprctl -j layers 2>/dev/null | jq -r '.. | objects | .namespace? // empty' ;;
        jay) jay --json tree query -r --all-clients root 2>/dev/null | jq -r --argjson pid "$1" '.. | objects | select(.type? == "layer-surface" and .client.pid == $pid) | "layer-surface (\(.position.width)x\(.position.height))"' ;;
    esac
}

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
    local native_status
    if _compositor_native compositor-policy choice "$(dirname "$(compositor_choice_file)")"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    local v; v="$(head -n1 "$(compositor_choice_file)" 2>/dev/null | tr -d '[:space:]')"
    case "$v" in niri|umbriel|both|jay|hyprland) echo "$v" ;; esac
}

compositor_set_choice() {
    case "$1" in niri|umbriel|both|jay|hyprland) ;; *) return 2 ;; esac
    local native_status
    if _compositor_native compositor-policy choose "$(dirname "$(compositor_choice_file)")" "$1"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    local f; f="$(compositor_choice_file)"
    mkdir -p "$(dirname "$f")" && printf '%s\n' "$1" > "$f"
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

_compositor_native() (
    local payload
    payload="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || return 1
    if ! declare -F inir_native_cli >/dev/null; then
        [[ -f "$payload/sdata/lib/native-cli.sh" ]] || return 127
        source "$payload/sdata/lib/native-cli.sh" || return 1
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
    local native_status
    if _compositor_native_package hyprland; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    compositor_hyprland_supported && return 0
    if command -v pacman >/dev/null 2>&1 && pacman -Si hyprland >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm hyprland && compositor_hyprland_supported && return 0
    fi
    echo "Install Hyprland 0.55 or newer from your distribution, then run: inir compositor add hyprland" >&2
    return 1
}

compositor_install_jay_package() {
    local native_status
    if _compositor_native_package jay; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    command -v jay >/dev/null 2>&1 && jay version >/dev/null 2>&1 && return 0
    if command -v pacman >/dev/null 2>&1; then
        if pacman -Si jay >/dev/null 2>&1; then
            sudo pacman -S --needed --noconfirm jay && jay version >/dev/null 2>&1 && return 0
        fi
        local helper
        for helper in paru yay; do
            command -v "$helper" >/dev/null 2>&1 || continue
            "$helper" -S --needed --noconfirm jay && jay version >/dev/null 2>&1 && return 0
            break
        done
    fi
    echo "Install Jay from your distribution or https://github.com/mahkoh/jay, then run: inir compositor add jay" >&2
    return 1
}

compositor_jay_config_path() {
    local native_status
    if _compositor_native compositor-policy jay-path; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    if command -v jay >/dev/null 2>&1; then jay config path; else printf '%s/config.toml\n' "${JAY_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/jay}"; fi
}

compositor_install_jay_config() {
    local src="$1" dest="${2:-$(compositor_jay_config_path)}" tmp
    [[ -f "$src/config.toml" && "$dest" == /* ]] || return 1
    COMPOSITOR_CONFIG_RESULT=""
    local native_status
    if COMPOSITOR_CONFIG_RESULT="$(_compositor_native compositor-policy install-jay "$(realpath "$src")" "$dest")"; then
        [[ -n "$COMPOSITOR_CONFIG_RESULT" ]]; return $?
    else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    if [[ -e "$dest" || -L "$dest" ]]; then
        if cmp -s "$src/config.toml" "$dest"; then COMPOSITOR_CONFIG_RESULT=current
        else COMPOSITOR_CONFIG_RESULT=foreign; fi
        return 0
    fi
    mkdir -p "$(dirname "$dest")" || return 1
    tmp=$(mktemp "$(dirname "$dest")/.inir-jay.XXXXXX") || return 1
    if ! cat "$src/config.toml" > "$tmp" || ! chmod 644 "$tmp" || ! ln -T "$tmp" "$dest"; then
        rm -f "$tmp"
        return 1
    fi
    rm -f "$tmp"
    COMPOSITOR_CONFIG_RESULT=installed
}

compositor_hyprland_off_file() { printf '%s/hyprland-off\n' "$(dirname "$(compositor_choice_file)")"; }
compositor_hyprland_wanted() {
    local native_status
    if _compositor_native compositor-policy hyprland-wanted "$(dirname "$(compositor_choice_file)")" "${XDG_CONFIG_HOME:-$HOME/.config}"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    [[ ! -f "$(compositor_hyprland_off_file)" && "$(compositor_hyprland_config_state)" != foreign ]]
}

compositor_enable_hyprland() {
    local native_status
    if _compositor_native compositor-policy hyprland-enable "$(dirname "$(compositor_choice_file)")"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    rm -f "$(compositor_hyprland_off_file)"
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

# A session start under Umbriel: the first login with no config of their own gets iNiR's (the early port's one is
# moved aside), and every login brings their Niri keys and keyboard along, so nothing has to be typed. Their own
# config is never touched. Quiet; the launcher runs it beside the shell.
compositor_umbriel_session_start() {
    local src="$1" dest="${XDG_CONFIG_HOME:-$HOME/.config}/umbriel"
    [[ "$(compositor_name)" == umbriel ]] && compositor_umbriel_wanted || return 0
    case "$(compositor_umbriel_config_state "$dest")" in
        foreign) return 0 ;;
        none|old)
            compositor_install_umbriel_config "$src" "$dest" || return 1
            compositor_sync_umbriel_from_niri "$dest" || true
            # Umbriel started on its built-in config: it loads and watches iNiR's from now on.
            umbriel config-replace "$dest/config.toml" >/dev/null 2>&1 || true
            # The colours file comes with the next theme change; write it now from the current colours.
            local colors="${src%/defaults/umbriel}/scripts/lib/apply-targets.sh"
            [[ -f "$colors" ]] && bash "$colors" umbriel >/dev/null 2>&1 || true
            ;;
        inir) compositor_sync_umbriel_from_niri "$dest" || true ;;
    esac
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
    local conf="${1:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}/config.toml"
    local native_status
    if _compositor_native compositor-policy state umbriel "$(dirname "$conf")"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    if [[ ! -f "$conf" ]]; then echo none
    elif grep -q '^# iNiR — Umbriel configuration' "$conf"; then echo inir
    elif grep -q '^# iNiR defaults for Umbriel' "$conf"; then echo old
    else echo foreign
    fi
}

compositor_install_umbriel_config() {
    local src="$1" dest="${2:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}"
    COMPOSITOR_CONFIG_RESULT="" COMPOSITOR_CONFIG_KEPT="" COMPOSITOR_CONFIG_BACKUP=""
    if [[ -z "${INIR_COMPOSITOR_INSTALL_LEGACY:-}" ]]; then
        local lib repo output
        lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
        repo="${lib%/scripts/lib}"
        output="$(INIR_RUNTIME_DIR="$repo" "$repo/scripts/inir" __compositor-install umbriel "$src" "$dest" "")" || return $?
        local -a result
        mapfile -t result <<< "$output"
        COMPOSITOR_CONFIG_RESULT="${result[0]:-}"
        COMPOSITOR_CONFIG_KEPT="${result[1]:-}"
        COMPOSITOR_CONFIG_BACKUP="${result[2]:-}"
        [[ -n "$COMPOSITOR_CONFIG_RESULT" ]]
        return $?
    fi
    [[ -f "$src/config.toml" ]] || return 1
    case "$(compositor_umbriel_config_state "$dest")" in
        foreign) COMPOSITOR_CONFIG_RESULT=foreign; return 0 ;;
        old)
            COMPOSITOR_CONFIG_BACKUP="$dest.inir-old-$(date +%Y%m%d-%H%M%S)"
            mv "$dest" "$COMPOSITOR_CONFIG_BACKUP" || return 1 ;;
    esac
    _compositor_install_config "$src" "$dest" config.toml toml
}

compositor_hyprland_config_state() {
    local conf="${1:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}/hyprland.lua"
    local native_status
    if _compositor_native compositor-policy state hyprland "$(dirname "$conf")"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    if [[ ! -f "$conf" ]]; then echo none
    elif grep -q '^-- iNiR — Hyprland configuration' "$conf"; then echo inir
    elif grep -q 'autogenerated = true' "$conf"; then echo old
    else echo foreign
    fi
}

compositor_install_hyprland_config() {
    local src="$1" dest="${2:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}" take="${3:-}" stamp
    COMPOSITOR_CONFIG_RESULT="" COMPOSITOR_CONFIG_KEPT="" COMPOSITOR_CONFIG_BACKUP=""
    if [[ -z "${INIR_COMPOSITOR_INSTALL_LEGACY:-}" ]]; then
        local lib repo output
        lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
        repo="${lib%/scripts/lib}"
        output="$(INIR_RUNTIME_DIR="$repo" "$repo/scripts/inir" __compositor-install hyprland "$src" "$dest" "${take:-}")" || return $?
        local -a result
        mapfile -t result <<< "$output"
        COMPOSITOR_CONFIG_RESULT="${result[0]:-}"
        COMPOSITOR_CONFIG_KEPT="${result[1]:-}"
        COMPOSITOR_CONFIG_BACKUP="${result[2]:-}"
        [[ -n "$COMPOSITOR_CONFIG_RESULT" ]]
        return $?
    fi
    [[ -f "$src/hyprland.lua" ]] || return 1
    stamp="$(date +%Y%m%d-%H%M%S)"
    case "$(compositor_hyprland_config_state "$dest")" in
        foreign)
            [[ "$take" == take ]] || { COMPOSITOR_CONFIG_RESULT=foreign; return 0; }
            if [[ -d "$dest/config.d" && ! -f "$dest/.inir-sums" ]]; then
                mv "$dest/config.d" "$dest/config.d.inir-old-$stamp" || return 1
            fi
            COMPOSITOR_CONFIG_BACKUP="$dest/hyprland.lua.inir-old-$stamp"
            mv "$dest/hyprland.lua" "$COMPOSITOR_CONFIG_BACKUP" || return 1 ;;
        old)
            COMPOSITOR_CONFIG_BACKUP="$dest/hyprland.lua.inir-old-$stamp"
            mv "$dest/hyprland.lua" "$COMPOSITOR_CONFIG_BACKUP" || return 1 ;;
    esac
    _compositor_install_config "$src" "$dest" hyprland.lua lua
}

compositor_hyprland_session_start() {
    local src="$1" dest="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
    [[ "$(compositor_name)" == hyprland ]] || return 0
    compositor_hyprland_wanted || return 0
    compositor_install_hyprland_config "$src" "$dest" || return 1
    local colors="${src%/defaults/hyprland}/scripts/lib/apply-targets.sh" synced=""
    [[ -f "$colors" ]] && bash "$colors" hyprland >/dev/null 2>&1 || true
    [[ -f "$dest/config.d/60-from-niri.lua" ]] || synced=new
    compositor_sync_hyprland_from_niri "$dest" >/dev/null 2>&1 || synced=""
    [[ "$COMPOSITOR_CONFIG_RESULT" == current && -z "$synced" ]] || hyprctl reload >/dev/null 2>&1 || true
}

# Writes MAIN and config.d/*.EXT from SRC into DEST by the rules above.
_compositor_install_config() {
    local src="$1" dest="$2" main="$3" ext="$4"
    local sums="$dest/.inir-sums" rel want have recorded new_sums="" changed=false fresh=false
    [[ -f "$dest/$main" ]] || fresh=true
    mkdir -p "$dest/config.d" || return 1
    while IFS= read -r rel; do
        want=$(sha256sum < "$src/$rel" | cut -d' ' -f1)
        if [[ -f "$dest/$rel" ]]; then
            have=$(sha256sum < "$dest/$rel" | cut -d' ' -f1)
            if [[ "$have" == "$want" ]]; then
                new_sums+="$want $rel"$'\n'
                continue
            fi
            recorded=$(awk -v f="$rel" '$2 == f { print $1 }' "$sums" 2>/dev/null)
            if [[ "$have" != "$recorded" ]]; then
                COMPOSITOR_CONFIG_KEPT+="${COMPOSITOR_CONFIG_KEPT:+ }$rel"
                [[ -n "$recorded" ]] && new_sums+="$recorded $rel"$'\n'
                continue
            fi
        fi
        cp -f "$src/$rel" "$dest/$rel" || return 1
        new_sums+="$want $rel"$'\n'
        changed=true
    done < <(cd "$src" && find "$main" config.d -type f -name "*.$ext" ! -name "90-user-extra.$ext" | sort)
    if [[ ! -f "$dest/config.d/90-user-extra.$ext" && -f "$src/config.d/90-user-extra.$ext" ]]; then
        cp "$src/config.d/90-user-extra.$ext" "$dest/config.d/90-user-extra.$ext" || return 1
    fi
    printf '%s' "$new_sums" > "$sums"
    if [[ -n "$COMPOSITOR_CONFIG_BACKUP" ]]; then COMPOSITOR_CONFIG_RESULT=replaced
    elif $fresh; then COMPOSITOR_CONFIG_RESULT=installed
    elif $changed; then COMPOSITOR_CONFIG_RESULT=updated
    else COMPOSITOR_CONFIG_RESULT=current
    fi
}

# Installs Umbriel and its screen-sharing portal where iNiR knows how: a distribution repository first (CachyOS ships
# it), then the AUR; Terra on Fedora; Noctalia's APT repository on Debian and Ubuntu; AerynOS and Void, which don't
# package it, build both (provider_umbriel). Elsewhere it prints where Umbriel's own guide is and fails.
compositor_install_umbriel_package() {
    local native_status
    if _compositor_native_package umbriel; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
    command -v umbriel >/dev/null 2>&1 && umbriel --version >/dev/null 2>&1 && return 0
    local guide="https://docs.noctalia.dev/umbriel/installation/"
    if command -v pacman >/dev/null 2>&1; then
        local pkgs=(umbriel)
        if pacman -Si umbriel >/dev/null 2>&1; then
            pacman -Si xdg-desktop-portal-umbriel >/dev/null 2>&1 && pkgs+=(xdg-desktop-portal-umbriel)
            # A broken umbriel-git (a library it was built against is gone) is replaced, not kept beside it.
            sudo pacman -S --needed "${pkgs[@]}" && return 0
            return 1
        fi
        local helper
        for helper in paru yay; do
            if command -v "$helper" >/dev/null 2>&1; then
                "$helper" -S --needed umbriel-git && return 0
                return 1
            fi
        done
        echo "Umbriel is in the AUR (umbriel-git); install paru or yay, or see $guide" >&2
        return 1
    fi
    if command -v dnf >/dev/null 2>&1; then
        # Umbriel's Fedora builds live in Terra (Fyra Labs); added the way Terra's docs say, its key checked
        if ! dnf repolist 2>/dev/null | grep -qi terra; then
            echo "Umbriel comes from Terra, Fyra Labs' repository: adding it" >&2
            sudo dnf install -y --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
                --setopt='terra.gpgkey=https://repos.fyralabs.com/terra$releasever/key.asc' terra-release \
                || { echo "Could not add Terra; see $guide" >&2; return 1; }
        fi
        sudo dnf install -y umbriel-nightly && return 0
        return 1
    fi
    if command -v apt-get >/dev/null 2>&1; then
        # Noctalia's own APT repository, added the way Umbriel's guide says: Debian trixie and Ubuntu 26.04 (from its
        # backports suites, which apt only takes when asked), sid and Ubuntu 26.10 (and what is built on them). Debian
        # testing and older Ubuntu have no build there.
        local codename suite target=() keyring=/usr/share/keyrings/nickh-archive-keyring.gpg
        codename="$(. /etc/os-release 2>/dev/null; echo "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}")"
        apt-cache policy 2>/dev/null | grep -q ' a=unstable,' && codename=sid
        case "$codename" in
            trixie|resolute) suite="$codename"; target=(-t "$codename-backports") ;;
            sid) suite=unstable ;;
            stonking) suite=stonking ;;
            *) echo "Noctalia's APT repository has no Umbriel for ${codename:-this release}; its guide: $guide" >&2; return 1 ;;
        esac
        if [[ ! -f "$keyring" ]]; then
            local deb; deb="$(mktemp --suffix=.deb)" || return 1
            curl -fsSL --max-time 60 -o "$deb" https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb \
                && sudo dpkg -i "$deb" >/dev/null; rm -f "$deb"
            [[ -f "$keyring" ]] || { echo "Could not add Noctalia's APT key; see $guide" >&2; return 1; }
        fi
        [[ -f "/etc/apt/sources.list.d/noctalia-$suite.sources" ]] \
            || sudo curl -fsSL --max-time 60 -o "/etc/apt/sources.list.d/noctalia-$suite.sources" \
                "https://pkg.noctalia.dev/deb/noctalia-$suite.sources" \
            || { echo "Could not add Noctalia's APT repository; see $guide" >&2; return 1; }
        sudo apt-get update -qq && sudo apt-get install -y "${target[@]}" umbriel xdg-desktop-portal-umbriel && return 0
        return 1
    fi
    local dist=""
    command -v moss >/dev/null 2>&1 && dist=aerynos
    command -v xbps-install >/dev/null 2>&1 && dist=void
    if [[ -n "$dist" ]]; then
        # setup's own recipe; `inir compositor add umbriel` has none of setup's log helpers, so plain ones stand in
        local repo="${BASH_SOURCE[0]%/scripts/lib/*}"
        (
            declare -F log_warning >/dev/null || log_warning() { echo "$*" >&2; }
            declare -F log_success >/dev/null || log_success() { echo "$*"; }
            declare -F tui_info >/dev/null || tui_info() { echo "$*"; }
            declare -F pkg_sudo >/dev/null || pkg_sudo() { sudo "$@"; }
            source "$repo/sdata/lib/user-providers.sh" && source "$repo/sdata/dist-$dist/providers.sh" \
                && provider_umbriel
        ) && return 0
        echo "Umbriel could not be built here; its guide: $guide" >&2
        return 1
    fi
    echo "Install Umbriel the way its guide says for your distribution: $guide" >&2
    echo "Then run: inir compositor add umbriel" >&2
    return 1
}

# ── Niri → Umbriel ────────────────────────────────────────────────────────────────────────────────────────────────
# Brings the person's Niri habits to Umbriel: every keybind (a spawn as is, a Niri action through the pair iNiR's
# own defaults give for the same key), the keys they removed from iNiR's defaults, keyboard layout and repeat.
# Writes config.d/60-from-niri.toml (iNiR's config includes it, 90-user-extra still wins). Needs inir-accel and jq.
compositor_sync_umbriel_from_niri() {
    local dest="${1:-${XDG_CONFIG_HOME:-$HOME/.config}/umbriel}"
    local lib; lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local repo="${lib%/scripts/lib}" niri_dir="${XDG_CONFIG_HOME:-$HOME/.config}/niri"
    # Current CLI owns translation; bootstrap and older pins use the
    # matching compatibility adapter below.
    if [[ -z "${INIR_COMPOSITOR_SYNC_LEGACY:-}" ]]; then
        INIR_RUNTIME_DIR="$repo" "$repo/scripts/inir" __compositor-sync umbriel "$repo" "$dest"
        return $?
    fi
    local binds out="$dest/config.d/60-from-niri.toml" input_file
    [[ -d "$dest/config.d" ]] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    binds="$("$lib/accel-run" niri-config get-binds 2>/dev/null)" || return 1
    input_file="$niri_dir/config.d/10-input-and-cursor.kdl"; [[ -f "$input_file" ]] || input_file="$niri_dir/config.kdl"
    jq -nr --argjson user "$binds" \
        --rawfile niriDef "$repo/defaults/niri/config.d/70-binds.kdl" \
        --rawfile umbDef "$repo/defaults/umbriel/config.d/70-binds.toml" \
        --rawfile input "$(readlink -f "$input_file" 2>/dev/null || echo /dev/null)" '
      def words: [scan("\"((?:[^\"\\\\]|\\\\.)*)\"") | .[0]];
      def combo: gsub("WheelScroll"; "Wheel");
      def norm: gsub("\\s+"; " ") | sub("^ "; "") | sub(" ?;?$"; "");
      def shq: if test("^[A-Za-z0-9_./:@%+=,-]+$") then . else "\u0027" + gsub("\u0027"; "\u0027\\\\\u0027\u0027") + "\u0027" end;
      def tq: "\"" + (gsub("\\\\"; "\\\\\\\\") | gsub("\""; "\\\"")) + "\"";
      ($niriDef | split("\n") | map(select(test("^\\s*//") | not)
        | capture("^\\s*(?<k>[A-Za-z0-9_+]+)[^{]*\\{\\s*(?<a>[^}]*?)\\s*\\}") // empty
        | {key: (.k | combo), value: (.a | norm)}) | from_entries) as $nd
      | ($umbDef | split("\n") | map(capture("^\"(?<k>[^\"]+)\"\\s*=\\s*(?<v>.+)$") // empty
        | .v as $v | {key: .k, value: (($v | capture("^\"(?<a>(?:[^\"\\\\]|\\\\.)*)\"")) // ($v | capture("action\\s*=\\s*\"(?<a>(?:[^\"\\\\]|\\\\.)*)\"")) // {a: null}).a})
        | from_entries) as $ud
      | ([$nd | to_entries[] | select($ud[.key] != null) | {key: .value, value: $ud[.key]}] | from_entries) as $map
      | ($user.binds | map(select(.commented | not) | .key_combo |= combo)) as $ub
      | ($ub | map(.key_combo) ) as $have
      | [ $ub[] | (.action | norm) as $a
          | (if ($a | startswith("spawn-sh ")) then "spawn " + ($a | words | .[0])
             elif ($a | startswith("spawn ")) then "spawn " + ($a | words | map(shq) | join(" "))
             else $map[$a] end) as $u
          | select($u != null and $u != $ud[.key_combo])
          | [(.options | test("repeat=false")), (.options | test("allow-when-locked=true"))] as $o
          | "\(.key_combo | tq) = " + (if ($o | any) then "{ action = \($u | tq)" + (if $o[0] then ", repeat = false" else "" end)
              + (if $o[1] then ", allow_when_locked = true" else "" end) + " }" else ($u | tq) end)
          | if test("Wheel") then sub("\"(?<a>[^\"]+)\"$"; "{ action = \"\(.a)\", cooldown_ms = 150 }") else . end ] as $lines
      | [ $nd | keys[] | select(($have | index(.)) == null and $ud[.] != null) | "\(tq) = \"\"" ] as $gone
      | ($input | [scan("(?m)^\\s*(layout|variant|options)\\s+\"([^\"]*)\"")] | map({key: .[0], value: .[1]}) | from_entries) as $xkb
      | ($input | [scan("(?m)^\\s*(repeat-delay|repeat-rate)\\s+([0-9]+)")] | map({key: (.[0] | gsub("-"; "_")), value: .[1]}) | from_entries) as $rep
      | ["# Written by iNiR from your Niri config (inir compositor sync): the same keys and keyboard on Umbriel.",
         "# Edits here are lost on the next sync; your own changes go in 90-user-extra.toml.", "", "[keybinds]"]
        + $lines + (if ($gone | length) > 0 then ["", "# Keys you removed from iNiR'"'"'s Niri defaults."] + $gone else [] end)
        + ["", "[input.keyboard]"] + ($xkb | to_entries | map("\(.key) = \(.value | tq)"))
        + ($rep | to_entries | map("\(.key) = \(.value)"))
      | .[]' > "$out.tmp" || { rm -f "$out.tmp"; return 1; }
    mv -f "$out.tmp" "$out"
}

compositor_sync_hyprland_from_niri() {
    local dest="${1:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}"
    local lib; lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local repo="${lib%/scripts/lib}" niri_dir="${XDG_CONFIG_HOME:-$HOME/.config}/niri"
    # Current CLI owns translation; bootstrap and older pins use the
    # matching compatibility adapter below.
    if [[ -z "${INIR_COMPOSITOR_SYNC_LEGACY:-}" ]]; then
        INIR_RUNTIME_DIR="$repo" "$repo/scripts/inir" __compositor-sync hyprland "$repo" "$dest"
        return $?
    fi
    local binds out="$dest/config.d/60-from-niri.lua" input_file
    [[ -d "$dest/config.d" && -d "$niri_dir" ]] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    binds="$("$lib/accel-run" niri-config get-binds 2>/dev/null)" || return 1
    input_file="$niri_dir/config.d/10-input-and-cursor.kdl"; [[ -f "$input_file" ]] || input_file="$niri_dir/config.kdl"
    jq -nr --argjson user "$binds" \
        --rawfile niriDef "$repo/defaults/niri/config.d/70-binds.kdl" \
        --rawfile input "$(readlink -f "$input_file" 2>/dev/null || echo /dev/null)" '
      def words: [scan("\"((?:[^\"\\\\]|\\\\.)*)\"") | .[0]];
      def norm: gsub("\\s+"; " ") | sub("^ "; "") | sub(" ?;?$"; "");
      def shq: if test("^[A-Za-z0-9_./:@%+=,-]+$") then . else "\u0027" + gsub("\u0027"; "\u0027\\\\\u0027\u0027") + "\u0027" end;
      def lq: "\"" + (gsub("\\\\"; "\\\\\\\\") | gsub("\""; "\\\"")) + "\"";
      def hkey: split("+") | map(
          {Mod: "SUPER", Super: "SUPER", Win: "SUPER", Shift: "SHIFT", Ctrl: "CTRL", Control: "CTRL", Alt: "ALT",
           WheelScrollDown: "mouse_down", WheelScrollUp: "mouse_up", WheelScrollLeft: "mouse_left", WheelScrollRight: "mouse_right"}[.] // .)
        | join(" + ");
      ($niriDef | split("\n") | map(select(test("^\\s*//") | not)
        | capture("^\\s*(?<k>[A-Za-z0-9_+]+)[^{]*\\{\\s*(?<a>[^}]*?)\\s*\\}") // empty
        | {key: .k, value: (.a | norm)}) | from_entries) as $nd
      | ($user.binds | map(select(.commented | not))) as $ub
      | ($ub | map(.key_combo)) as $have
      | [ $ub[] | (.action | norm) as $a
          | select(($a | startswith("spawn")) and $a != $nd[.key_combo])
          | (if ($a | startswith("spawn-sh ")) then ($a | words | .[0]) else ($a | words | map(shq) | join(" ")) end) as $cmd
          | (.key_combo | hkey) as $k
          | "pcall(hl.unbind, \($k | lq))",
            "hl.bind(\($k | lq), hl.dsp.exec_cmd(\($cmd | lq)), { description = \("\(.category // "Other"): \(if (.description // "") == "" then $cmd else .description end)" | lq)"
              + (if (.options | test("allow-when-locked=true")) then ", locked = true" else "" end) + " })" ] as $lines
      | [ $nd | keys[] | select(($have | index(.)) == null) | "pcall(hl.unbind, \(hkey | lq))" ] as $gone
      | ($input | [scan("(?m)^\\s*(layout|variant|options)\\s+\"([^\"]*)\"")] | map({key: ("kb_" + .[0]), value: (.[1] | lq)}) | from_entries) as $xkb
      | ($input | [scan("(?m)^\\s*(repeat-delay|repeat-rate)\\s+([0-9]+)")] | map({key: (.[0] | gsub("-"; "_")), value: .[1]}) | from_entries) as $rep
      | (if ($input | test("(?m)^\\s*numlock\\s*$")) then "true" else "false" end) as $numlock
      | ["-- Written by iNiR from your Niri config (inir compositor sync): your keyboard and the keys you added there.",
         "-- Edits here are lost on the next sync; your own changes go in 90-user-extra.lua.", "",
         "hl.config({ input = { " + (($xkb + $rep + {numlock_by_default: $numlock}) | to_entries | map("\(.key) = \(.value)") | join(", ")) + " } })"]
        + (if ($lines | length) > 0 then ["", "-- Keys you added or changed in Niri."] + $lines else [] end)
        + (if ($gone | length) > 0 then ["", "-- Keys you removed from iNiR'"'"'s Niri defaults."] + $gone else [] end)
      | .[]' > "$out.tmp" || { rm -f "$out.tmp"; return 1; }
    if cmp -s "$out.tmp" "$out"; then rm -f "$out.tmp"; else mv -f "$out.tmp" "$out"; fi
}
