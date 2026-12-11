# shellcheck shell=bash
# The base carries no family: every plugin comes from inir-hub through the inir binary (`inir hub`). Install and
# update bring the ones this person has, fetched before anything is synced (a miss stops with the old runtime
# untouched) and installed right after the sync, before the shell restarts.

_hub() {
    local cli="${INIR_CLI:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir}"
    [[ -x "$cli" ]] || return 127
    INIR_HUB_FROM_SHELL=1 INIR_HUB_CANDIDATE_BASE=1 INIR_REPO_ROOT="${REPO_ROOT:-}" "$cli" hub "$@"
}

_hub_native() {
    declare -F inir_native_cli >/dev/null || return 127
    INIR_HUB_FROM_SHELL=1 INIR_HUB_CANDIDATE_BASE=1 INIR_REPO_ROOT="${REPO_ROOT:-}" \
        inir_native_cli hub-plugins "$@"
}

# Why a hub call failed, in the inir command's own words, on stderr: "tries again once online" alone left a tester
# with a working connection and nothing to go on (11-03).
_hub_why() {
    local errors="$1" json="${2:-}" why
    why="$(jq -r '[.sources[]? | .error // empty | select(. != "")] | join("; ")' <<<"$json" 2>/dev/null)"
    [[ -n "$why" ]] || why="$(head -c 600 "$errors" 2>/dev/null)"
    [[ -n "$why" ]] || why="the hub catalogue came back empty"
    printf '  %s\n' "$why" >&2
}

# _hub_worn RUNTIME: the plugin ids the person's config wears. A family names in its plugin.json `wears` the config
# keys whose value is a plugin of the hub (iRiS: the Design it wears); the base reads them and never names one.
_hub_worn() {
    local runtime="$1" config="" candidate key
    for candidate in "${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json" "${XDG_CONFIG_HOME:-$HOME/.config}/inir/config.json"; do
        [[ -f "$candidate" ]] && { config="$candidate"; break; }
    done
    [[ -n "$config" ]] || return 0
    jq -r '.wears[]? | strings' "$runtime"/modules/*/plugin.json 2>/dev/null | sort -u | while read -r key; do
        jq -r --arg key "$key" 'getpath($key | split(".")) // empty | strings' "$config" 2>/dev/null
    done
}

# hub_plugins_needed RUNTIME TREE: one id per line, fails when the catalogue can't be read.
# Needed: every family the hub lists (each machine carries all three), what the hub installed, what the old runtime
# still holds as a real folder at a plugin's path (a v2.33 install carried its families in its own tree) and what the
# config wears (a Design picked before it came from the hub). Nothing else: a component or Design comes only when the
# person installs it.
hub_plugins_needed() {
    local catalogue runtime="$1" tree="$2" id provides installed kind errors worn rc=0 blocked
    if _hub_native needed "$runtime" "$tree"; then return 0; else rc=$?; fi
    [[ "$rc" == 127 ]] || return "$rc"
    rc=0
    if [[ ! -x "${INIR_CLI:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir}" ]]; then
        printf '  %s\n' "the inir command is not installed, and the hub lives in it" >&2
        return 1
    fi
    errors="$(mktemp)" || return 1
    catalogue="$(_hub status --max-age 0 --json 2>"$errors")" || rc=$?
    if ((rc != 0)) || ! jq -e '(.items // []) | length > 0' >/dev/null 2>&1 <<<"$catalogue"; then
        _hub_why "$errors" "$catalogue"
        rm -f "$errors"
        return 1
    fi
    rm -f "$errors"
    worn=" $(_hub_worn "$runtime" | tr '\n' ' ') "
    # A required family, component or selected Design cannot be safely replaced from a stale
    # source or an orphan. Preserve the runtime and its config instead of guessing a substitute.
    if jq -e '.sources[]? | select(.source == "https://inir.space/hub/index.json" and (.error // "") != "")' >/dev/null <<<"$catalogue"; then
        printf '  The official Hub catalogue is unavailable; keeping the current runtime.\n' >&2
        return 1
    fi
    blocked="$(jq -r --arg worn "$worn" '
        def reason:
            if .orphan == true then
                "installed source no longer lists this item"
            elif .sourceOffline == true then
                "source could not be refreshed"
            else
                "permission review required (" + (.reachReview.reason // "unknown") + ")"
            end;
        [.items[]? | select((.provides // "") != "" and
            ((.installed // "") != "" or .kind == "family" or (.id as $id | $worn | contains(" " + $id + " "))) and
            (.orphan == true or .sourceOffline == true or (.reachReview != null and (.kind != "component" or (.installed // "") == ""))))
            | "  \(.id): \(reason) [\(.source // "unknown source")]"] | join("\n")
    ' <<<"$catalogue")" || return 1
    if [[ -n "$blocked" ]]; then
        printf '  Hub items require review or a reachable source before updating:\n%s\n' "$blocked" >&2
        return 1
    fi
    # a unit separator, not a tab: bash folds empty tab-separated fields away
    while IFS=$'\x1f' read -r id provides installed kind; do
        [[ -n "$provides" && ! -e "$tree/$provides" ]] || continue
        if [[ "$installed" == yes || ( -d "$runtime/$provides" && ! -L "$runtime/$provides" ) \
            || "$worn" == *" $id "* || "$kind" == family ]]; then
            printf '%s\n' "$id"
        fi
    # `installed` is the installed version, "" when it is not: jq takes "" as true, so test it for a value (a bare
    # `if .installed` put every component and Design of the hub on every machine that updated).
    done < <(jq -r '.items[] | [.id, (.provides // ""), (if (.installed // "") != "" then "yes" else "" end), (.kind // "")] | map(tostring) | join("\u001f")' <<<"$catalogue")
}

# Carry the exact checked candidate set across the base sync. An older CLI that cannot
# provide a preparation token must fail before the sync, not silently bypass the gate.
hub_fetch_plugins() {
    local version="$1" reply rc; shift
    HUB_PREPARED_TOKEN="" HUB_PREPARED_REGISTRY="" HUB_INSTALLED_REGISTRY=""
    (($#)) || return 0
    if reply="$(_hub_native fetch "$version" "$@")"; then
        IFS=$'\t' read -r HUB_PREPARED_TOKEN HUB_PREPARED_REGISTRY <<<"$reply"
        [[ "$HUB_PREPARED_TOKEN" =~ ^[a-f0-9]{64}$ && "$HUB_PREPARED_REGISTRY" =~ ^(absent|[a-f0-9]{64})$ ]] || return 1
        HUB_INSTALLED_REGISTRY="$HUB_PREPARED_REGISTRY"
        return 0
    else rc=$?; fi
    [[ "$rc" == 127 ]] || return "$rc"
    reply="$(_hub fetch "$@" --for "$version" --preserve-held --json)" || return 1
    HUB_PREPARED_TOKEN="$(jq -er 'select(.ok == true) | .prepared | strings | select(test("^[a-f0-9]{64}$"))' <<<"$reply")" || {
        printf '  The installed inir command cannot prepare an exact Hub update; update the CLI first.\n' >&2
        return 1
    }
    HUB_PREPARED_REGISTRY="$(jq -er '.registry | strings | select(. == "absent" or test("^[a-f0-9]{64}$"))' <<<"$reply")" || return 1
    HUB_INSTALLED_REGISTRY="$HUB_PREPARED_REGISTRY"
}

# Install exactly the prepared packages; the CLI refuses changed metadata or cache bytes.
hub_install_plugins() {
    (($#)) || return 0
    [[ "${HUB_PREPARED_TOKEN:-}" =~ ^[a-f0-9]{64}$ ]] || return 1
    local reply rc
    if reply="$(_hub_native install "$HUB_PREPARED_TOKEN" "$HUB_PREPARED_REGISTRY" "$@")"; then
        [[ "$reply" =~ ^(absent|[a-f0-9]{64})$ ]] || return 1
        HUB_INSTALLED_REGISTRY="$reply"
        return 0
    else rc=$?; fi
    [[ "$rc" == 127 ]] || return "$rc"
    reply="$(_hub install "$@" --prepared "$HUB_PREPARED_TOKEN" --preserve-held --expect "$HUB_PREPARED_REGISTRY" --json)" || return 1
    HUB_INSTALLED_REGISTRY="$(jq -er 'select(.ok == true) | .registry | strings | select(. == "absent" or test("^[a-f0-9]{64}$"))' <<<"$reply")" || return 1
}
