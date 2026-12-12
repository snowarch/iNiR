# shellcheck shell=bash
# The inir binary (snowarch/inir-cli), required (docs/adr/0007): the shell runs it, scripts/inir hands over to it and
# the Hub lives in it. Every install and update fetches the tag `cli.version` in sdata/prebuilt.json names into
# ${XDG_DATA_HOME:-~/.local/share}/inir/cli/inir (INIR_CLI_DEST: another folder, as make install's PREFIX/lib/inir);
# INIR_FETCH_CLI=0 skips that (a package ships it, INIR_CLI names it),
# INIR_CLI_RELEASES points at another release directory (a mirror, or file:// in the bench). A failed or unverified
# download keeps the old copy, and so does one newer than the pin: it runs an older base, an older one no newer base.

source "$(dirname "${BASH_SOURCE[0]}")/native-cli.sh"

# The binary that runs here, in the order the launcher looks for it.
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

# Fetches the pinned binary; true only when one that runs is here afterwards (the new one, or the copy a failed
# download kept).
require_inir_cli_binary() {
  install_inir_cli_binary
  inir_cli_binary_path >/dev/null && return 0
  printf '  the inir command is required and none runs here%s\n' \
    "$([[ "${INIR_FETCH_CLI:-1}" == 1 ]] || printf ' (INIR_FETCH_CLI=0: the package or INIR_CLI must provide it)')" >&2
  return 1
}

# A minimal system (Debian netinst, Void base) can have no curl: wget and Void's own fetcher do, and with none of them
# curl is the one package this asks for before the binary can work out the rest.
_inir_fetcher() {
  local tool
  for tool in curl wget xbps-fetch; do command -v "$tool" >/dev/null 2>&1 && return 0; done
  printf '  curl is needed to download the inir command; installing it\n' >&2
  if command -v pacman >/dev/null 2>&1; then sudo pacman -S --needed --noconfirm curl
  elif command -v apt-get >/dev/null 2>&1; then sudo apt-get update -qq && sudo apt-get install -y curl ca-certificates
  elif command -v dnf >/dev/null 2>&1; then sudo dnf install -y curl
  elif command -v zypper >/dev/null 2>&1; then sudo zypper --non-interactive install curl
  elif command -v moss >/dev/null 2>&1; then sudo moss install -y curl
  else printf '  install curl with your package manager and run this again\n' >&2; return 1
  fi >&2
  command -v curl >/dev/null 2>&1
}

_inir_fetch() { # URL FILE SECONDS
  if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 2 --max-time "$3" -o "$2" "$1"
  elif command -v wget >/dev/null 2>&1; then wget -q --tries=3 --timeout="$3" -O "$2" "$1"
  else xbps-fetch -o "$2" "$1" >/dev/null 2>&1
  fi
}

install_inir_cli_binary() {
  [[ "${INIR_FETCH_CLI:-1}" == 1 ]] || return 0
  if inir_native_find runtime-bundle >/dev/null; then
    inir_native_cli runtime-bundle cli "${REPO_ROOT}/sdata/prebuilt.json" "${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}"
    return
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
  _inir_fetcher || return 1
  tmp="$(mktemp -d)" || return 1
  # each step says what failed, on stderr: a quiet failure surfaced later as "could not get your families".
  # It is tried where it will run: a temp dir is often mounted noexec, and then nothing there runs.
  if ! _inir_fetch "$base/$name" "$tmp/$name" 120; then
    why="could not download $base/$name"
  elif ! _inir_fetch "$base/checksums.txt" "$tmp/checksums.txt" 30; then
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
  inir_native_cli cli-stage prepare "${REPO_ROOT}/sdata/prebuilt.json" "$1" "$2"
}

# Publish only the candidate whose Hub plan and snapshot were checked. Refuse a
# concurrent CLI replacement rather than overwriting another update.
activate_staged_inir_cli() {
  inir_native_cli cli-stage activate "$1" "$2" "$3" "$4"
}

# inir_setup_cli: a binary for this run of setup. A machine with none gets the pinned one in its place; one with the
# version before keeps it (the update swaps it with the base, or puts it back) and setup works with a copy of its own.
inir_setup_cli() {
  local own="${XDG_CACHE_HOME:-$HOME/.cache}/inir/setup-cli"
  if inir_native_find setup-stages >/dev/null; then
    [[ -n "${INIR_SETUP_CLI:-}" ]] || rm -rf -- "$own"
    return 0
  fi
  if inir_cli_binary_path >/dev/null; then
    INIR_CLI_DEST="$own" install_inir_cli_binary && export INIR_SETUP_CLI="$own/inir"
  else
    install_inir_cli_binary
  fi
  inir_native_find setup-stages >/dev/null && return 0
  printf 'iNiR setup needs the inir command of this version%s\n' \
    "$([[ "${INIR_FETCH_CLI:-1}" == 1 ]] || printf ' (INIR_FETCH_CLI=0: the package or INIR_CLI must provide it)')" >&2
  return 25
}
