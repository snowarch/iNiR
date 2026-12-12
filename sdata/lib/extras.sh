# Optional extras helpers for setup/install flows
# shellcheck shell=bash

inir_get_user_wallpapers_dir() {
  local _xdg_pictures
  _xdg_pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
  if [[ -z "$_xdg_pictures" || "$_xdg_pictures" != /* || "$_xdg_pictures" == "$HOME" ]]; then
    _xdg_pictures="$HOME/Pictures"
  fi
  printf '%s' "${_xdg_pictures}/Wallpapers"
}

extras_hybrid_nvidia() {
  local dev vendor devices="" nvidia=false
  for dev in "${INIR_DRM_SYSFS:-/sys/class/drm}"/card[0-9]*/device; do
    [[ -r "$dev/vendor" ]] || continue
    vendor="$(cat "$dev/vendor" 2>/dev/null)"
    devices+="$(readlink -f "$dev")"$'\n'
    [[ "$vendor" == "0x10de" ]] && nvidia=true
  done
  $nvidia && [[ "$(printf '%s' "$devices" | sort -u | grep -c .)" -ge 2 ]]
}

# Which display server the login screen should run on: niri|x11|keep.
#   $1 auto apply mode (ask asks when there is a terminal; otherwise hybrid NVIDIA laptops get niri)
extras_sddm_greeter_mode() {
  local auto_apply_mode="${1:-ask}"
  local hybrid=false
  extras_hybrid_nvidia && hybrid=true
  if [[ "$auto_apply_mode" == "ask" && -t 0 && -t 1 ]]; then
    local niri_label="Wayland with Niri" x11_label="X11 (the distribution's default)" keep_label="Leave it as it is"
    $hybrid && niri_label+=" (recommended: this machine has an NVIDIA GPU next to another one)"
    local choice
    if $hybrid; then
      choice=$(tui_choose "Login screen runs on:" "$niri_label" "$x11_label" "$keep_label")
    else
      choice=$(tui_choose "Login screen runs on:" "$keep_label" "$niri_label" "$x11_label")
    fi >&2
    case "$choice" in
      "$niri_label") echo niri ;;
      "$x11_label") echo x11 ;;
      *) echo keep ;;
    esac
    return 0
  fi
  if $hybrid; then echo niri; else echo keep; fi
}

# Install ii-pixel-sddm via the canonical installer script.
# Args:
#   $1 auto apply mode: ask|yes|no (default: ask)
#   $2 make SDDM the login screen if it is not: yes|no (default: yes; updates pass no)
#   $3 login screen display server: niri|x11|keep (default: ask or detect, extras_sddm_greeter_mode)
extras_install_sddm_theme() {
  local auto_apply_mode="${1:-ask}"
  local enable_service="${2:-yes}"
  local greeter_mode="${3:-}"

  if ! command -v sddm &>/dev/null; then
    log_warning "SDDM not detected. Skipping ii-pixel-sddm setup."
    return 0
  fi

  tui_info "Setting up ii-pixel-sddm login theme..."
  [[ -n "$greeter_mode" ]] || greeter_mode="$(extras_sddm_greeter_mode "$auto_apply_mode")"
  inir_native_cli sddm-theme "$REPO_ROOT" "$auto_apply_mode" "$enable_service" "$greeter_mode" && return 0
  local rc=$?
  log_warning "ii-pixel-sddm setup failed — SDDM config may need manual update"
  log_warning "Try: inir cli sddm-theme \"${REPO_ROOT}\" $auto_apply_mode $enable_service $greeter_mode"
  return "$rc"
}

# Install iNiR-Walls image assets into user's wallpapers directory.
# Behavior:
# - clones repo to temp dir (not persisted)
# - copies only image files into destination
# - does not overwrite existing non-empty files
# Output contract:
# - sets global EXTRAS_INIR_WALLS_FIRST_IMAGE to first copied/available image path (or empty)
extras_install_inir_walls() {
  local walls_repo_url="https://github.com/snowarch/iNiR-Walls.git"
  local walls_estimated_count=200
  local walls_estimated_bytes=976905655
  local walls_estimated_mib
  walls_estimated_mib=$(awk "BEGIN { printf \"%.1f\", ${walls_estimated_bytes}/1024/1024 }")

  tui_info "Optional wallpapers: iNiR-Walls (~${walls_estimated_count} images, ~${walls_estimated_mib} MiB download)."
  tui_dim "Downloads to temp dir, copies image files only, then removes temp clone."

  if ! command -v git >/dev/null 2>&1; then
    log_warning "Git is required to install iNiR-Walls, skipping"
    return 0
  fi

  local user_wallpapers_dir
  user_wallpapers_dir="$(inir_get_user_wallpapers_dir)"
  mkdir -p "$user_wallpapers_dir"

  EXTRAS_INIR_WALLS_FIRST_IMAGE="$(inir_native_cli setup-assets walls "$walls_repo_url" "$user_wallpapers_dir")" ||
    log_warning "Failed to download iNiR-Walls, continuing"
  return 0
}

# Install / update the "yet-another-monochrome-icon-set" (YAMIS) icon theme by
# dirn-typo. GPL-3, ~23 MiB. Lives in user-scope ($HOME/.local/share/icons) so
# it's available to GTK / Qt without root. Non-intrusive: only installs the
# theme files. The user's current icon theme is NOT touched — they can switch
# via iNiR Settings if they want.
#
# Idempotent: clones on first run, fast-forwards on subsequent runs.
extras_install_yamis_icons() {
  local repo_url="https://bitbucket.org/dirn-typo/yet-another-monochrome-icon-set.git"
  local theme_name="yet-another-monochrome-icon-set"
  local dest="${HOME}/.local/share/icons/${theme_name}"

  inir_native_cli setup-assets yamis "$repo_url" "$dest" "${1:-install}" || log_warning "YAMIS installation failed, continuing"
  return 0
}

# Refresh YAMIS icons during `./setup update` — only acts if the user already
# has YAMIS installed. Never installs fresh on update; that's the install
# flow's or extras menu's responsibility.
extras_refresh_yamis_icons_on_update() {
  local dest="${HOME}/.local/share/icons/yet-another-monochrome-icon-set"
  if [[ -d "${dest}/.git" ]]; then
    extras_install_yamis_icons refresh
  fi
}

# Void has no Cloudflare XBPS package; official APT metadata supplies the version,
# artifact path and SHA-256 without executing Debian maintainer scripts.
INIR_WARP_PACKAGES_URL="${INIR_WARP_PACKAGES_URL:-https://pkg.cloudflareclient.com/dists/bookworm/main/binary-amd64/Packages}"
INIR_WARP_REPO_BASE_URL="${INIR_WARP_REPO_BASE_URL:-https://pkg.cloudflareclient.com/}"
INIR_WARP_FALLBACK_VERSION="${INIR_WARP_FALLBACK_VERSION:-2026.7.1377.0}"
INIR_WARP_FALLBACK_FILENAME="${INIR_WARP_FALLBACK_FILENAME:-pool/bookworm/main/c/cloudflare-warp/cloudflare-warp_2026.7.1377.0_amd64.deb}"
INIR_WARP_FALLBACK_SHA256="${INIR_WARP_FALLBACK_SHA256:-95d33c2b4fc42f21c204981c51470a6a679d618fb0b78ee64bdd0db142230c55}"

extras_void_warp_state_file() {
  printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/inir/warp-provider.json"
}

extras_void_warp_owned() {
  local state_file
  state_file="$(extras_void_warp_state_file)"
  [[ -f "$state_file" ]] && return 0
  [[ -x /usr/local/bin/warp-cli && -f /etc/sv/warp-svc/run ]] \
    && grep -Fq '# Managed by iNiR.' /etc/sv/warp-svc/run 2>/dev/null
}

extras_install_void_warp() {
  if [[ -z "${OS_GROUP_ID:-}" ]] && declare -F detect_distro >/dev/null 2>&1; then
    detect_distro
  fi
  if [[ "${OS_GROUP_ID:-}" != void ]]; then
    log_warning "Cloudflare WARP extra is only provided by iNiR on Void Linux"
    return 1
  fi
  local rc=0
  inir_native_cli void-warp "${1:-install}" "${ask:-true}" "$(extras_void_warp_state_file)" "${INIR_WARP_PACKAGES_FILE:-}" "$INIR_WARP_PACKAGES_URL" "$INIR_WARP_REPO_BASE_URL" "$INIR_WARP_FALLBACK_VERSION" "$INIR_WARP_FALLBACK_FILENAME" "$INIR_WARP_FALLBACK_SHA256" || rc=$?
  if [[ $rc == 10 ]]; then
    configure_void_warp_service
    return $?
  fi
  return "$rc"
}

extras_refresh_void_warp_on_update() {
  [[ "${INIR_SKIP_WARP_REFRESH:-false}" == true ]] && return 0
  if [[ -z "${OS_GROUP_ID:-}" ]] && declare -F detect_distro >/dev/null 2>&1; then
    detect_distro
  fi
  [[ "${OS_GROUP_ID:-}" == void ]] || return 0
  extras_void_warp_owned || return 0
  extras_install_void_warp refresh
}

# Resolve the latest inir-mascot release tag from the GitHub redirect
# (no API quota involved). Tests and local mirrors can provide an explicit tag.
extras_mascot_latest_tag() {
  if [[ -n "${INIR_MASCOT_RELEASE_TAG:-}" ]]; then
    printf '%s\n' "$INIR_MASCOT_RELEASE_TAG"
    return 0
  fi
  local final_url
  final_url="$(curl -fsIL --max-time 10 -o /dev/null -w '%{url_effective}' \
    "https://github.com/snowarch/inir-mascot/releases/latest" 2>/dev/null || true)"
  [[ "$final_url" == */releases/tag/* ]] || return 0
  printf '%s\n' "${final_url##*/}"
}

extras_mascot_release_base_url() {
  printf '%s\n' "${INIR_MASCOT_RELEASE_BASE_URL:-https://github.com/snowarch/inir-mascot/releases/latest/download}"
}

# Kira's art: flat inir-mascot-*.png|gif files from the art release; iNiR owns manifest.json and behaviour.
EXTRAS_MASCOT_ASSET_RE='^inir-mascot-[a-z0-9]+(-[a-z0-9]+)*\.(png|gif)$'

# Refresh an installed mascot pack during `./setup update`. Fresh installs
# remain opt-in: update only acts when art or a prior install marker exists.
# A matching tag is not enough; the installed count and aggregate tree hash
# must also match the recorded state, so deleted/corrupt files self-repair.
# Repo-link checkouts are maintained with inir-mascot/scripts/sync-shell.py.
extras_refresh_mascot_pack_on_update() {
  local shell_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/inir"
  local dest="${shell_dir}/assets/images/mascot"
  local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/inir"
  local state_file="${state_dir}/mascot-pack-state.json"
  local legacy_marker="${state_dir}/mascot-pack-version"

  [[ -e "${shell_dir}/.git" ]] && return 0

  local count
  count=$(find "$dest" -maxdepth 1 -type f \( -name 'inir-mascot-*.png' -o -name 'inir-mascot-*.gif' \) 2>/dev/null | wc -l)
  if (( count <= 10 )) && [[ ! -f "$state_file" && ! -f "$legacy_marker" ]]; then
    return 0
  fi

  local latest
  latest="$(extras_mascot_latest_tag)"
  [[ -n "$latest" ]] || return 0

  inir_native_cli mascot-pack refresh "$dest" "$state_file" "$(extras_mascot_release_base_url)" "$latest" || true
}

# Optional mascot art pack: canonical art comes from snowarch/inir-mascot;
# manifest/dialogue/behavior stay in iNiR. Download and validation happen in a
# temporary staging directory. Only a complete verified tree is synchronized
# into the live runtime, preserving manifest.json and other shell-owned files.
extras_install_mascot_pack() {
  local requested_tag="${1:-}"
  local shell_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/inir"
  local dest="${shell_dir}/assets/images/mascot"
  local base_url
  base_url="$(extras_mascot_release_base_url)"
  local pack_url="${base_url}/inir-mascot-pack.tar.gz"
  local metadata_url="${base_url}/inir-mascot-pack.json"
  local checksum_url="${base_url}/inir-mascot-pack.sha256"

  tui_info "Optional mascot art pack: downloading the latest published Kira release."
  tui_dim "Downloads and verifies the complete pack before updating the live assets."

  if [[ ! -d "$shell_dir" ]]; then
    log_warning "iNiR shell dir not found at ${shell_dir}, skipping mascot pack"
    return 0
  fi
  inir_native_cli mascot-pack install "$dest" "${XDG_STATE_HOME:-$HOME/.local/state}/inir/mascot-pack-state.json" "$base_url" "${requested_tag:-$(extras_mascot_latest_tag)}" || true
}

# Install or update iNiR Files via the pinned prebuilt tarball, and optionally set it as the default file manager.
extras_install_inir_files() {
  tui_info "iNiR Files: native QML + Rust file manager (~2.5 MiB prebuilt, auto-updated by 'inir update')."
  if [[ "$(uname -m)" != "x86_64" ]]; then
    log_warning "Prebuilt iNiR Files requires qs-rs (currently x86_64 only)."
    return 0
  fi
  if ! prebuilt_fetch; then
    log_warning "Could not download iNiR Files."
    return 1
  fi
  prebuilt_activate
  log_success "iNiR Files installed ($(readlink "$(_prebuilt_home)/files/current" 2>/dev/null || echo ready))"

  local set_default="no"
  if [[ -t 0 && -t 1 ]]; then
    local choice
    choice=$(tui_choose "Set iNiR Files as your default file manager?" \
      "Yes (folders and browser 'Show in folder' open in iNiR Files)" \
      "No (keep my current file manager; you can toggle this anytime in iNiR Files Settings)")
    [[ "$choice" == Yes* ]] && set_default="yes"
  fi
  if [[ "$set_default" == "yes" ]]; then
    local data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
    local bin="${HOME}/.local/bin/inir-files"
    [[ -x "$bin" ]] || bin="$(_prebuilt_home)/files/current/bin/inir-files"
    mkdir -p "${data_home}/dbus-1/services"
    printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=%s --service\n' "$bin" \
      > "${data_home}/dbus-1/services/org.freedesktop.FileManager1.service"
    chmod 644 "${data_home}/dbus-1/services/org.freedesktop.FileManager1.service"
    prebuilt_files_legacy_service
    if command -v xdg-mime >/dev/null 2>&1; then
      mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"
      xdg-mime default inir-files.desktop inode/directory || true
    fi
    log_success "iNiR Files set as default file manager"
  fi
  return 0
}
