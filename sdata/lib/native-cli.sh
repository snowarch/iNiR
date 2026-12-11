# shellcheck shell=bash
# Capability absence alone selects compatibility code. Reserve 127 for that
# boundary: an operational exit 127 from a native owner becomes failure 126.
inir_native_cli() {
    local capability="$1" candidate status
    shift
    [[ -z "${INIR_NO_CLI:-}" && -z "${INIR_NATIVE_LEGACY:-}" ]] || return 127
    for candidate in "${INIR_CLI:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir" /usr/local/lib/inir/inir /usr/lib/inir/inir; do
        [[ -n "$candidate" && -f "$candidate" && -x "$candidate" ]] || continue
        if [[ "$("$candidate" cli "$capability" --probe </dev/null 2>/dev/null)" == "${capability}-v1" ]]; then
            if "$candidate" cli "$capability" "$@"; then return 0; else status=$?; fi
            [[ "$status" != 127 ]] || status=126
            return "$status"
        fi
    done
    return 127
}

inir_void_preflight() {
    local capability="$1" legacy="$2" rc=0
    inir_native_cli "$capability" || rc=$?
    if [[ "$rc" == 127 ]]; then
        bash "$legacy"
    else
        return "$rc"
    fi
}

inir_native_launch_environment() {
    local delta status record name index count
    local -a records=()
    [[ -z "${INIR_NO_CLI:-}" && -z "${INIR_NATIVE_LEGACY:-}" ]] || return 127
    delta="$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/inir-launch-env.XXXXXXXX")" || return 1
    if inir_native_cli launch-environment "$@" > "$delta"; then
        if ! mapfile -d '' -t records < "$delta"; then
            rm -f -- "$delta"
            return 1
        fi
    else
        status=$?
        rm -f -- "$delta"
        return "$status"
    fi
    rm -f -- "$delta" || return 1
    count=${#records[@]}
    if (( count == 0 )) || [[ -n "${records[count-1]}" ]]; then
        echo 'Invalid native launch environment' >&2
        return 1
    fi
    for ((index=0; index<count-1; index++)); do
        name=${records[index]%%=*}
        if [[ ! "$name" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
            echo 'Invalid native launch environment name' >&2
            return 1
        fi
    done
    for ((index=0; index<count-1; index++)); do
        record=${records[index]}
        if [[ "$record" == *=* ]]; then
            export "$record" || return 1
        else
            unset "$record" || return 1
        fi
    done
}

# Classify into existing setup arrays without hiding query errors in a process
# substitution. Installed packages can be retained for callers using --needed.
inir_native_packages() {
    local distro="$1" keep_installed="$2" result state pkg
    local -n _native_available_ref="$3" _native_missing_ref="$4"
    shift 4
    if result="$(inir_native_cli dependency-provider classify "$distro" "$@")"; then :; else return $?; fi
    while IFS=$'\t' read -r state pkg; do
        [[ -n "$state" ]] || continue
        case "$state" in
            installed) [[ "$keep_installed" != true ]] || _native_available_ref+=("$pkg") ;;
            available) _native_available_ref+=("$pkg") ;;
            missing) _native_missing_ref+=("$pkg") ;;
            *) printf 'Invalid native package classification\n' >&2; return 1 ;;
        esac
    done <<< "$result"
}
