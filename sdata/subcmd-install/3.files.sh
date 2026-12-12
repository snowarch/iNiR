# Config file installation for iNiR
# This script is meant to be sourced.

# shellcheck shell=bash

_FILES_STAGE_START=$SECONDS

if ! ${quiet:-false}; then
  printf "${STY_CYAN}[$0]: 3. Copying config files${STY_RST}\n"
fi

#####################################################################################
# Ensure directories exist
#####################################################################################
for dir in "$XDG_BIN_HOME" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME"; do
  if ! test -e "$dir"; then
    v mkdir -p "$dir"
  fi
done

ensure_config_dir_link || log_warning "Could not link ~/.config/illogical-impulse to ~/.config/inir"

#####################################################################################
INIR_LAUNCHER_PATH="${XDG_BIN_HOME}/inir"
INIR_APPLICATIONS_DIR="${XDG_DATA_HOME}/applications"
INIR_ICON_DIR="${XDG_DATA_HOME}/icons/hicolor/scalable/apps"
local _use_systemd=false

inir_native_cli setup-config prepare "$DOTS_CORE_CONFDIR" "$FIRSTRUN_FILE" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" || return
# Determine first run
#####################################################################################
case "${INSTALL_FIRSTRUN}" in
  true) sleep 0 ;;
  *)
    if test -f "${FIRSTRUN_FILE}"; then
      INSTALL_FIRSTRUN=false
    else
      INSTALL_FIRSTRUN=true
    fi
    ;;
esac

#####################################################################################
# Which compositors (asked first: the service wiring below follows the pick)
#####################################################################################
# With Umbriel already installed and no pick yet, ask once; Niri alone leaves Umbriel as it is (scripts/lib/compositor.sh).
# Another shell kept (sdata/lib/conflicts.sh) or an Umbriel setup of their own most likely lives on Umbriel: then Niri
# alone is the default, and what -y picks when a shell was kept, so the two never start in one session.
source ./scripts/lib/compositor.sh
_inir_umbriel_state="$(compositor_umbriel_config_state "${XDG_CONFIG_HOME}/umbriel")"
if [[ -z "${INSTALL_COMPOSITOR:-}" && -z "$(compositor_choice)" ]] && command -v umbriel >/dev/null 2>&1; then
  _inir_umbriel_default=yes
  [[ -n "${INIR_KEPT_SHELLS:-}" || "$_inir_umbriel_state" == foreign ]] && _inir_umbriel_default=no
  if [[ "${ask:-true}" != false && -t 0 ]]; then
    if [[ "$_inir_umbriel_state" == foreign ]]; then
      _inir_umbriel_q="Umbriel is installed with a setup of your own. Start iNiR there too (your Umbriel config stays as it is)?"
    else
      _inir_umbriel_q="Umbriel is installed too. Set iNiR up on it as well (its keys, your Niri shortcuts, the shell at login)?"
    fi
    if tui_confirm "$_inir_umbriel_q" "$_inir_umbriel_default"; then
      INSTALL_COMPOSITOR=both
    else
      INSTALL_COMPOSITOR=niri
    fi
  elif [[ -n "${INIR_KEPT_SHELLS:-}" ]]; then
    INSTALL_COMPOSITOR=niri
  fi
fi
[[ -n "${INSTALL_COMPOSITOR:-}" ]] && compositor_set_choice "$INSTALL_COMPOSITOR"
unset _inir_umbriel_state _inir_umbriel_default _inir_umbriel_q

#####################################################################################
# Backup existing configs
#####################################################################################
function auto_backup_configs(){
  local backup=false
  # INIR_BACKUP_CONFIGS (and the other INIR_* answers below) carry what the person
  # already picked in the inir install wizard.
  case "${INIR_BACKUP_CONFIGS:-}:$ask" in
    yes:*) backup=true ;;
    no:*) ;;
    *:false) [[ ! -d "$BACKUP_DIR" ]] && backup=true ;;
    *)
      if tui_confirm "Backup existing configs to ${BACKUP_DIR}?" "yes"; then
        backup=true
      fi
      ;;
  esac
  if $backup; then
    backup_clashing_targets dots/.config "$XDG_CONFIG_HOME" "${BACKUP_DIR}/.config" || return 1
    backup_clashing_targets defaults "$XDG_CONFIG_HOME" "${BACKUP_DIR}/.config" || return 1
    backup_clashing_targets defaults/kde "$XDG_CONFIG_HOME" "${BACKUP_DIR}/.config" || return 1
    [[ -d "${BACKUP_DIR}" ]] && log_success "Backup saved to ${BACKUP_DIR}"
  fi
  return 0
}

if [[ ! "${SKIP_BACKUP}" == true ]]; then auto_backup_configs || return 1; fi

#####################################################################################
# Install Quickshell config (ii)
#####################################################################################
case "${SKIP_QUICKSHELL}" in
  true) sleep 0;;
  *)
    tui_info "Installing Quickshell inir config..."

    # The ii QML code is in the root of this repo, not in dots/
    # We copy it to ~/.config/quickshell/inir/
    II_SOURCE="${REPO_ROOT}"
    II_TARGET="${XDG_CONFIG_HOME}/quickshell/inir"

    # A linked checkout (the runtime dir is this repo) is already in place: copying it onto
    # itself fails on the first file.
    if [[ "$(realpath "$II_TARGET" 2>/dev/null)" == "$(realpath "$II_SOURCE")" ]]; then
      log_info "Linked checkout: the shell runs from this repo, nothing to copy"
    else

      install_runtime_payload "$II_SOURCE" "$II_TARGET" "${IS_UPDATE:-false}" || return 1
    fi

    # Fix script permissions
    log_info "Setting script permissions..."
    find "$II_TARGET/scripts" \( -name "*.sh" -o -name "*.fish" -o -name "*.py" \) -exec chmod +x {} \; 2>/dev/null || true
    [[ -f "${II_TARGET}/setup" ]] && chmod +x "${II_TARGET}/setup"

    # a package puts its own launcher, service and desktop entries in place
    if [[ -f "${REPO_ROOT}/scripts/inir" ]] && ! is_packaged_setup; then
      if sync_launcher_from_repo >/dev/null; then
        log_success "Launcher installed"
        log_success "Launcher path configured for login and interactive shells"
      else
        log_error "Could not install the inir launcher; see why with: ./setup doctor"
        return 1
      fi
    fi

    # The base carries no family: the binary brings them from the hub (sdata/lib/hub-plugins.sh)
    if ! require_inir_cli_binary; then
      log_error "Could not install the inir command iNiR runs on (the reason is just above); run ./setup install again once it is solved"
      return 1
    fi
    # shellcheck disable=SC2086
    if hub_needed="$(hub_plugins_needed "$II_TARGET" "$II_SOURCE")" \
        && hub_fetch_plugins "$(get_repo_version)" $hub_needed && hub_install_plugins $hub_needed; then
      log_success "Families installed from the hub"
    else
      log_error "Could not install the families from the hub, so the shell has nothing to show. Run ./setup install again once online"
      return 1
    fi
    # Install the shipped typefaces before the first login, not on the first
    # theme change. The helper uses the CLI's native integration when available.
    bash "${II_TARGET}/scripts/lib/link-bundled-fonts.sh" || log_warning "Could not register bundled fonts; run inir doctor"

    # Determine supervisor path once; the shared reconciler owns the service file.
    if [[ "$(inir_supervisor)" == systemd ]] && ! is_packaged_setup; then
      _use_systemd=true
    fi

    repair_legacy_niri_shell_startup >/dev/null 2>&1 || true
    local _service_refresh_status=1
    local _service_dir="${XDG_CONFIG_HOME}/systemd/user"
    local _service_asset="${REPO_ROOT}/assets/systemd/inir.service"
    local _service_target="${_service_dir}/inir.service"

    if $_use_systemd && [[ -f "$_service_asset" ]]; then
      mkdir -p "$_service_dir"

      if inir_user_service_is_masked; then
        systemctl --user unmask inir.service >/dev/null 2>&1 || true
        systemctl --user unmask --runtime inir.service >/dev/null 2>&1 || true
        rm -f "$_service_target"
      fi

      if sync_user_inir_service_from_repo_if_present; then
        _service_refresh_status=0
        if [[ "${INIR_SERVICE_SYNC_CHANGED:-0}" -gt 0 ]]; then
          log_success "User inir.service refreshed"
        else
          log_success "User inir.service current"
        fi
      fi
    fi

    if $_use_systemd && [[ -f "$_service_target" ]]; then
      if ensure_user_inir_service_enabled; then
        log_success "User inir.service enabled (wired to your compositor: Niri, Umbriel or both)"
      else
        log_warning "Could not wire inir.service to niri.service or umbriel.service — run 'inir service enable'"
      fi
    fi

    if is_packaged_setup; then
      :
    elif sync_user_desktop_integration_from_repo; then
      log_success "Desktop integration installed"
    else
      log_warning "Could not install desktop integration"
    fi

    log_success "Quickshell inir config installed"

    # qs-rs and inir-accel prebuilt (sdata/lib/prebuilt.sh); without them the shell runs on Quickshell
    if [[ -z "$(prebuilt_unpinned)" ]] && prebuilt_fetch; then
      prebuilt_activate
    else
      log_warning "Could not get qs-rs and inir-accel; the shell runs on Quickshell until inir update gets them"
    fi
    # YT Music is optional: without network or curl the install still finishes
    # and `inir doctor` installs yt-dlp and Deno later.
    showfun install-ytdlp
    install-ytdlp || log_warning "YT Music needs yt-dlp; run 'inir doctor' once online"
    showfun ensure-ytmusic-js-runtime
    ensure-ytmusic-js-runtime || log_warning "YT Music needs Deno; run 'inir doctor' once online"

    if [[ "${IS_UPDATE}" == "true" && "${SKIP_VERIFICATION}" != "true" ]] \
        && [[ -n "${NIRI_SOCKET:-}${WAYLAND_DISPLAY:-}" ]] && ! inir_user_service_is_masked; then
      log_info "Restarting the shell on the new files..."
      restart_shell_and_verify 30
      case $? in
        0) log_success "The shell loaded the new files" ;;
        1) log_error "The shell did not load the new files"
           log_warning "Run './setup rollback' to go back to the previous version" ;;
        *) log_warning "Could not confirm the shell loaded; 'inir logs' shows why" ;;
      esac
    fi
    ;;
esac

#####################################################################################
# Install config files from dots/
#####################################################################################
tui_info "Installing config files..."

# Niri config
case "${SKIP_NIRI}" in
  true) sleep 0;;
  *)
    _niri_rc=0
    _niri_kde=false
    _niri_launcher=false
    kde_platform_theme_present && _niri_kde=true
    niri_can_resolve_launcher_dir "$XDG_BIN_HOME" && _niri_launcher=true
    inir_native_cli setup-config niri "$REPO_ROOT" "$XDG_CONFIG_HOME/niri" "$INSTALLED_LISTFILE" "$INSTALL_FIRSTRUN" "$_niri_kde" "$_niri_launcher" "${OS_SPECIFIC_ID:-}" || _niri_rc=$?
    if (( _niri_rc )); then
      return "$_niri_rc"
    fi
    if [[ -f "$XDG_CONFIG_HOME/niri/config.kdl" ]]; then
      # Materialize the cursor everywhere XWayland apps look. niri already exports
      # XCURSOR_* to the clients it spawns, but X11/Electron apps (Spotify, etc.)
      # that request the core X cursor resolve it through ~/.icons/default, which
      # otherwise inherits Adwaita and shows a different pointer. sync-cursor reads
      # the theme from the niri KDL, so it runs once that config is in place.
      if INIR_SHELL="${INIR_SHELL:-$REPO_ROOT}" "$(prebuilt_accel_bin)" niri-config sync-cursor >/dev/null 2>&1; then
        log_success "Cursor theme synced for XWayland apps"
      else
        log_warning "Cursor theme not synced for XWayland apps (inir-accel missing or niri config unreadable)"
      fi
    fi
    ;;
esac

# Umbriel: the person's pick (--compositor, the installer's question, or the one asked here when Umbriel is already
# installed) is kept in the file "compositor" of iNiR's config dir. Niri alone leaves Umbriel as it is. Otherwise iNiR's
# config goes in when Umbriel is installed without a config of their own, or already runs iNiR's; with no pick at all
# a later Umbriel login sets it up by itself. The package comes from the distribution or the AUR where iNiR knows
# how (AerynOS and Void: built with its portal from pinned commits); its config keeps whatever the person changed.
source ./scripts/lib/compositor.sh
local _umbriel_state
_umbriel_state="$(compositor_umbriel_config_state "${XDG_CONFIG_HOME}/umbriel")"
if compositor_umbriel_wanted && { [[ "${INSTALL_COMPOSITOR:-niri}" != niri || "$_umbriel_state" == inir || "$_umbriel_state" == old ]] \
    || { [[ "$_umbriel_state" == none ]] && command -v umbriel >/dev/null 2>&1; }; }; then
  if [[ "${INSTALL_COMPOSITOR:-niri}" != niri ]] && ! is_packaged_setup && ! compositor_install_umbriel_package; then
    log_warning "Umbriel is not installed; install it, then run: inir compositor add umbriel"
  fi
  if compositor_install_umbriel_config "defaults/umbriel" "${XDG_CONFIG_HOME}/umbriel"; then
    case "$COMPOSITOR_CONFIG_RESULT" in
      installed) log_success "Umbriel config installed (defaults)" ;;
      replaced) log_success "Umbriel config replaced; the old one is in $COMPOSITOR_CONFIG_BACKUP" ;;
      updated) log_success "Umbriel config refreshed" ;;
      current) log_success "Umbriel config current" ;;
      foreign) log_warning "Your own ~/.config/umbriel is kept; iNiR's is in defaults/umbriel" ;;
    esac
    [[ -n "$COMPOSITOR_CONFIG_KEPT" ]] && log_success "Kept your Umbriel edits: $COMPOSITOR_CONFIG_KEPT"
    [[ "$COMPOSITOR_CONFIG_RESULT" != foreign ]] && compositor_sync_umbriel_from_niri "${XDG_CONFIG_HOME}/umbriel" >/dev/null 2>&1 || true
  else
    log_warning "Could not write ~/.config/umbriel"
  fi
fi

if [[ "${INSTALL_COMPOSITOR:-}" == hyprland || "$(compositor_choice)" == hyprland ]]; then
  if ! compositor_hyprland_supported; then
    if is_packaged_setup || [[ "${SKIP_ALLDEPS:-false}" == true ]]; then
      log_error "Hyprland 0.55 or newer must be installed first."
      return 1
    fi
    compositor_install_hyprland_package || return 1
  fi
  compositor_install_hyprland_config "defaults/hyprland" "${XDG_CONFIG_HOME}/hypr" || return 1
  if [[ "$COMPOSITOR_CONFIG_RESULT" == foreign ]]; then
    log_warning "Your own Hyprland config is kept; use 'inir compositor add hyprland' to opt into iNiR's configuration."
  else
    compositor_enable_hyprland || return 1
    log_success "Hyprland configuration ready ($COMPOSITOR_CONFIG_RESULT)"
    compositor_sync_hyprland_from_niri "${XDG_CONFIG_HOME}/hypr" >/dev/null 2>&1 || true
  fi
fi

if [[ "${INSTALL_COMPOSITOR:-}" == jay || "$(compositor_choice)" == jay ]]; then
  if ! command -v jay >/dev/null 2>&1; then
    if is_packaged_setup || [[ "${SKIP_ALLDEPS:-false}" == true ]]; then
      log_error "Jay must be installed first; run 'inir compositor add jay' after installing it."
      return 1
    fi
    compositor_install_jay_package || return 1
  fi
  compositor_install_jay_config "defaults/jay" || return 1
  case "$COMPOSITOR_CONFIG_RESULT" in
    installed) log_success "Jay config installed (defaults)" ;;
    current) log_success "Jay config current" ;;
    foreign) log_warning "Your Jay configuration is kept; see defaults/jay/config.toml for iNiR's startup and shortcuts" ;;
  esac
fi

# Render the startup supervisor and service after the Niri config has been installed.
source "$REPO_ROOT/sdata/lib/functions.sh" 2>/dev/null || true
local _selected_supervisor
if ! _selected_supervisor="$(reconcile_inir_supervisor)"; then
  log_error "Could not configure the iNiR supervisor; see why with: ./setup doctor"
  return 1
fi
log_success "Startup: selected ${_selected_supervisor} supervisor"

# Theming templates
if [[ -d "defaults/matugen" ]]; then
  install_theming_templates "defaults/matugen" "${XDG_CONFIG_HOME}/matugen" || { log_error "Failed to migrate theming templates"; return 1; }
  log_success "Theming templates installed (defaults)"
fi

# ii-pixel-sddm theme (login screen matching ii lockscreen aesthetic)
# This MUST run AFTER theming templates are deployed above, because the distributed
# config includes the SDDM sync post_hook template.
# a package's login screen is its module's (Nix: services.displayManager.sddm.theme)
if command -v sddm &>/dev/null && ! is_packaged_setup; then
  if [[ "${INSTALL_FIRSTRUN}" == true && "${INIR_INSTALL_SDDM_THEME:-}" == no ]]; then
    log_info "Skipping ii-pixel-sddm setup"
  elif [[ "${INSTALL_FIRSTRUN}" == true ]]; then
    if [[ "${ask}" == "true" && -z "${INIR_INSTALL_SDDM_THEME:-}" ]]; then
      tui_info "Recommended: install ii-pixel-sddm login theme (matches iNiR lockscreen)."
      if tui_confirm "Install ii-pixel-sddm now?" "yes"; then
        extras_install_sddm_theme "yes" no
      else
        log_info "Skipping ii-pixel-sddm setup"
      fi
    else
      # Non-interactive: auto-install SDDM theme
      extras_install_sddm_theme "yes" no
    fi
  fi
fi

inir_native_cli setup-config install "$REPO_ROOT" "$XDG_CONFIG_HOME" "$INSTALLED_LISTFILE" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$DOTS_CORE_CONFDIR" "$INSTALL_FIRSTRUN" "${RESET_DOLPHIN_LAYOUT:-false}" "${INIR_SET_DEFAULT_SHELL:-false}" "$(xdg_data_path Kvantum/Colloid || true)" || return
repair_legacy_quickshell_malloc_environment || true

#####################################################################################
# Mark first run complete
#####################################################################################
inir_native_cli setup-config finish "$FIRSTRUN_FILE" "$INSTALLED_LISTFILE" || return
#####################################################################################
# Environment variables are configured in Niri
#####################################################################################
tui_info "Configuring environment variables..."
[[ "${IS_UPDATE}" != "true" ]] && INIR_REBOOT_REASONS+=("The compositor environment and shell profile variables only load on a new login")

# Primary: environment {} block in Niri config.kdl (already installed)
# Secondary: shell profile files for terminals outside Niri session (SSH, TTY, etc.)

# Bash: source from .bashrc
write_inir_shell_env "$HOME/.bashrc" bash
log_success "Bash environment configured"
# an install over v2 drops its venv here: there is no rollback to keep it for
[[ "${IS_UPDATE}" == "true" ]] || retire_python_venv

# Zsh: source from .zshrc (if zsh is installed)
if [[ -f "$HOME/.zshrc" ]]; then
    write_inir_shell_env "$HOME/.zshrc" zsh
    log_success "Zsh environment configured"
fi

_desktop_rc=0
inir_native_cli setup-assets desktop "$XDG_CONFIG_HOME" || _desktop_rc=$?
if (( _desktop_rc )); then
  log_warning "Could not configure desktop defaults"
fi
tui_info "Copying wallpapers..."

#####################################################################################
# Copy bundled wallpapers to user's Pictures/Wallpapers (always, don't overwrite)
#####################################################################################
# Ensure II_TARGET is defined (in case SKIP_QUICKSHELL was set)
II_TARGET="${II_TARGET:-${XDG_CONFIG_HOME}/quickshell/inir}"
# Validate xdg-user-dir output: must be absolute and not equal to $HOME itself
_xdg_pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
if [[ -z "$_xdg_pictures" || "$_xdg_pictures" != /* || "$_xdg_pictures" == "$HOME" ]]; then
  _xdg_pictures="$HOME/Pictures"
fi
USER_WALLPAPERS_DIR="${_xdg_pictures}/Wallpapers"
if [[ -d "${II_TARGET}/assets/wallpapers" ]]; then
  mkdir -p "${USER_WALLPAPERS_DIR}"
  _walls_rc=0
  inir_native_cli setup-assets bundled "${II_TARGET}/assets/wallpapers" "$USER_WALLPAPERS_DIR" || _walls_rc=$?
  if (( _walls_rc )); then
    return "$_walls_rc"
  fi
fi

# Optional extra wallpapers (fresh install interactive only)
INIR_WALLS_DEFAULT_OVERRIDE=""
if [[ "${INSTALL_FIRSTRUN}" == true && ( "${INIR_INSTALL_WALLS:-}" == yes || ( "${ask}" == "true" && -z "${INIR_INSTALL_WALLS:-}" ) ) ]]; then
  if [[ "${INIR_INSTALL_WALLS:-}" == yes ]] || tui_confirm "Download and install iNiR-Walls wallpapers?" "no"; then
    EXTRAS_INIR_WALLS_FIRST_IMAGE=""
    extras_install_inir_walls
    INIR_WALLS_FIRST="${EXTRAS_INIR_WALLS_FIRST_IMAGE}"
    if [[ -n "$INIR_WALLS_FIRST" ]] && { [[ "${INIR_INSTALL_WALLS:-}" == yes ]] || tui_confirm "Replace iNiR default wallpaper selection with an iNiR-Walls wallpaper?" "yes"; }; then
      INIR_WALLS_DEFAULT_OVERRIDE="$INIR_WALLS_FIRST"
      log_success "Default wallpaper source switched to iNiR-Walls"
    fi
  fi
fi

# Optional monochrome icon theme (YAMIS by dirn-typo).
# Preinstalled on fresh installs, but non-intrusive: only places the theme files
# in user-scope. Does NOT change the user's icon theme — they switch via Settings.
if [[ "${INSTALL_FIRSTRUN}" == true && "${INIR_INSTALL_YAMIS:-}" == no ]]; then
  log_info "Skipping YAMIS icons (can install later via './setup extras')"
elif [[ "${INSTALL_FIRSTRUN}" == true ]]; then
  if [[ "${ask}" == "true" && -z "${INIR_INSTALL_YAMIS:-}" ]]; then
    if tui_confirm "Install YAMIS monochrome icon theme? (~23 MiB, GPL-3, optional)" "yes"; then
      extras_install_yamis_icons
    else
      log_info "Skipping YAMIS icons (can install later via './setup extras')"
    fi
  else
    extras_install_yamis_icons
  fi
fi

#####################################################################################
# Set default wallpaper and generate initial theme (first run only)
#####################################################################################
# The factory wallpaper (the one the welcome wizard also picks), unless the iNiR-Walls step chose one
DEFAULT_WALLPAPER=""
if [[ -n "$INIR_WALLS_DEFAULT_OVERRIDE" && -f "$INIR_WALLS_DEFAULT_OVERRIDE" && -s "$INIR_WALLS_DEFAULT_OVERRIDE" ]]; then
  DEFAULT_WALLPAPER="$INIR_WALLS_DEFAULT_OVERRIDE"
elif [[ -s "${USER_WALLPAPERS_DIR}/G5uBmitWkAAyk8s.jpg" ]]; then
  DEFAULT_WALLPAPER="${USER_WALLPAPERS_DIR}/G5uBmitWkAAyk8s.jpg"
fi
# Fallback: pick any wallpaper in the directory
if [[ -z "$DEFAULT_WALLPAPER" ]]; then
  for f in "${USER_WALLPAPERS_DIR}"/*.{jpg,jpeg,png,webp}; do
    if [[ -f "$f" && -s "$f" ]]; then
      DEFAULT_WALLPAPER="$f"
      break
    fi
  done
fi
if [[ "${INSTALL_FIRSTRUN}" == true && -n "${DEFAULT_WALLPAPER}" && -f "${DEFAULT_WALLPAPER}" ]]; then
  tui_info "Setting default wallpaper..."

  # Ensure output directories exist for color generation
  mkdir -p "${XDG_STATE_HOME}/quickshell/user/generated"
  mkdir -p "${XDG_STATE_HOME}/quickshell/user/generated/wallpaper"
  mkdir -p "${XDG_CONFIG_HOME}/gtk-3.0"
  mkdir -p "${XDG_CONFIG_HOME}/gtk-4.0"

  # Update config.json with default wallpaper path
  shell_config_json="${DOTS_CORE_CONFDIR}/config.json"
inir_native_cli setup-config wallpaper "$shell_config_json" "$DEFAULT_WALLPAPER" || return
  # Initial theme colors (inir-accel, fetched above)
  _init_accel="$(prebuilt_accel_bin)"
  _init_template_dir="${XDG_CONFIG_HOME}/matugen"
  _init_scss_file="${XDG_STATE_HOME}/quickshell/user/generated/material_colors.scss"
  _init_json_file="${XDG_STATE_HOME}/quickshell/user/generated/colors.json"
  _init_palette_file="${XDG_STATE_HOME}/quickshell/user/generated/palette.json"
  _init_terminal_file="${XDG_STATE_HOME}/quickshell/user/generated/terminal.json"
  _init_meta_file="${XDG_STATE_HOME}/quickshell/user/generated/theme-meta.json"

  if [[ -x "$_init_accel" ]]; then
    tui_info "Generating theme colors from wallpaper..."
    if "$_init_accel" material-colors \
        --path "${DEFAULT_WALLPAPER}" --mode dark \
        --termscheme "${II_TARGET}/defaults/colors/terminal/scheme-base.json" --blend_bg_fg \
        --json-output "$_init_json_file" \
        --palette-output "$_init_palette_file" \
        --terminal-output "$_init_terminal_file" \
        --meta-output "$_init_meta_file" \
        --render-templates "$_init_template_dir" \
        > "$_init_scss_file" 2>/dev/null && [[ -s "$_init_json_file" ]]; then
      log_success "Theme colors generated"

      # Apply GTK, KDE, Darkly, and terminal theming.
      if [[ -s "$_init_scss_file" ]]; then
        if "$_init_accel" applycolor-native "${II_TARGET}/defaults/colors"; then
          log_success "GTK/KDE/terminal theme colors applied"
        else
          log_warning "Could not apply GTK/KDE/terminal colors; run inir doctor"
        fi
      elif [[ -f "${II_TARGET}/scripts/lib/apply-gtk-theme.sh" ]]; then
        bash "${II_TARGET}/scripts/lib/apply-gtk-theme.sh" 2>/dev/null || true
        log_success "Qt Darkly theme colors generated (fallback)"
      fi
    else
      log_warning "Color generation failed. Theme may not work correctly."
    fi
  else
    log_warning "inir-accel is not installed, so no theme colors yet: run inir update."
  fi
fi

#####################################################################################
# Migrate: Generate Darkly.colors for existing users (Qt file dialogs fix)
#####################################################################################
DARKLY_COLORS_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/Darkly.colors"
if [[ ! -f "${DARKLY_COLORS_FILE}" ]]; then
  tui_info "Generating Darkly color scheme for Qt apps..."

  # Ensure directory exists
  mkdir -p "$(dirname "${DARKLY_COLORS_FILE}")"

  # Try to regenerate from existing material colors
  MATERIAL_COLORS="${XDG_STATE_HOME}/quickshell/user/generated/material_colors.scss"
  if [[ -f "${MATERIAL_COLORS}" && -f "${II_TARGET}/scripts/lib/apply-gtk-theme.sh" ]]; then
    # Run the apply script which will generate Darkly.colors
    bash "${II_TARGET}/scripts/lib/apply-gtk-theme.sh" 2>/dev/null || true
    if [[ -f "${DARKLY_COLORS_FILE}" ]]; then
      log_success "Darkly color scheme generated for Qt apps"
    fi
  fi
fi

#####################################################################################
# Reset first run marker
#####################################################################################
QUICKSHELL_FIRST_RUN_FILE="${XDG_STATE_HOME}/quickshell/user/first_run.txt"
if [[ "${INSTALL_FIRSTRUN}" == true ]]; then
  if [[ -f "${QUICKSHELL_FIRST_RUN_FILE}" ]]; then
    x rm -f "${QUICKSHELL_FIRST_RUN_FILE}"
  fi
fi

#####################################################################################
# Create version.json for ShellUpdates service
#####################################################################################
if [[ -n "${II_TARGET}" && -d "${II_TARGET}" && "$(get_install_mode)" != repo-link ]]; then
  # the commit from git, or from a package's payload (Nix), as the update reads it
  write_version_info_json "${II_TARGET}/version.json" "$(get_repo_version)" "$(get_repo_commit)" "setup-install" || return $?
  log_success "Version tracking configured"
fi


#####################################################################################
# Final status checks
#####################################################################################
WARNINGS=()

if ! command -v niri >/dev/null; then
  WARNINGS+=("Niri compositor not found in PATH")
fi

if [[ ! -f "${XDG_CONFIG_HOME}/niri/config.kdl" ]]; then
  WARNINGS+=("Niri config not found at ~/.config/niri/config.kdl")
fi

if ! command -v qs >/dev/null; then
  WARNINGS+=("Quickshell (qs) not found in PATH")
fi

#####################################################################################
# File verification
#####################################################################################
if ! ${quiet:-false}; then
  _FILES_ELAPSED=$(( SECONDS - _FILES_STAGE_START ))
  echo ""
  tui_section_start "File verification"
  echo -e "  ${STY_FAINT}Stage completed in ${_FILES_ELAPSED}s${STY_RST}"
  echo ""

  # Critical QML files
  _VERIFY_ERRORS=0
  for _crit_file in "shell.qml" "GlobalStates.qml" "modules/common/Config.qml" \
                    "modules/common/Appearance.qml" "services/NiriService.qml"; do
    if [[ -f "${II_TARGET:-${XDG_CONFIG_HOME}/quickshell/inir}/${_crit_file}" ]]; then
      tui_verify_ok "${_crit_file}"
    else
      tui_verify_fail "${_crit_file}" "MISSING"
      ((_VERIFY_ERRORS++))
    fi
  done

  # Config files
  echo ""
  for _cfg_path \
    in "${XDG_CONFIG_HOME}/niri/config.kdl:Niri config" \
       "${DOTS_CORE_CONFDIR}/config.json:iNiR config" \
       "${XDG_CONFIG_HOME}/matugen:Theming templates" \
       "${XDG_STATE_HOME}/quickshell/user/generated/colors.json:Theme colors"; do
    _cfg_file="${_cfg_path%%:*}"
    _cfg_label="${_cfg_path##*:}"
    if [[ -e "$_cfg_file" ]]; then
      tui_verify_ok "$_cfg_label"
    else
      tui_verify_skip "$_cfg_label" "not found (may be ok)"
    fi
  done

  echo ""
  if [[ $_VERIFY_ERRORS -gt 0 ]]; then
    tui_warn "$_VERIFY_ERRORS critical file(s) missing — run './setup doctor' to diagnose"
  else
    tui_success "All critical QML files verified"
  fi
  tui_section_end
fi

#####################################################################################
# Final Summary
#####################################################################################

# In quiet mode, just print a simple status line
if ${quiet:-false}; then
  if [[ "${IS_UPDATE}" == "true" ]]; then
    echo "iNiR: update complete"
  else
    echo "iNiR: install complete"
  fi
else
  echo ""
  echo ""

  if [[ "${IS_UPDATE}" == "true" ]]; then
    # Update-specific output
    printf "${STY_GREEN}${STY_BOLD}"
    cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║                                                              ║
║                    ✓ Update Complete                         ║
║                                                              ║
╚══════════════════════════════════════════════════════════════╝
EOF
    printf "${STY_RST}"
    echo ""

    echo -e "${STY_BLUE}${STY_BOLD}┌─ What was updated${STY_RST}"
    echo -e "${STY_BLUE}│${STY_RST}"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Quickshell inir synced to ~/.config/quickshell/inir/"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Missing keybinds added to Niri config (if any)"
    echo -e "${STY_BLUE}│${STY_RST}"
    echo -e "${STY_BLUE}└──────────────────────────────${STY_RST}"
    echo ""
  else
    # Install output
    printf "${STY_GREEN}${STY_BOLD}"
    cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║                                                              ║
║                  ✓ Installation Complete                     ║
║                                                              ║
╚══════════════════════════════════════════════════════════════╝
EOF
    printf "${STY_RST}"
    echo ""

    echo -e "${STY_BLUE}${STY_BOLD}┌─ What was installed${STY_RST}"
    echo -e "${STY_BLUE}│${STY_RST}"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Quickshell inir copied to ~/.config/quickshell/inir/"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Niri config wired to the inir launcher"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} GTK/Qt theming (Material You + Kvantum + Darkly)"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Environment variables for ${DETECTED_SHELL:-your shell}"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} Default wallpaper and color scheme"
    echo -e "${STY_BLUE}│${STY_RST}  ${STY_GREEN}✓${STY_RST} User launcher, desktop entry, and icon"
    echo -e "${STY_BLUE}│${STY_RST}"
    echo -e "${STY_BLUE}└──────────────────────────────${STY_RST}"
    echo ""
  fi
fi

# Skip the rest of the summary in quiet mode
if ! ${quiet:-false}; then

  # Show warnings if any
  if [[ ${#WARNINGS[@]} -gt 0 ]]; then
    echo -e "${STY_YELLOW}${STY_BOLD}┌─ Warnings${STY_RST}"
    echo -e "${STY_YELLOW}│${STY_RST}"
    for warn in "${WARNINGS[@]}"; do
      echo -e "${STY_YELLOW}│${STY_RST}  ${STY_RED}⚠${STY_RST} ${warn}"
    done
    echo -e "${STY_YELLOW}│${STY_RST}"
    echo -e "${STY_YELLOW}└──────────────────────────────${STY_RST}"
    echo ""
  fi

  # First installs end on the reboot notice from ./setup (show_install_completion)
  if [[ "${IS_UPDATE}" == "true" ]]; then
    echo -e "${STY_CYAN}${STY_BOLD}┌─ Session Note${STY_RST}"
    echo -e "${STY_CYAN}│${STY_RST}"
    echo -e "${STY_CYAN}│${STY_RST}  Reload Niri or restart the session if the updated launcher bindings"
    echo -e "${STY_CYAN}│${STY_RST}  are not visible immediately."
    echo -e "${STY_CYAN}└──────────────────────────────${STY_RST}"
    echo ""
  fi

  # Key shortcuts (only show on install, not update)
  if [[ "${IS_UPDATE}" != "true" ]]; then
    echo -e "${STY_PURPLE}${STY_BOLD}┌─ Key Shortcuts${STY_RST}"
    echo -e "${STY_PURPLE}│${STY_RST}"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Super+Space ${STY_RST}     Search and overview"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Super+, ${STY_RST}         Settings"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Super+Shift+W ${STY_RST}   Switch between Material, Waffle and iRiS"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Super+V ${STY_RST}         Clipboard history"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Ctrl+Alt+T ${STY_RST}      Wallpapers"
    echo -e "${STY_PURPLE}│${STY_RST}  ${STY_INVERT} Super+/ ${STY_RST}         Every other shortcut"
    echo -e "${STY_PURPLE}│${STY_RST}"
    echo -e "${STY_PURPLE}└──────────────────────────────${STY_RST}"
    echo ""
  fi

  echo -e "${STY_FAINT}Backups saved to: ${BACKUP_DIR}${STY_RST}"
  echo -e "${STY_FAINT}Logs: inir logs${STY_RST}"
  echo ""

  if [[ "${IS_UPDATE}" == "true" ]]; then
    echo -e "${STY_GREEN}Done. Hot reload should kick in any second now.${STY_RST}"
    echo ""
  fi

fi  # end quiet check

# ./setup reads a non-zero return as this step failing: only an explicit return 1 above may give one.
return 0
