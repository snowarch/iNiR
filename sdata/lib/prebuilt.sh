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
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle behind "$(_prebuilt_pins)"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local home part dest ver file sha repo with have
    home="$(_prebuilt_home)"
    while IFS=$'\t' read -r part dest ver file sha repo with; do
        if [[ -n "$with" ]]; then
            [[ -f "$home/$dest/$ver/.sha256" ]] && ! _prebuilt_addon_ready "$part" "$home/$dest/$ver" "$sha" &&
                printf '%s\t%s\t%s\n' "$part" "missing" "$ver"
            continue
        fi
        have="$(readlink "$home/$dest/current" 2>/dev/null)"
        have="${have##*/}"
        [[ -z "${INIR_PREBUILT_STORE:-}" || "$(readlink "$home/$dest/$ver")" == "$INIR_PREBUILT_STORE/$dest/$ver" ]] || have="${have:-none} (another build)"
        [[ "$have" == "$ver" && "$(cat "$home/$dest/$ver/.sha256" 2>/dev/null)" == "$sha" ]] ||
            printf '%s\t%s\t%s\n' "$part" "${have:-none}" "$ver"
    done < <(prebuilt_parts)
    return 0
}

# prebuilt_pending_addons: the titles of the add-ons this machine takes whose part is there and they are not
prebuilt_pending_addons() {
    local home part dest ver file sha repo with
    home="$(_prebuilt_home)"
    while IFS=$'\t' read -r part dest ver file sha repo with; do
        [[ -n "$with" && -f "$home/$dest/$ver/.sha256" ]] || continue
        _prebuilt_addon_ready "$part" "$home/$dest/$ver" "$sha" && continue
        jq -r --arg p "$part" '.parts[$p].title // $p' "$(_prebuilt_pins)"
    done < <(prebuilt_parts)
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

# _prebuilt_unpack TARBALL DIR SHA PART WITH: a part into DIR whole, beside the old one until it is complete; an add-on
# over its part's DIR. The sha256 is written last, so a half-done unpack is fetched again.
_prebuilt_unpack() {
    local tarball=$1 dir=$2 sha=$3 part=$4 with=$5 x
    if [[ -n "$with" ]]; then
        x="${tarball%/*}/x"
        mkdir -p "$x" && tar -xzf "$tarball" -C "$x" --strip-components=1 --no-same-owner \
            && _prebuilt_addon_files "$part" "$x" \
            && cp -a "$x/." "$dir/" && _prebuilt_addon_files "$part" "$dir" && printf '%s\n' "$sha" >"$dir/.$part.sha256"
        return
    fi
    rm -rf "$dir.new" && mkdir -p "$dir.new" \
        && tar -xzf "$tarball" -C "$dir.new" --strip-components=1 --no-same-owner \
        && printf '%s\n' "$sha" >"$dir.new/.sha256" \
        && rm -rf "$dir" && mv "$dir.new" "$dir"
}

_prebuilt_manifest=""
# _prebuilt_url PART VERSION FILE REPO
_prebuilt_url() {
    local from="${INIR_PREBUILT_FROM:-}" template
    if [[ -n "$from" ]]; then
        [[ "$from" == /* ]] && from="file://$from"
        printf '%s/%s' "${from%/}" "$3"
        return
    fi
    [[ -n "$_prebuilt_manifest" ]] \
        || _prebuilt_manifest="$(curl -fsSL --retry 2 --max-time 20 "$(jq -r .manifest "$(_prebuilt_pins)")" 2>/dev/null)" \
        || _prebuilt_manifest="{}"
    template="$(jq -r --arg p "$1" '.parts[$p] // empty' <<<"$_prebuilt_manifest" 2>/dev/null)"
    [[ -n "$template" ]] || template="$(jq -r .fallback "$(_prebuilt_pins)")"
    template="${template//\{repo\}/$4}"
    template="${template//\{version\}/$2}"
    printf '%s' "${template//\{file\}/$3}"
}

# prebuilt_fetch: every pinned part unpacked at <dest>/<version>, its sha256 checked; fails on the first miss
# _prebuilt_link_store PART DEST VERSION SHA256 WITH: the package's build of a part, linked where setup would unpack it
_prebuilt_link_store() {
    local part="$1" dest="$2" ver="$3" sha="$4" with="$5" src dir
    src="$INIR_PREBUILT_STORE/$dest/$ver"
    dir="$(_prebuilt_home)/$dest/$ver"
    if [[ -n "$with" ]]; then
        _prebuilt_addon_ready "$part" "$src" "$sha" ||
            printf '%s is not in this package; the iNiR package option for it adds it\n' \
                "$(jq -r --arg p "$part" '.parts[$p].title // $p' "$(_prebuilt_pins)")" >&2
        return 0
    fi
    if [[ "$(cat "$src/.sha256" 2>/dev/null)" != "$sha" ]]; then
        printf '%s %s: the package carries no build of it (%s)\n' "$part" "$ver" "$src" >&2
        return 1
    fi
    [[ "$(readlink "$dir")" == "$src" ]] && return 0
    mkdir -p "${dir%/*}" && rm -rf "$dir" && ln -s "$src" "$dir"
}
# Old published CLIs may use the compatibility implementation only when no
# native transaction is awaiting recovery. Never let legacy cleanup erase it.
_prebuilt_legacy_ready() {
    local home journal
    home="$(_prebuilt_home)"
    for journal in "$home/.prebuilt.pending.json" "$home"/{runtime,accel,files}/.inir-stage-*.json; do
        if [[ -e "$journal" || -L "$journal" ]]; then
            printf 'A compatible CLI is required to recover %s\n' "$journal" >&2
            return 1
        fi
    done
}
prebuilt_fetch() {
    if [[ $# == 0 ]] && declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle fetch "$(_prebuilt_pins)"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local home part dest ver file sha repo with dir mark tmp url
    local only="${1:-}" expected_parent="${2:-}" expected_version="${3:-}" expected_sha="${4:-}" found=false
    home="$(_prebuilt_home)"
    while IFS=$'\t' read -r part dest ver file sha repo with; do
        [[ -z "$only" || "$part" == "$only" ]] || continue
        found=true
        dir="$home/$dest/$ver"
        if [[ -n "$only" ]]; then
            [[ -n "$with" && "$ver" == "$expected_version" && "$sha" == "$expected_sha" && ! -L "$dir" && "$(cat "$dir/.sha256" 2>/dev/null)" == "$expected_parent" && "$(readlink "$home/$dest/current" 2>/dev/null)" == "$ver" ]] || return 1
        fi
        mark="$dir/.sha256"
        if [[ -n "$with" ]]; then
            # over its part's folder, so that part comes first (the pins list it first)
            [[ -f "$dir/.sha256" ]] || continue
            mark="$dir/.$part.sha256"
        fi
        if [[ -n "${INIR_PREBUILT_STORE:-}" ]]; then
            _prebuilt_link_store "$part" "$dest" "$ver" "$sha" "$with" || return 1
            continue
        fi
        if [[ -n "$with" ]]; then
            _prebuilt_addon_ready "$part" "$dir" "$sha" && continue
        else
            [[ "$(cat "$mark" 2>/dev/null)" == "$sha" ]] && continue
        fi
        url="$(_prebuilt_url "$part" "$ver" "$file" "$repo")"
        tmp="$(mktemp -d)" || return 1
        if ! curl -fsSL --retry 2 --max-time 900 -o "$tmp/$file" "$url" \
            || [[ "$(sha256sum "$tmp/$file" | cut -d' ' -f1)" != "$sha" ]]; then
            rm -rf "$tmp"
            printf '%s %s: could not get or verify %s\n' "$part" "$ver" "$url" >&2
            [[ -z "$only" ]] && return 1
            return 25
        fi
        if { [[ -z "$only" ]] || [[ ! -L "$dir" && "$(cat "$dir/.sha256" 2>/dev/null)" == "$expected_parent" && "$(readlink "$home/$dest/current" 2>/dev/null)" == "$ver" ]]; } \
            && _prebuilt_unpack "$tmp/$file" "$dir" "$sha" "$part" "$with"; then
            rm -rf "$tmp"
        else
            rm -rf "$tmp"
            [[ -n "$with" ]] || rm -rf "$dir.new"
            printf '%s %s: runtime changed or unpack failed\n' "$part" "$ver" >&2
            return 1
        fi
    done < <(prebuilt_parts)
    [[ -z "$only" || "$found" == true ]]
}

# An interactive add-on install is not an update. Only unpack the requested
# add-on onto the exact installed, active parent generation; never fetch or
# replace its parent or unrelated binaries. Package/store builds are read-only.
prebuilt_fetch_addon() {
    local part="$1" pins parent dest ver sha parent_sha current dir
    pins="$(_prebuilt_pins)"
    if [[ -f "${BASH_SOURCE[0]%/*}/cli-binary.sh" ]]; then
        source "${BASH_SOURCE[0]%/*}/cli-binary.sh"
        local native_status
        if inir_native_runtime_addon "$pins" "$part"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    [[ "${INIR_PREBUILT:-1}" == 1 && -f "$pins" ]] || return 1
    parent="$(jq -er --arg p "$part" '.parts[$p].with | select(type == "string" and length > 0)' "$pins")" || return 1
    dest="$(jq -er --arg p "$part" '.parts[$p].dest | select(. == "runtime")' "$pins")" || return 1
    ver="$(jq -er --arg p "$parent" --arg d "$dest" '.parts[$p] | select(.dest == $d) | .version | select(type == "string" and test("^[A-Za-z0-9._-]+$"))' "$pins")" || return 1
    [[ "$ver" != . && "$ver" != .. ]] || return 1
    sha="$(jq -er --arg p "$part" --arg arch "$(uname -m)" '.parts[$p] | select((.arch // "x86_64") == $arch) | .sha256 | select(test("^[0-9a-f]{64}$"))' "$pins")" || return 1
    parent_sha="$(jq -er --arg p "$parent" '.parts[$p].sha256 | select(test("^[0-9a-f]{64}$"))' "$pins")" || return 1
    dir="$(_prebuilt_home)/$dest/$ver"
    current="$(_prebuilt_home)/$dest/current"
    if [[ ! -L "$current" ]]; then
        printf 'The shell uses system Qt; install the Qt WebEngine package from your distribution and restart iNiR\n' >&2
        return 1
    fi
    if [[ "$(readlink "$current" 2>/dev/null)" != "$ver" || "$(cat "$dir/.sha256" 2>/dev/null)" != "$parent_sha" || ! -x "$dir/bin/qs" ]]; then
        printf 'The add-on requires the exact installed runtime %s; run inir update or restore the matching runtime first\n' "$ver" >&2
        return 1
    fi
    if _prebuilt_addon_ready "$part" "$dir" "$sha"; then
        return 0
    fi
    if [[ -L "$dir" || -n "${INIR_PREBUILT_STORE:-}" ]]; then
        printf 'The add-on must be provided by the runtime package; not modifying its files\n' >&2
        return 1
    fi
    INIR_PREBUILT_WANT="$part" prebuilt_fetch "$part" "$parent_sha" "$ver" "$sha" || return $?
    [[ "$(readlink "$current" 2>/dev/null)" == "$ver" && "$(cat "$dir/.sha256" 2>/dev/null)" == "$parent_sha" && -x "$dir/bin/qs" ]] && _prebuilt_addon_ready "$part" "$dir" "$sha"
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

# A retained rollback snapshot owns its runtime generation. Never prune it
# merely because two newer generations were activated since the snapshot.
prebuilt_snapshot_uses() {
    local dest="$1" version="$2" file part target home
    home="$(_prebuilt_home)"
    for file in "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/snapshots/*/prebuilt-links; do
        [[ -f "$file" && -f "${file%/*}/snapshot.json" ]] || continue
        while read -r part target; do
            [[ "$part" == "$dest" ]] || continue
            [[ "$target" == "$version" || "$target" == "$home/$dest/$version" ]] && return 0
        done < "$file"
    done
    return 1
}

# prebuilt_activate: each part's `current` link on its pinned version, accel's hooks, and of the older versions
# only the one current pointed at before (what a rollback goes back to)
prebuilt_activate() {
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle activate "$(_prebuilt_pins)"; then
            if [[ "${INIR_PREBUILT:-1}" == 1 ]]; then prebuilt_accel_hooks && prebuilt_files_hooks; fi
            return $?
        else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local home part dest ver file sha repo with prev old
    home="$(_prebuilt_home)"
    while IFS=$'\t' read -r part dest ver file sha repo with; do
        [[ -z "$with" && -f "$home/$dest/$ver/.sha256" ]] || continue
        prev="$(readlink "$home/$dest/current" 2>/dev/null)"
        ln -sfn "$ver" "$home/$dest/current" || return 1
        for old in "$home/$dest"/*/; do
            old="${old%/}"
            old="${old##*/}"
            [[ "$old" == "$ver" || "$old" == "$prev" || "$old" == current ]] && continue
            prebuilt_snapshot_uses "$dest" "$old" && continue
            rm -rf "${home:?}/$dest/$old"
        done
        [[ "$dest" == accel ]] && prebuilt_accel_hooks
        [[ "$dest" == files ]] && prebuilt_files_hooks
    done < <(prebuilt_parts)
    return 0
}

_PREBUILT_GO=(inir-washi inir-opencode-themegen inir-vscode-themegen inir-zed-themegen)

# prebuilt_accel_hooks: the helpers v2.33 compiled from Go in user/generated/bin run on inir-accel, which proved them
# byte for byte (a compiled one kept as *.go.bak). Without accel/current it puts the originals back.
prebuilt_accel_hooks() {
    if [[ -f "${BASH_SOURCE[0]%/*}/cli-binary.sh" ]]; then
        source "${BASH_SOURCE[0]%/*}/cli-binary.sh"
        local native_status
        if inir_native_integration accel-hooks; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    local bin gen go
    bin="$(_prebuilt_home)/accel/current/inir-accel"
    gen="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/bin"
    if [[ ! -x "$bin" ]]; then
        for go in "${_PREBUILT_GO[@]}"; do
            [[ -L "$gen/$go" && "$(readlink "$gen/$go")" == */accel/current/inir-accel ]] || continue
            rm -f "$gen/$go"
            [[ -f "$gen/$go.go.bak" ]] && mv -f "$gen/$go.go.bak" "$gen/$go"
        done
        return 0
    fi
    mkdir -p "$gen"
    for go in "${_PREBUILT_GO[@]}"; do
        [[ -f "$gen/$go" && ! -L "$gen/$go" ]] && mv -f "$gen/$go" "$gen/$go.go.bak"
        ln -sfn "$bin" "$gen/$go"
    done
    return 0
}

# prebuilt_accel_hooks_ok: the hooks match what is installed (doctor step 13): pointed at accel/current while it is
# there, none left pointing at it once it went
prebuilt_accel_hooks_ok() {
    local bin state go
    bin="$(_prebuilt_home)/accel/current/inir-accel"
    state="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
    if [[ -x "$bin" ]]; then
        for go in "${_PREBUILT_GO[@]}"; do
            [[ "$(readlink "$state/user/generated/bin/$go")" == "$bin" ]] || return 1
        done
        return 0
    fi
    for go in "${_PREBUILT_GO[@]/#/user/generated/bin/}"; do
        [[ "$(readlink "$state/$go")" != */accel/current/inir-accel ]] || return 1
    done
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

# prebuilt_runtime_off: the shell back on Quickshell when qs-rs did not load (the launcher takes runtime/current
# first); the next update tries again
prebuilt_runtime_off() { rm -f "$(_prebuilt_home)/runtime/current"; }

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
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle links "$(_prebuilt_pins)"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local dest destinations
    destinations="$(jq -er '[.parts[].dest] | unique[]' "$(_prebuilt_pins)")" || return 1
    while read -r dest; do
        [[ "$dest" =~ ^[a-zA-Z0-9_-]+$ ]] || return 1
        printf '%s %s\n' "$dest" "$(readlink "$(_prebuilt_home)/$dest/current" 2>/dev/null || true)"
    done <<< "$destinations"
}
# Validate every target before changing any link. Absolute development overrides
# are valid too; a missing pinned runtime must not silently erase current.
prebuilt_validate_links() {
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle validate-links "$(_prebuilt_pins)" "$1"; then return 0; else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local dest target home path
    home="$(_prebuilt_home)"
    [[ -f "$1" ]] || return 0
    while read -r dest target; do
        [[ "$dest" =~ ^[a-zA-Z0-9_-]+$ ]] || return 1
        [[ -n "$target" ]] || continue
        path="$home/$dest/$target"
        [[ "$target" != /* ]] || path="$target"
        if [[ ! -d "$path" ]]; then
            printf '  Missing snapshot runtime: %s\n' "$path" >&2
            return 1
        fi
    done < "$1"
}
prebuilt_restore_links() {
    if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
        local native_status
        if inir_native_cli runtime-bundle restore-links "$(_prebuilt_pins)" "$1"; then
            prebuilt_accel_hooks && prebuilt_files_hooks
            return $?
        else native_status=$?; fi
        [[ "$native_status" == 127 ]] || return "$native_status"
    fi
    _prebuilt_legacy_ready || return $?
    local dest target home
    home="$(_prebuilt_home)"
    [[ -f "$1" ]] || return 0
    prebuilt_validate_links "$1" || return 1
    while read -r dest target; do
        if [[ -n "$target" ]]; then
            ln -sfn "$target" "$home/$dest/current" || return 1
        else
            [[ ! -L "$home/$dest/current" ]] || rm -f "$home/$dest/current" || return 1
        fi
    done < "$1"
    prebuilt_accel_hooks
    prebuilt_files_hooks
}
