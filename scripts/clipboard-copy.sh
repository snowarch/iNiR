#!/usr/bin/env bash
# Publish clipboard data without leaving wl-copy inside inir.service.
set -euo pipefail

# The current CLI owns clipboard publication. An older CLI returns this
# internal command to its matching launcher; the pin-compatible adapter below
# is retained until that release floor advances.
if [[ -z "${INIR_CLIPBOARD_LEGACY:-}" ]]; then
  script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
  export INIR_RUNTIME_DIR="${INIR_RUNTIME_DIR:-${script_dir%/scripts}}"
  exec "$script_dir/inir" __clipboard-copy "$@"
fi
unset INIR_CLIPBOARD_LEGACY

has_usable_systemd_user_manager() {
  [[ -S "${XDG_RUNTIME_DIR:-}/systemd/private" ]] &&
    command -v systemctl >/dev/null 2>&1 &&
    command -v timeout >/dev/null 2>&1 &&
    timeout 3s systemctl --user show-environment >/dev/null 2>&1
}

selection_args=()
mime_type=""
screen=false
while (($# > 0)); do
  case "$1" in
    --screen)
      screen=true
      shift
      ;;
    --primary)
      selection_args+=(--primary)
      shift
      ;;
    --type)
      mime_type="${2:-}"
      shift 2
      ;;
    --type=*)
      mime_type="${1#--type=}"
      shift
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

wl_copy_bin="$(command -v wl-copy 2>/dev/null || true)"
[[ -n "$wl_copy_bin" ]] || { echo "wl-copy is not installed" >&2; exit 127; }

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
display="${WAYLAND_DISPLAY:?missing Wayland display}"
case "$display" in
  /*) socket="$display" ;;
  *) socket="$XDG_RUNTIME_DIR/$display" ;;
esac
[[ -S "$socket" ]] || { echo "Wayland socket unavailable: $socket" >&2; exit 1; }
unset WAYLAND_SOCKET
state_dir="$XDG_RUNTIME_DIR/inir-clipboard"
mkdir -p "$state_dir"
data_file="$(mktemp "$state_dir/copy.XXXXXX")"
trap 'rm -f -- "$data_file"' EXIT

if [[ "$screen" == true ]]; then
  [[ $# == 0 && ( -z "$mime_type" || "$mime_type" == image/png ) ]] || exit 2
  grim - > "$data_file" || exit 1
  [[ "$(od -An -tx1 -N 8 "$data_file" | tr -d ' \n')" == 89504e470d0a1a0a ]] || exit 1
  mime_type=image/png
elif (($# > 0)); then
  printf '%s' "$*" > "$data_file"
else
  cat > "$data_file"
fi

# Sniff image headers before systemd unlinks the temp file so wl-copy always
# advertises the real MIME type instead of falling back to octet-stream.
if [[ -z "$mime_type" && -s "$data_file" ]]; then
  magic="$(od -An -tx1 -N 12 "$data_file" 2>/dev/null | tr -d ' \n')"
  case "$magic" in
    89504e470d0a1a0a*) mime_type="image/png" ;;
    ffd8ff*) mime_type="image/jpeg" ;;
    52494646*57454250) mime_type="image/webp" ;;
    47494638*) mime_type="image/gif" ;;
  esac
fi
if [[ -n "$mime_type" ]]; then
  selection_args+=(--type "$mime_type")
fi

# wl-copy is a long-lived Wayland selection owner. Let systemd own the
# foreground process so stopping/restarting iNiR never leaves it in the shell
# cgroup. StandardInput is opened by the manager before systemd-run returns.
if has_usable_systemd_user_manager && command -v systemd-run >/dev/null 2>&1; then
  unit="inir-clipboard-owner-${BASHPID:-$$}-$(date +%s%N)"
  if systemd-run --user --quiet --unit="$unit" --collect --service-type=exec \
      --property="StandardInput=file:$data_file" \
      --setenv="WAYLAND_DISPLAY=${WAYLAND_DISPLAY:?missing Wayland display}" \
      --setenv="XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR}" --property=UnsetEnvironment=WAYLAND_SOCKET \
      "$wl_copy_bin" --foreground "${selection_args[@]}"; then
    exit 0
  fi
  exit 1
fi
[[ ! -S "$XDG_RUNTIME_DIR/systemd/private" ]] || { echo "systemd user manager unavailable" >&2; exit 1; }

# Non-systemd user sessions: wl-copy's normal daemon mode is the best fallback.
"$wl_copy_bin" "${selection_args[@]}" < "$data_file"
