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
