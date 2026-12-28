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

# A clean install has neither jq nor the Go reader yet. Read the generated cli
# block only, before fetching anything. The version and digest travel together.
_inir_cli_pin() {
  awk -F'"' -v RS='[{},]' -v arch="$2" '
    $2 == "cli" { cli = 1; next }
    cli && $2 == "version" { version = $4 }
    cli && $2 == arch { digest = $4 }
    cli && ($2 == "parts" || (version && digest)) { exit }
    END { print version, digest }
  ' "$1"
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

# The same download with a bar, for a person at a terminal: a slow line kept a new install still for a minute.
_inir_fetch_shown() { # URL FILE SECONDS WHAT
  if ! [[ -t 2 ]] || ! command -v curl >/dev/null 2>&1; then _inir_fetch "$1" "$2" "$3"; return; fi
  local pid total got pct cells i bar rest full=━ track=━ lit=$'\e[38;5;99m' dim=$'\e[38;5;240m' off=$'\e[0m' rc=0
  [[ "${TERM:-}" != linux ]] || { full=■; track=·; lit=$'\e[94m'; dim=""; }
  [[ -z "${NO_COLOR:-}" ]] || { track=─; lit=""; dim=""; off=""; }
  : >"$2.head"
  curl -fsSL --retry 2 --max-time "$3" -D "$2.head" -o "$2" "$1" 2>"$2.err" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    # the last answer's length: a redirect has one too
    total="$(awk 'tolower($1) == "content-length:" { n = $2 + 0 } END { print n + 0 }' "$2.head")"
    got="$(stat -c %s "$2" 2>/dev/null || echo 0)"
    pct=$((total > 0 ? (got < total ? got : total) * 100 / total : 0)); cells=$((pct * 30 / 100)); bar=""; rest=""
    for ((i = 0; i < 30; i++)); do if ((i < cells)); then bar+="$full"; else rest+="$track"; fi; done
    printf '\r  %s%s%s%s%s %3d%%  %s\e[K' "$lit" "$bar" "$off$dim" "$rest" "$off" "$pct" "$4" >&2
    sleep 0.1
  done
  wait "$pid" || rc=$?
  printf '\r\e[K' >&2
  ((rc == 0)) || sed 's/^/  /' "$2.err" >&2
  return "$rc"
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
  local version expected base pin="${REPO_ROOT:-.}/sdata/prebuilt.json"
  [[ -f "$pin" ]] || pin="$(dirname "${BASH_SOURCE[0]}")/../prebuilt.json"
  read -r version expected < <(_inir_cli_pin "$pin" "$arch") || return 1
  if [[ -z "${INIR_CLI_RELEASES:-}" && ( ! "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ || ! "$expected" =~ ^[0-9a-f]{64}$ ) ]]; then
    printf '  missing or invalid inir command pin for %s in %s\n' "$arch" "$pin" >&2
    return 1
  fi
  base="${INIR_CLI_RELEASES:-https://github.com/snowarch/inir-cli/releases/download/v$version}"
  local dest="${INIR_CLI_DEST:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli}"
  _inir_cli_above "$(_inir_cli_version "$dest/inir")" "$version" && return 0
  local name="inir_linux_${arch}.tar.gz" tmp out rc=1 why=""
  _inir_fetcher || return 1
  # Test on the destination filesystem, including when /tmp is noexec.
  mkdir -p "$dest" || return 1
  tmp="$(mktemp -d "$dest/.bootstrap.XXXXXXXX")" || return 1
  if ! _inir_fetch_shown "$base/$name" "$tmp/$name" 120 "Getting the installer"; then
    why="could not download $base/$name"
  elif [[ -n "${INIR_CLI_RELEASES:-}" ]] && ! _inir_fetch "$base/checksums.txt" "$tmp/checksums.txt" 30; then
    why="could not download $base/checksums.txt"
  elif [[ -z "${INIR_CLI_RELEASES:-}" ]] && ! printf '%s  %s\n' "$expected" "$name" >"$tmp/checksums.txt"; then
    why="could not stage the pinned checksum"
  elif ! (cd "$tmp" && awk -v n="$name" '$2 == n || $2 == "*" n { print $1 "  " n }' checksums.txt | sha256sum -c --status -); then
    why="$name does not match its checksum"
  elif ! tar -xzf "$tmp/$name" -C "$tmp" --no-same-owner inir || ! chmod 0755 "$tmp/inir"; then
    why="$name could not be unpacked"
  elif [[ -z "${INIR_CLI_RELEASES:-}" ]]; then
    # The verified CLI installs itself from the same bytes. Its receipt lets the
    # next setup stage verify the executable without downloading the archive again.
    if INIR_CLI_RELEASES="$tmp" "$tmp/inir" cli runtime-bundle cli "$pin" "$dest"; then
      rc=0
    else
      why="could not install the verified inir command"
    fi
  elif ! out="$("$tmp/inir" cli version 2>&1)"; then
    why="the downloaded inir does not run on this system (${out%%$'\n'*})"
  elif ! mv -f "$tmp/inir" "$dest/inir"; then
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
