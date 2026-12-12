# shellcheck shell=bash
# The base carries no family: every plugin comes from inir-hub through the inir binary (`inir hub`). Install and
# update bring the ones this person has, fetched before anything is synced (a miss stops with the old runtime
# untouched) and installed right after the sync, before the shell restarts.

_hub_native() {
    INIR_HUB_FROM_SHELL=1 INIR_HUB_CANDIDATE_BASE=1 INIR_REPO_ROOT="${REPO_ROOT:-}" \
        inir_native_cli hub-plugins "$@"
}

# hub_plugins_needed RUNTIME TREE: one id per line, fails when the catalogue can't be read.
# Needed: every family the hub lists (each machine carries all three), what the hub installed, what the old runtime
# still holds as a real folder at a plugin's path (a v2.33 install carried its families in its own tree) and what the
# config wears (a Design picked before it came from the hub). Nothing else: a component or Design comes only when the
# person installs it.
hub_plugins_needed() {
    _hub_native needed "$1" "$2"
}

# Carry the exact checked candidate set across the base sync. An older CLI that cannot
# provide a preparation token must fail before the sync, not silently bypass the gate.
hub_fetch_plugins() {
    local version="$1" reply; shift
    HUB_PREPARED_TOKEN="" HUB_PREPARED_REGISTRY="" HUB_INSTALLED_REGISTRY=""
    (($#)) || return 0
    reply="$(_hub_native fetch "$version" "$@")" || return
    IFS=$'\t' read -r HUB_PREPARED_TOKEN HUB_PREPARED_REGISTRY <<<"$reply"
    [[ "$HUB_PREPARED_TOKEN" =~ ^[a-f0-9]{64}$ && "$HUB_PREPARED_REGISTRY" =~ ^(absent|[a-f0-9]{64})$ ]] || return 1
    HUB_INSTALLED_REGISTRY="$HUB_PREPARED_REGISTRY"
}

# Install exactly the prepared packages; the CLI refuses changed metadata or cache bytes.
hub_install_plugins() {
    (($#)) || return 0
    [[ "${HUB_PREPARED_TOKEN:-}" =~ ^[a-f0-9]{64}$ ]] || return 1
    local reply
    reply="$(_hub_native install "$HUB_PREPARED_TOKEN" "$HUB_PREPARED_REGISTRY" "$@")" || return
    [[ "$reply" =~ ^(absent|[a-f0-9]{64})$ ]] || return 1
    HUB_INSTALLED_REGISTRY="$reply"
}
