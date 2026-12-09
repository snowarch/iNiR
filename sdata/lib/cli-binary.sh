# shellcheck shell=bash
# The inir binary (snowarch/inir-cli), required (docs/adr/0007): the shell runs it, scripts/inir hands over to it and
# the Hub lives in it. Every install and update fetches the tag `cli.version` in sdata/prebuilt.json names into
# ${XDG_DATA_HOME:-~/.local/share}/inir/cli/inir (INIR_CLI_DEST: another folder, as make install's PREFIX/lib/inir);
# INIR_FETCH_CLI=0 skips that (a package ships it, INIR_CLI names it),
# INIR_CLI_RELEASES points at another release directory (a mirror, or file:// in the bench). A failed or unverified
# download keeps the old copy, and so does one newer than the pin: it runs an older base, an older one no newer base.

# The binary that runs here, in the order the launcher looks for it.
inir_native_integration() {
  [[ -z "${INIR_NO_CLI:-}" && -z "${INIR_INTEGRATION_LEGACY:-}" ]] || return 127
  local cli native_status
  for cli in "${INIR_CLI:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir" \
             /usr/local/lib/inir/inir /usr/lib/inir/inir; do
    [[ -n "$cli" && -f "$cli" && -x "$cli" ]] || continue
    [[ "$("$cli" cli integration --probe 2>/dev/null)" == integration-v1 ]] || continue
    if "$cli" cli integration "$@"; then return 0; else native_status=$?; fi
    [[ "$native_status" != 127 ]] || native_status=126
    return "$native_status"
  done
  return 127
}

inir_native_runtime_addon() {
  [[ -z "${INIR_NO_CLI:-}" && -z "${INIR_PREBUILT_LEGACY:-}" ]] || return 127
  local cli native_status
  for cli in "${INIR_CLI:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir" \
             /usr/local/lib/inir/inir /usr/lib/inir/inir; do
    [[ -n "$cli" && -f "$cli" && -x "$cli" ]] || continue
    [[ "$("$cli" cli runtime-addon --probe 2>/dev/null)" == runtime-addon-v1 ]] || continue
    if "$cli" cli runtime-addon install "$@"; then return 0; else native_status=$?; fi
    [[ "$native_status" != 127 ]] || native_status=126
    return "$native_status"
  done
  return 127
}

inir_cli_binary_path() {
  local cli
  for cli in "${INIR_CLI:-}" "${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir" \
             /usr/local/lib/inir/inir /usr/lib/inir/inir; do
    [[ -n "$cli" && -f "$cli" && -x "$cli" ]] || continue
    "$cli" cli version >/dev/null 2>&1 && { printf '%s\n' "$cli"; return 0; }
  done
  return 1
}

_inir_cli_version() {
  "$1" cli version 2>/dev/null | sed -n 's/^inir-cli \([0-9][0-9.]*\).*/\1/p'
}

# read without jq: a fresh system fetches this before any package is installed
_inir_cli_pin() {
  local pin version=""
  for pin in "${REPO_ROOT:-.}/sdata/prebuilt.json" "$(dirname "${BASH_SOURCE[0]}")/../prebuilt.json"; do
    [[ -n "$version" || ! -f "$pin" ]] && continue
    version="$(sed -n '/"cli"/,/}/s/.*"version": *"\([^"]*\)".*/\1/p' "$pin" | head -n1)"
  done
  printf '%s\n' "$version"
}

_inir_cli_above() {
  [[ -n "$1" && -n "$2" && "$1" != "$2" && "$(printf '%s\n' "$1" "$2" | sort -V | tail -n1)" == "$1" ]]
}

inir_cli_outdated() {
  inir_cli_binary_path >/dev/null || return 0
  [[ "${INIR_FETCH_CLI:-1}" == 1 ]] || return 1
  _inir_cli_above "$(_inir_cli_pin)" "$(_inir_cli_version "${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}/inir")"
}

# Fetches the pinned binary; true only when one that runs is here afterwards (the new one, or the copy a failed
# download kept).
require_inir_cli_binary() {
  install_inir_cli_binary
  inir_cli_binary_path >/dev/null && return 0
  printf '  the inir command is required and none runs here%s\n' \
    "$([[ "${INIR_FETCH_CLI:-1}" == 1 ]] || printf ' (INIR_FETCH_CLI=0: the package or INIR_CLI must provide it)')" >&2
  return 1
}

install_inir_cli_binary() {
  [[ "${INIR_FETCH_CLI:-1}" == 1 ]] || return 0
  if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
    local native_status
    if inir_native_cli runtime-bundle cli "${REPO_ROOT}/sdata/prebuilt.json" "${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
  fi
  local arch
  case "$(uname -m)" in
    x86_64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) return 0 ;;
  esac
  # the tag this base was proved with, never "latest": a new cli reaches people with the base it was tested on
  local version base
  version="$(_inir_cli_pin)"
  base="${INIR_CLI_RELEASES:-https://github.com/snowarch/inir-cli/releases/download/v${version:-0.2.0}}"
  local dest="${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}"
  _inir_cli_above "$(_inir_cli_version "$dest/inir")" "$version" && return 0
  local name="inir_linux_${arch}.tar.gz" tmp out rc=1 why=""
  tmp="$(mktemp -d)" || return 1
  # each step says what failed, on stderr: a quiet failure surfaced later as "could not get your families".
  # It is tried where it will run: a temp dir is often mounted noexec, and then nothing there runs.
  if ! curl -fsSL --retry 2 --max-time 60 -o "$tmp/$name" "$base/$name"; then
    why="could not download $base/$name"
  elif ! curl -fsSL --retry 2 --max-time 30 -o "$tmp/checksums.txt" "$base/checksums.txt"; then
    why="could not download $base/checksums.txt"
  elif ! (cd "$tmp" && grep -E "  ${name}\$" checksums.txt | sha256sum -c --status -); then
    why="$name does not match the release's checksums.txt"
  elif ! tar -xzf "$tmp/$name" -C "$tmp" --no-same-owner inir; then
    why="$name could not be unpacked"
  elif ! { mkdir -p "$dest" && install -m 0755 "$tmp/inir" "$dest/inir.new"; }; then
    why="could not write $dest/inir"
  elif ! out="$("$dest/inir.new" cli version 2>&1)"; then
    why="the downloaded inir does not run on this system (${out%%$'\n'*})"
    rm -f "$dest/inir.new"
  elif ! mv -f "$dest/inir.new" "$dest/inir"; then
    why="could not write $dest/inir"
  else
    rc=0
  fi
  rm -rf "$tmp"
  [[ -z "$why" ]] || printf '  inir command %s: %s; the copy already here, if any, stays\n' "v${version:-0.2.0}" "$why" >&2
  return $rc
}

# Stage a candidate for a base transaction without changing the installed CLI.
# The caller owns the stage until the runtime checkpoint is complete.
stage_inir_cli_binary() {
  local dest="$1" previous="$2" stage
  if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
    local native_status
    if inir_native_cli cli-stage prepare "${REPO_ROOT}/sdata/prebuilt.json" "$dest" "$previous"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
  fi
  mkdir -p "$dest" || return 1
  stage="$(mktemp -d "$dest/.inir-preflight-XXXXXXXX")" || return 1
  if [[ -n "$previous" ]] && {
    ! cp -L --reflink=auto "$previous" "$stage/previous" ||
    ! cp --reflink=auto "$stage/previous" "$stage/inir"
  }; then
    rm -rf -- "$stage"; return 1
  fi
  # The normal downloader keeps a usable older copy on network failure.
  INIR_CLI_DEST="$stage" install_inir_cli_binary || true
  if [[ ! -x "$stage/inir" ]] || ! "$stage/inir" cli version >/dev/null 2>&1; then
    rm -rf -- "$stage"; return 1
  fi
  printf '%s\n' "$stage"
}

# Publish only the candidate whose Hub plan and snapshot were checked. Refuse a
# concurrent CLI replacement rather than overwriting another update.
activate_staged_inir_cli() {
  local stage="$1" dest="$2" previous="$3" snapshot="$4"
  if declare -F inir_native_cli >/dev/null && [[ -z "${INIR_PREBUILT_LEGACY:-}" ]]; then
    local native_status
    if inir_native_cli cli-stage activate "$stage" "$dest" "$previous" "$snapshot"; then return 0; else native_status=$?; fi
    [[ "$native_status" == 127 ]] || return "$native_status"
  fi
  [[ "$stage" == "$dest"/.inir-preflight-* && -x "$stage/inir" ]] || return 1
  if [[ -n "$previous" ]]; then
    cmp -s "$previous" "$snapshot" || return 1
    # If the previous CLI was a system binary, a concurrently installed local
    # binary is also a conflict.
    [[ "$previous" == "$dest/inir" || ! -e "$dest/inir" ]] || return 1
  else
    [[ ! -e "$dest/inir" && ! -L "$dest/inir" ]] || return 1
  fi
  mv -Tf "$stage/inir" "$dest/inir"
}
