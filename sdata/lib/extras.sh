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
  local native_rc=0
  inir_native_cli sddm-theme "$REPO_ROOT" "$auto_apply_mode" "$enable_service" "$greeter_mode" || native_rc=$?
  if [[ "$native_rc" == 0 ]]; then
    return 0
  elif [[ "$native_rc" != 127 ]]; then
    log_warning "ii-pixel-sddm setup failed — SDDM config may need manual update"
    log_warning "Try: inir cli sddm-theme \"${REPO_ROOT}\" $auto_apply_mode $enable_service $greeter_mode"
    return "$native_rc"
  fi

  local sddm_script="${REPO_ROOT}/sdata/lib/install-pixel-sddm.sh"
  if [[ ! -f "$sddm_script" ]]; then
    log_warning "ii-pixel-sddm compatibility installer not found"
    return 1
  fi
  if ! INIR_SDDM_AUTO_APPLY="$auto_apply_mode" INIR_SDDM_ENABLE_SERVICE="$enable_service" INIR_SDDM_GREETER="$greeter_mode" bash "$sddm_script"; then
    log_warning "ii-pixel-sddm setup failed — SDDM config may need manual update"
    log_warning "Try: sudo bash ${sddm_script}"
    return 1
  fi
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

  if declare -F inir_native_cli >/dev/null; then
    local status=0
    EXTRAS_INIR_WALLS_FIRST_IMAGE="$(inir_native_cli setup-assets walls "$walls_repo_url" "$user_wallpapers_dir")" || status=$?
    if [[ $status != 127 ]]; then
      if ((status)); then log_warning "Failed to download iNiR-Walls, continuing"; fi
      return 0
    fi
  fi

  local walls_tmp
  walls_tmp="$(mktemp -d)"
  local walls_repo_dir="${walls_tmp}/iNiR-Walls"
  local first_image=""
  EXTRAS_INIR_WALLS_FIRST_IMAGE=""

  tui_info "Downloading iNiR-Walls repository (git progress below)..."
  if git clone --depth 1 --progress "$walls_repo_url" "$walls_repo_dir"; then
    local walls_scanned=0
    local walls_copied=0

    shopt -s nullglob globstar
    for wall in "${walls_repo_dir}"/**/*.{jpg,jpeg,png,webp,avif}; do
      [[ -f "$wall" ]] || continue
      # iNiR-Walls generates a 640px WebP per wallpaper under images/thumbs/ for
      # its gallery page. globstar swept those in as if they were wallpapers.
      # They also share the exact basename of the image they preview, so the
      # only thing keeping a thumbnail from landing on a real wallpaper here is
      # that "images/<name>" happens to sort before "images/thumbs/<name>".
      # Filtering by extension is not the fix: four wallpapers are genuinely
      # WebP, one of them 8000x4500.
      [[ "$wall" == */thumbs/* ]] && continue
      walls_scanned=$((walls_scanned + 1))
      local dest="${user_wallpapers_dir}/$(basename "$wall")"
      if [[ ! -f "$dest" ]] || [[ ! -s "$dest" ]]; then
        cp -f "$wall" "$dest"
        walls_copied=$((walls_copied + 1))
      fi
      if [[ -z "$first_image" && -f "$dest" && -s "$dest" ]]; then
        first_image="$dest"
      fi
    done
    shopt -u nullglob globstar

    if [[ "$walls_scanned" -gt 0 ]]; then
      log_success "iNiR-Walls synced (${walls_scanned} images scanned, ${walls_copied} new copied)"
    else
      log_warning "No wallpapers found in iNiR-Walls repository"
    fi
  else
    log_warning "Failed to download iNiR-Walls, continuing"
  fi

  rm -rf "$walls_tmp"
  EXTRAS_INIR_WALLS_FIRST_IMAGE="$first_image"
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

  if declare -F inir_native_cli >/dev/null; then
    local status=0
    inir_native_cli setup-assets yamis "$repo_url" "$dest" "${1:-install}" || status=$?
    if [[ $status != 127 ]]; then
      if ((status)); then log_warning "YAMIS installation failed, continuing"; fi
      return 0
    fi
  fi
  if ! command -v git >/dev/null 2>&1; then
    log_warning "Git is required to install YAMIS icons, skipping"
    return 0
  fi

  mkdir -p "${HOME}/.local/share/icons"

  if [[ -d "${dest}/.git" ]]; then
    tui_info "Updating YAMIS monochrome icon theme..."
    if git -C "$dest" pull --ff-only --quiet 2>/dev/null; then
      log_success "YAMIS icons updated"
    else
      log_warning "YAMIS update had issues (non-fatal). Existing files kept."
    fi
    return 0
  fi

  if [[ -d "$dest" && ! -d "${dest}/.git" ]]; then
    log_warning "YAMIS destination exists but is not a git checkout: ${dest}"
    log_warning "Skipping to avoid clobbering manual install"
    return 0
  fi

  tui_info "Installing YAMIS monochrome icon theme (~23 MiB, by dirn-typo)..."
  if git clone --depth 1 --quiet "$repo_url" "$dest"; then
    log_success "YAMIS icons installed at ${dest}"
    log_info  "Switch to it via iNiR Settings → Appearance → Icon theme"
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
      gtk-update-icon-cache -q "$dest" 2>/dev/null || true
    fi
  else
    log_warning "Failed to install YAMIS icons (network?), continuing"
    rm -rf "$dest"
  fi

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

extras_void_warp_release_info() {
  local packages="" parsed=""
  if [[ -n "${INIR_WARP_PACKAGES_FILE:-}" && -f "${INIR_WARP_PACKAGES_FILE}" ]]; then
    packages="$(cat "$INIR_WARP_PACKAGES_FILE")"
  elif command -v curl >/dev/null 2>&1; then
    packages="$(curl -fsSL --max-time 15 "$INIR_WARP_PACKAGES_URL" 2>/dev/null || true)"
  fi

  if [[ -n "$packages" ]]; then
    parsed="$(awk '
      BEGIN { RS=""; FS="\n" }
      {
        pkg=""; version=""; filename=""; sha=""
        for (i=1; i<=NF; i++) {
          line=$i
          if (line ~ /^Package: /)  { sub(/^Package: /, "", line); pkg=line }
          if (line ~ /^Version: /)  { sub(/^Version: /, "", line); version=line }
          if (line ~ /^Filename: /) { sub(/^Filename: /, "", line); filename=line }
          if (line ~ /^SHA256: /)   { sub(/^SHA256: /, "", line); sha=line }
        }
        if (pkg == "cloudflare-warp" && version != "" && filename != "" && sha ~ /^[0-9a-fA-F]{64}$/) {
          printf "%s\t%s\t%s\n", version, filename, sha
          exit
        }
      }
    ' <<<"$packages")"
  fi

  if [[ -n "$parsed" ]]; then
    printf '%s\n' "$parsed"
  else
    printf '%s\t%s\t%s\n' \
      "$INIR_WARP_FALLBACK_VERSION" "$INIR_WARP_FALLBACK_FILENAME" "$INIR_WARP_FALLBACK_SHA256"
  fi
}

extras_void_warp_installed_version() {
  command -v warp-cli >/dev/null 2>&1 || return 0
  warp-cli --version 2>/dev/null | grep -oE '[0-9]+([.][0-9]+)+' | head -n1 || true
}

extras_version_ge() {
  local left="$1" right="$2"
  [[ -n "$left" && -n "$right" ]] || return 1
  [[ "$left" == "$right" ]] && return 0
  [[ "$(printf '%s\n%s\n' "$left" "$right" | sort -V | tail -n1)" == "$left" ]]
}

extras_void_warp_owned() {
  local state_file
  state_file="$(extras_void_warp_state_file)"
  [[ -f "$state_file" ]] && return 0
  [[ -x /usr/local/bin/warp-cli && -f /etc/sv/warp-svc/run ]] \
    && grep -Fq '# Managed by iNiR.' /etc/sv/warp-svc/run 2>/dev/null
}

extras_void_warp_write_state() {
  local version="$1" filename="$2" sha256="$3"
  local state_file state_dir
  state_file="$(extras_void_warp_state_file)"
  state_dir="$(dirname "$state_file")"
  mkdir -p "$state_dir"
  jq -n --arg version "$version" --arg filename "$filename" --arg sha256 "$sha256" \
    '{schema: 1, provider: "cloudflare-apt-metadata", version: $version, filename: $filename, sha256: $sha256}' \
    > "${state_file}.tmp" && mv -f -- "${state_file}.tmp" "$state_file"
}

extras_void_warp_install_prereqs() {
  # warp-svc requires nft(8); Cloudflare declares nftables as a runtime dependency.
  local required=(binutils dbus-libs libpcap nftables nss tpm2-tss)
  local pending=() pkg
  for pkg in "${required[@]}"; do
    xbps-query -p pkgver "$pkg" >/dev/null 2>&1 || pending+=("$pkg")
  done
  (( ${#pending[@]} == 0 )) && return 0

  local flags=(-S)
  [[ "${ask:-true}" == true ]] || flags+=(-y)
  tui_info "Installing Cloudflare WARP runtime prerequisites: ${pending[*]}"
  pkg_sudo xbps-install "${flags[@]}" "${pending[@]}"
}

extras_void_warp_extract_payload() {
  local archive="$1" payload_dir="$2" data_archive=""
  data_archive="$(ar t "$archive" 2>/dev/null | grep '^data[.]tar[.]' | head -n1 || true)"
  [[ -n "$data_archive" ]] || return 1
  mkdir -p "$payload_dir" || return 1

  local -a tar_flags=(-x)
  case "$data_archive" in
    *.tar.gz)  tar_flags=(-xz) ;;
    *.tar.xz)  tar_flags=(-xJ) ;;
    *.tar.bz2) tar_flags=(-xj) ;;
    *.tar.zst) tar_flags=(--zstd -x) ;;
    *.tar)     tar_flags=(-x) ;;
    *) return 1 ;;
  esac

  ar p "$archive" "$data_archive" | tar "${tar_flags[@]}" -C "$payload_dir"
}

extras_install_void_warp() {
  if [[ -z "${OS_GROUP_ID:-}" ]] && declare -F detect_distro >/dev/null 2>&1; then
    detect_distro
  fi
  if [[ "${OS_GROUP_ID:-}" != void ]]; then
    log_warning "Cloudflare WARP extra is only provided by iNiR on Void Linux"
    return 1
  fi
  if declare -F inir_native_cli >/dev/null; then
    local rc=0
    inir_native_cli void-warp "${1:-install}" "${ask:-true}" "$(extras_void_warp_state_file)" "${INIR_WARP_PACKAGES_FILE:-}" "$INIR_WARP_PACKAGES_URL" "$INIR_WARP_REPO_BASE_URL" "$INIR_WARP_FALLBACK_VERSION" "$INIR_WARP_FALLBACK_FILENAME" "$INIR_WARP_FALLBACK_SHA256" || rc=$?
    if [[ $rc == 10 ]]; then
      configure_void_warp_service
      return $?
    fi
    [[ $rc == 127 ]] || return "$rc"
  fi
  if [[ "$(uname -m)" != x86_64 ]]; then
    log_warning "Cloudflare WARP extra currently supports Void x86_64 only"
    return 1
  fi
  if ldd --version 2>&1 | grep -qi musl; then
    log_warning "Cloudflare WARP's official Linux binary is glibc-only; Void musl is not supported"
    return 1
  fi

  local version filename sha256
  IFS=$'\t' read -r version filename sha256 < <(extras_void_warp_release_info)
  if [[ -z "$version" || -z "$filename" || ! "$sha256" =~ ^[0-9a-fA-F]{64}$ ]]; then
    log_warning "Could not resolve a verified Cloudflare WARP release"
    return 1
  fi

  local installed_version
  installed_version="$(extras_void_warp_installed_version)"
  extras_void_warp_install_prereqs || return 1

  if [[ -n "$installed_version" ]] && extras_version_ge "$installed_version" "$version"; then
    if [[ "$installed_version" == "$version" ]]; then
      log_success "Cloudflare WARP v${version} already installed"
      if declare -F configure_void_warp_service >/dev/null 2>&1; then
        configure_void_warp_service || return 1
      fi
      extras_void_warp_write_state "$installed_version" "$filename" "$sha256"
    else
      log_info "Installed Cloudflare WARP v${installed_version} is newer than provider metadata v${version}; keeping it"
    fi
    return 0
  fi

  local temp_dir archive payload_dir warp_cli warp_svc
  temp_dir="$(mktemp -d)" || return 1
  archive="$temp_dir/cloudflare-warp.deb"
  payload_dir="$temp_dir/payload"
  local url="${INIR_WARP_REPO_BASE_URL%/}/${filename#/}"

  tui_info "Installing Cloudflare WARP v${version} from Cloudflare's verified upstream package..."
  if ! curl -fsSL --retry 2 --max-time 120 -o "$archive" "$url" \
      || ! printf '%s  %s\n' "$sha256" "$archive" | sha256sum -c - >/dev/null \
      || ! extras_void_warp_extract_payload "$archive" "$payload_dir" \
      || ! warp_cli="$(find "$payload_dir" -type f -name warp-cli -print -quit)" \
      || ! warp_svc="$(find "$payload_dir" -type f -name warp-svc -print -quit)" \
      || [[ -z "$warp_cli" || -z "$warp_svc" ]] \
      || ! pkg_sudo install -Dm755 "$warp_cli" /usr/local/bin/warp-cli \
      || ! pkg_sudo install -Dm755 "$warp_svc" /usr/local/bin/warp-svc \
      || ! /usr/local/bin/warp-cli --version 2>/dev/null | grep -Fq "$version"; then
    rm -rf "$temp_dir"
    log_warning "Cloudflare WARP v${version} installation failed; existing installation was left untouched where possible"
    return 1
  fi
  rm -rf "$temp_dir"

  if declare -F configure_void_warp_service >/dev/null 2>&1; then
    configure_void_warp_service || return 1
  fi
  if command -v sv >/dev/null 2>&1 && [[ -L /var/service/warp-svc ]]; then
    elevate sv restart /var/service/warp-svc >/dev/null 2>&1 || {
      log_warning "Cloudflare WARP updated, but warp-svc could not be restarted automatically"
      return 1
    }
  fi
  extras_void_warp_write_state "$version" "$filename" "$sha256"
  log_success "Cloudflare WARP v${version} installed"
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

# extras_mascot_tree DIR: "<count> <sha256>" of the art in DIR, the hash over its "<sha256>  <name>" lines
# (what the art release publishes as asset_tree_sha256).
extras_mascot_tree() {
  local dir="$1" name lines="" count=0
  if [[ -d "$dir" ]]; then
    while IFS= read -r name; do
      [[ "$name" =~ $EXTRAS_MASCOT_ASSET_RE && -f "$dir/$name" ]] || continue
      lines+="$(sha256sum < "$dir/$name" | cut -d' ' -f1)  $name"$'\n'
      count=$((count + 1))
    done < <(cd -- "$dir" && printf '%s\n' * | LC_ALL=C sort)
  fi
  printf '%s %s\n' "$count" "$(printf '%s' "$lines" | sha256sum | cut -d' ' -f1)"
}

# extras_mascot_verify ARCHIVE STAGE [METADATA]: extracts a release holding only flat art files into the empty
# STAGE, checked against METADATA (the release's json) when there is one. Prints "<count> <tree> <archive sha256>".
extras_mascot_verify() {
  local archive="$1" stage="$2" metadata="${3:-}" names member count archive_hash tree tree_count tree_hash
  names="$(tar -tzf "$archive" 2>/dev/null)" && [[ -n "$names" ]] || { echo "cannot read $archive" >&2; return 1; }
  [[ "$(tar -tvzf "$archive" 2>/dev/null | cut -c1 | sort -u)" == - ]] || { echo "archive holds more than files" >&2; return 1; }
  while IFS= read -r member; do
    [[ "$member" =~ $EXTRAS_MASCOT_ASSET_RE ]] || { echo "invalid archive member: $member" >&2; return 1; }
  done <<< "$names"
  [[ -z "$(sort <<< "$names" | uniq -d)" ]] || { echo "archive holds duplicate members" >&2; return 1; }
  count="$(wc -l <<< "$names")"
  ((count > 10)) || { echo "archive holds too few assets: $count" >&2; return 1; }
  grep -qx 'inir-mascot-presence-idle-loop.gif' <<< "$names" || { echo "archive misses the idle loop" >&2; return 1; }
  archive_hash="$(sha256sum < "$archive" | cut -d' ' -f1)"
  if [[ -n "$metadata" && -s "$metadata" ]] && ! jq -e --arg name "${archive##*/}" --arg hash "$archive_hash" \
      --argjson count "$count" --argjson names "$(jq -Rn '[inputs]' <<< "$names")" '
        type == "object" and .schema == 1 and .archive == $name and .archive_sha256 == $hash
        and ((.asset_count // -1) | tonumber) == $count and (((.required_assets // []) - $names) | length == 0)' \
      "$metadata" >/dev/null 2>&1; then
    echo "archive does not match its metadata" >&2
    return 1
  fi
  mkdir -p -- "$stage" && tar -xzmf "$archive" -C "$stage" --no-same-owner || { echo "cannot extract $archive" >&2; return 1; }
  tree="$(extras_mascot_tree "$stage")"
  read -r tree_count tree_hash <<< "$tree"
  ((tree_count == count)) || { echo "extracted asset count does not match the archive" >&2; return 1; }
  if [[ -n "$metadata" && -s "$metadata" ]] && ! jq -e --arg tree "$tree_hash" '.asset_tree_sha256 == $tree' "$metadata" >/dev/null 2>&1; then
    echo "installed asset tree does not match metadata" >&2
    return 1
  fi
  printf '%s %s %s\n' "$count" "$tree_hash" "$archive_hash"
}

# extras_mascot_write_state FILE TAG COUNT TREE ARCHIVE: what the update compares to decide a repair.
extras_mascot_write_state() {
  local file="$1" tmp
  mkdir -p -- "$(dirname "$file")" && tmp="$(mktemp "$(dirname "$file")/.${file##*/}.XXXXXX")" || return 1
  if jq -n --arg tag "$2" --argjson count "$3" --arg tree "$4" --arg archive "$5" \
      --arg at "$(date -u +%Y-%m-%dT%H:%M:%S.%6N+00:00)" \
      '{schema: 1, tag: $tag, asset_count: $count, asset_tree_sha256: $tree, archive_sha256: $archive, installed_at: $at}' > "$tmp"; then
    mv -f -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
    return 1
  fi
}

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

  if declare -F inir_native_cli >/dev/null; then
    local status=0
    inir_native_cli mascot-pack refresh "$dest" "$state_file" "$(extras_mascot_release_base_url)" "$latest" || status=$?
    [[ $status == 127 ]] || return 0
  fi
  if [[ -f "$state_file" ]]; then
    local tree_count tree_hash
    read -r tree_count tree_hash < <(extras_mascot_tree "$dest")
    if jq -e --arg tag "$latest" --argjson count "$tree_count" --arg tree "$tree_hash" '
        type == "object" and .schema == 1 and has("archive_sha256")
        and .tag == $tag and .asset_count == $count and .asset_tree_sha256 == $tree' "$state_file" >/dev/null 2>&1; then
      return 0
    fi
  fi

  tui_info "Mascot pack: verifying release ${latest} and repairing the installed art"
  extras_install_mascot_pack "$latest"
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
  if declare -F inir_native_cli >/dev/null; then
    local status=0
    inir_native_cli mascot-pack install "$dest" "${XDG_STATE_HOME:-$HOME/.local/state}/inir/mascot-pack-state.json" "$base_url" "${requested_tag:-$(extras_mascot_latest_tag)}" || status=$?
    [[ $status == 127 ]] || return 0
  fi
  mkdir -p "$dest"

  local tmp
  tmp="$(mktemp -d)"
  local archive="${tmp}/inir-mascot-pack.tar.gz"
  local metadata="${tmp}/inir-mascot-pack.json"
  local checksum="${tmp}/inir-mascot-pack.sha256"
  local stage="${tmp}/stage"
  local verified=""

  if ! curl -fsSL --retry 2 -o "$archive" "$pack_url"; then
    log_warning "Failed to download the mascot pack (network?), keeping current art"
    rm -rf "$tmp"
    return 0
  fi

  local metadata_arg=()
  if curl -fsSL --retry 1 -o "$metadata" "$metadata_url" 2>/dev/null; then
    metadata_arg=("$metadata")
  elif curl -fsSL --retry 1 -o "$checksum" "$checksum_url" 2>/dev/null; then
    local expected actual
    expected="$(awk 'NR==1 {print $1}' "$checksum")"
    actual="$(sha256sum "$archive" | awk '{print $1}')"
    if [[ -z "$expected" || "$expected" != "$actual" ]]; then
      log_warning "Mascot pack checksum mismatch, keeping current art"
      rm -rf "$tmp"
      return 0
    fi
  fi

  verified="$(extras_mascot_verify "$archive" "$stage" "${metadata_arg[@]}" 2>/dev/null)" || verified=""
  if [[ -z "$verified" ]]; then
    log_warning "Mascot pack validation failed, keeping current art"
    rm -rf "$tmp"
    return 0
  fi

  if ! rsync -a --delay-updates --delete-delay \
      --include='inir-mascot-*.png' --include='inir-mascot-*.gif' --exclude='*' \
      "${stage}/" "${dest}/"; then
    log_warning "Failed to install the verified mascot pack, keeping the previous state marker"
    rm -rf "$tmp"
    return 0
  fi

  local count tree_hash archive_hash
  read -r count tree_hash archive_hash <<< "$verified"
  if [[ "$(extras_mascot_tree "$dest")" != "$count $tree_hash" ]]; then
    log_warning "Installed mascot tree did not match staging; it will be repaired on the next update"
    rm -rf "$tmp"
    return 0
  fi

  local tag
  tag="$requested_tag"
  [[ -n "$tag" ]] || tag="$(extras_mascot_latest_tag)"
  [[ -n "$tag" ]] || tag="unknown"

  local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/inir"
  local state_file="${state_dir}/mascot-pack-state.json"
  local legacy_marker="${state_dir}/mascot-pack-version"
  extras_mascot_write_state "$state_file" "$tag" "$count" "$tree_hash" "$archive_hash"
  rm -f "$legacy_marker"

  log_success "Mascot pack installed and verified (${count} assets in ${dest})"
  rm -rf "$tmp"
  return 0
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
