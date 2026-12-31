# shellcheck shell=bash
# What iNiR runs prebuilt: qs-rs with its own Qt (runtime/) and inir-accel (accel/), under
# ${XDG_DATA_HOME:-~/.local/share}/inir. sdata/prebuilt.json pins each part (version, file, sha256); where the file
# lives comes from inir.space/releases/manifest.json, so hosting can move without touching installs, and the sha256
# only ever from the pin. Fetched before anything is synced (a miss stops with nothing changed), switched on after.
# A pin without a sha256 is not released yet: update and install refuse it (prebuilt_unpinned). INIR_PREBUILT_FROM=<dir or URL> serves the files
# instead (VMs, a mirror); INIR_PREBUILT=0 skips it all. A part is built for its "arch" (x86_64 when it names none):
# aarch64 takes only inir-accel, so the shell keeps Quickshell there.
# An add-on ("with": the part it unpacks over, e.g. Qt WebEngine over qs-rs) has that part's version, so it lands in
# the folder it was built for; it comes only while its "when" config key is true or INIR_PREBUILT_WANT names it.
# A package that builds the parts for its system (Nix: patched for the store) names them in INIR_PREBUILT_STORE, laid
# out as <dest>/<version>/ with the same .sha256 marks: each version folder here is then a link to it, never a download.

# the base's pins; a local INIR_PREBUILT_FROM (VMs, before the releases) may carry its own beside the files
_prebuilt_pins() {
    local from="${INIR_PREBUILT_FROM:-}"
    from="${from#file://}"
    if [[ -n "${INIR_PREBUILT_FROM:-}" && -f "$from/prebuilt.json" ]]; then
        printf '%s' "$from/prebuilt.json"
    else
        printf '%s' "${REPO_ROOT}/sdata/prebuilt.json"
    fi
}
_prebuilt_home() { printf '%s' "${XDG_DATA_HOME:-$HOME/.local/share}/inir"; }
# the inir-accel the shell runs (scripts/lib/accel.sh: the same path, INIR_ACCEL first)
prebuilt_accel_bin() { printf '%s' "${INIR_ACCEL:-$(_prebuilt_home)/accel/current/inir-accel}"; }

# prebuilt_parts: one "part dest version file sha256 repo with" line (tab separated) per part this machine takes
prebuilt_parts() {
    [[ "${INIR_PREBUILT:-1}" == 1 && -f "$(_prebuilt_pins)" ]] || return 0
    # the config is read as a file: one passed as an argument fails past 128 KB (Linux's limit) and nothing is fetched
    local config="${DOTS_CORE_CONFDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/inir}/config.json"
    jq -e . "$config" >/dev/null 2>&1 || config=/dev/null
    jq -r --arg arch "$(uname -m)" --arg want " ${INIR_PREBUILT_WANT:-} " --slurpfile config "$config" '
        ($config[0] // {}) as $cfg
        | .parts as $all | .parts | to_entries[] | select(.value.sha256 != "" and (.value.arch // "x86_64") == $arch)
        | . as $p
        | select(($p.value.with // "") == "" or ($want | contains(" " + $p.key + " "))
            or (try ($cfg | getpath($p.value.when | split("."))) catch false) == true)
        | [.key, .value.dest, (if (.value.with // "") == "" then .value.version else $all[.value.with].version end),
            .value.file, .value.sha256, .value.repo, .value.with // ""] | @tsv' \
        "$(_prebuilt_pins)"
}

# prebuilt_unpinned: what this machine needs that has no sha256 yet. The base has no helpers of its own any more, so a
# base published like that stops the update before it touches anything; it never goes on without them.
prebuilt_unpinned() {
    [[ "${INIR_PREBUILT:-1}" == 1 && -f "$(_prebuilt_pins)" ]] || return 0
    jq -r --arg arch "$(uname -m)" '.parts | to_entries[] | .key as $k | .value
        | select(.sha256 == "" and (.with // "") == "" and (.arch // "x86_64") == $arch) | $k' "$(_prebuilt_pins)"
}

# prebuilt_behind: one "part have want" line per part this machine takes that is not running its pin: its current
# link on another version (an older release, a dev build) or its folder not the pinned sha256. `inir version` reads
# the same links, so what it calls behind is what `inir update` brings, even with the base already up to date.
prebuilt_behind() {
    inir_native_cli runtime-bundle behind "$(_prebuilt_pins)"
}

# The marker attests the downloaded archive, not the continued presence of its files.
_prebuilt_addon_files() {
    local part="$1" dir="$2"
    case "$part" in
        qs-rs-webengine)
            [[ -s "$dir/qml/QtWebEngine/qmldir" && -s "$dir/qml/QtWebChannel/qmldir" &&
               -s "$dir/lib/libQt6WebEngineCore.so.6" && -x "$dir/libexec/QtWebEngineProcess" &&
               -s "$dir/libexec/qt.conf" && -s "$dir/resources/qtwebengine_resources.pak" ]]
            ;;
        *) return 0 ;;
    esac
}
_prebuilt_addon_ready() {
    [[ "$(cat "$2/.$1.sha256" 2>/dev/null)" == "$3" ]] && _prebuilt_addon_files "$1" "$2"
}

_prebuilt_manifest=""
prebuilt_fetch() {
    inir_native_cli runtime-bundle fetch "$(_prebuilt_pins)"
}

# An interactive add-on install is not an update. Only unpack the requested
# add-on onto the exact installed, active parent generation; never fetch or
# replace its parent or unrelated binaries. Package/store builds are read-only.
prebuilt_fetch_addon() {
    inir_native_cli runtime-addon install "$(_prebuilt_pins)" "$1"
}

# Older CLI and bootstrap Doctor use this compatibility action. Never fetch
# the parent runtime or another ordinary binary when repairing an add-on.
prebuilt_repair_addons() {
    local home part dest ver file sha repo with
    home="$(_prebuilt_home)"
    while IFS=$'\t' read -r part dest ver file sha repo with; do
        [[ -n "$with" && -f "$home/$dest/$ver/.sha256" ]] || continue
        _prebuilt_addon_ready "$part" "$home/$dest/$ver" "$sha" && continue
        prebuilt_fetch_addon "$part" || return $?
    done < <(prebuilt_parts)
    return 0
}

# prebuilt_activate: each part's `current` link on its pinned version, accel's hooks, and of the older versions
# only the one current pointed at before (what a rollback goes back to)
prebuilt_activate() {
    inir_native_cli runtime-bundle activate "$(_prebuilt_pins)" || return
    [[ "${INIR_PREBUILT:-1}" == 1 ]] || return 0
    prebuilt_accel_hooks && prebuilt_files_hooks
}

_PREBUILT_GO=(inir-washi inir-opencode-themegen inir-vscode-themegen inir-zed-themegen)

# prebuilt_accel_hooks: the helpers v2.33 compiled from Go in user/generated/bin run on inir-accel, which proved them
# byte for byte (a compiled one kept as *.go.bak). Without accel/current it puts the originals back.
prebuilt_accel_hooks() {
    inir_native_cli integration accel-hooks
}

# prebuilt_files_hooks: links ~/.local/bin/inir-files and installs the .desktop entry without overriding a local
# developer checkout symlink or changing the person's default file manager (Settings -> Default file manager does that).
prebuilt_files_hooks() {
    local base bin link apps desktop dbus f
    base="$(_prebuilt_home)/files/current"
    bin="$base/bin/inir-files"
    link="$HOME/.local/bin/inir-files"
    apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    desktop="$apps/inir-files.desktop"
    dbus="${XDG_DATA_HOME:-$HOME/.local/share}/dbus-1/services"
    if [[ ! -x "$bin" ]]; then
        [[ -L "$link" && "$(readlink "$link")" == */files/current/bin/inir-files ]] && rm -f "$link"
        [[ -f "$desktop" ]] && rm -f "$desktop"
        # org.freedesktop.FileManager1.service is the name iNiR Files writes; the other one, releases up to 0.2.0.
        for f in "$dbus/org.freedesktop.FileManager1.service" "$dbus/inir-files.FileManager1.service"; do
            [[ -f "$f" ]] && grep -q '^Exec=.*inir-files' "$f" && rm -f "$f"
        done
        return 0
    fi
    mkdir -p "$HOME/.local/bin" "$apps"
    if [[ ! -e "$link" && ! -L "$link" ]] || [[ -L "$link" && "$(readlink "$link")" == */files/current/bin/inir-files ]]; then
        ln -sfn "$bin" "$link"
    fi
    [[ -f "$base/share/applications/inir-files.desktop" ]] &&
        install -Dm644 "$base/share/applications/inir-files.desktop" "$desktop"
    prebuilt_files_legacy_service
    return 0
}

# prebuilt_files_legacy_service: D-Bus looks a session service up by its file name, so the file releases up to 0.2.0
# wrote (inir-files.FileManager1.service) takes the bus name, org.freedesktop.FileManager1.service; a person's own
# file of that name stays
prebuilt_files_legacy_service() {
    local dbus legacy named
    dbus="${XDG_DATA_HOME:-$HOME/.local/share}/dbus-1/services"
    legacy="$dbus/inir-files.FileManager1.service"
    named="$dbus/org.freedesktop.FileManager1.service"
    [[ -f "$legacy" ]] && grep -q '^Exec=.*inir-files' "$legacy" || return 0
    if [[ -e "$named" ]]; then
        rm -f "$legacy"
    else
        mv -f "$legacy" "$named"
    fi
}

# prebuilt_try_quickshell: the shell back on Quickshell when qs-rs did not load (the launcher takes runtime/current
# first); the next update tries again. When Quickshell fails too, qs-rs was not the cause and keeps its link
prebuilt_try_quickshell() {
    local link have
    link="$(_prebuilt_home)/runtime/current"
    have="$(readlink "$link" 2>/dev/null)"
    rm -f "$link"
    restart_shell_and_verify 30 && return 0
    [[ -z "$have" ]] || ln -sfn "$have" "$link"
    return 1
}

# shell_qs_running: the binary of the inir shell running now (qs-rs or Quickshell), read from Quickshell's run dir as
# the launcher does (scripts/inir running_shell_qs); its pid lands in SHELL_QS_PID when called outside $(...).
shell_qs_running() {
    local run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell" link pid exe comm
    SHELL_QS_PID=""
    for link in "$run"/by-pid/*; do
        [[ -L "$link" ]] || continue
        pid="${link##*/}"
        [[ -e "$run/by-shell/inir/$(basename "$(readlink "$link")")" ]] || continue
        comm="$(cat "/proc/$pid/comm" 2>/dev/null)"
        [[ "$comm" == qs || "$comm" == inir-shell ]] || continue
        exe="$(readlink "/proc/$pid/exe" 2>/dev/null)" || continue
        exe="${exe% (deleted)}"
        [[ -x "$exe" ]] || continue
        SHELL_QS_PID="$pid"
        printf '%s\n' "$exe"
        return 0
    done
    return 1
}

# shell_qs: the runtime the shell runs on, else the one the launcher would start (scripts/inir find_qs): qs-rs from
# runtime/current before any Quickshell in PATH
shell_qs() {
    local own
    own="$(_prebuilt_home)/runtime/current/bin/qs"
    shell_qs_running && return 0
    if [[ -n "${INIR_QS_BIN:-}" && -x "$INIR_QS_BIN" ]]; then
        printf '%s\n' "$INIR_QS_BIN"
    elif [[ -x "$own" ]]; then
        printf '%s\n' "$own"
    else
        command -v qs 2>/dev/null || command -v quickshell 2>/dev/null
    fi
}

# shell_qs_name BIN: what it is, "qs-rs 0.1.1" or "Quickshell 0.2.1"
shell_qs_name() {
    local line
    line="$(timeout 10 env QT_QPA_PLATFORM=offscreen "$1" --version 2>/dev/null | head -1 | sed 's/\x1b\[[0-9;]*m//g')"
    if [[ "$line" =~ distributed\ by\ qs-rs\ ([0-9][^\ ,\)]*) ]]; then
        printf 'qs-rs %s\n' "${BASH_REMATCH[1]}"
    elif [[ -n "$line" ]]; then
        printf '%s\n' "${line%% (*}"
    else
        return 1
    fi
}

# shell_qs_own_qt BIN: the Qt a runtime carries (qt.conf beside it, as qs-rs ships), or nothing for one on the system's
shell_qs_own_qt() {
    local dir
    dir="$(dirname "$(readlink -f "$1" 2>/dev/null)")"
    [[ -f "$dir/qt.conf" ]] || return 1
    strings "$dir/../lib/libQt6Core.so.6" 2>/dev/null | grep -m1 -E '^6\.[0-9]+\.[0-9]+$' || echo "?"
}

# prebuilt_links / prebuilt_restore_links FILE: the current links, saved with a snapshot and put back with it
prebuilt_links() {
    inir_native_cli runtime-bundle links "$(_prebuilt_pins)"
}
# Validate every target before changing any link. Absolute development overrides
# are valid too; a missing pinned runtime must not silently erase current.
prebuilt_validate_links() {
    inir_native_cli runtime-bundle validate-links "$(_prebuilt_pins)" "$1"
}
prebuilt_restore_links() {
    inir_native_cli runtime-bundle restore-links "$(_prebuilt_pins)" "$1" && prebuilt_accel_hooks && prebuilt_files_hooks
}
