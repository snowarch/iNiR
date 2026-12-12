# shellcheck shell=bash
# The inir binary does setup's work; these files ask, show and order it. Setup may run before that binary is here (a
# first install) or under the one of the version before (an update), so it looks for one that knows this tree, and
# setup fetches the pinned one for itself when there is none (inir_setup_cli, cli-binary.sh).

# inir_native_find CAPABILITY [PROTOCOL]: the first binary here that has it.
inir_native_find() {
    local candidate
    for candidate in "${INIR_CLI:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir" \
                     /usr/local/lib/inir/inir /usr/lib/inir/inir "${INIR_SETUP_CLI:-}"; do
        [[ -n "$candidate" && -f "$candidate" && -x "$candidate" ]] || continue
        [[ "$("$candidate" cli "$1" --probe </dev/null 2>/dev/null)" == "$1-${2:-v1}" ]] || continue
        printf '%s\n' "$candidate"
        return 0
    done
    return 1
}

# inir_native_cli CAPABILITY ARGS: its output and its exit status are the binary's; 127 is only "no binary has it".
inir_native_cli() {
    local cli status=0
    cli="$(inir_native_find "$1")" || {
        printf 'iNiR: no inir binary here does %s; run ./setup doctor once online\n' "$1" >&2
        return 127
    }
    "$cli" cli "$@" || status=$?
    [[ "$status" != 127 ]] || status=126
    return "$status"
}

# inir_cli_run WORDS: a whole command of the same binary.
inir_cli_run() {
    local cli
    cli="$(inir_native_find setup-stages)" || return 127
    "$cli" "$@"
}

# Classify into existing setup arrays without hiding query errors in a process
# substitution. Installed packages can be retained for callers using --needed.
inir_native_packages() {
    local distro="$1" keep_installed="$2" result state pkg
    local -n _native_available_ref="$3" _native_missing_ref="$4"
    shift 4
    result="$(inir_native_cli dependency-provider classify "$distro" "$@")" || return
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
