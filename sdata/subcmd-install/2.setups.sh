# System setup for iNiR
# This script is meant to be sourced.

# shellcheck shell=bash

tui_title "System Setup"

#####################################################################################
# User groups
#####################################################################################
function setup_user_groups(){
  tui_info "Setting up user groups..."

  local required_groups group_changed=false result
  result=$(USE_ELEVATE="${USE_ELEVATE:-false}" inir_native_cli setup-groups "${OS_GROUP_ID:-}" "${INSTALL_TOOLKIT:-true}") || return
  IFS=$'\t' read -r required_groups group_changed <<< "$result"
  [[ -n "$required_groups" && "$group_changed" =~ ^(true|false)$ ]] || return 1

  if [[ "$group_changed" == true ]]; then
    if [[ "${OS_GROUP_ID:-}" == void ]]; then
      INIR_REBOOT_REASONS+=("Your user joined ${required_groups//,/, }: Void session, network, Bluetooth and input access need the new group membership")
    else
      INIR_REBOOT_REASONS+=("Your user joined video, i2c and input: brightness, keyboard lights and the on-screen keyboard need it")
    fi
  fi

  log_success "User added to ${required_groups//,/, } groups"
  log_warning "Group changes require logout/login to take effect"
}

#####################################################################################
# Systemd services
#####################################################################################
_setup_service() {
  USE_ELEVATE="${USE_ELEVATE:-false}" inir_native_cli setup-services "$@"
}

function setup_systemd_services(){
  tui_info "Setting up systemd services..."

  if [[ "${OS_GROUP_ID:-}" == void ]]; then
    tui_info "Setting up Void runit session services..."
    if ! command -v sv >/dev/null 2>&1; then
      log_warning "runit 'sv' not found, skipping Void service setup"
      return 0
    fi
    if [[ "${assume_yes:-false}" == true ]] \
        || { [[ "${ask:-true}" == true ]] && tui_confirm "Enable Void session services (dbus, elogind, polkitd, turnstiled)?" "yes"; }; then
      if _setup_service void-session; then
        log_success "Void session services enabled"
      else
        log_warning "Could not enable all Void session services"
        return 1
      fi
    else
      log_info "Enable Void session services with: sudo ln -s /etc/sv/{dbus,elogind,polkitd,turnstiled} /var/service/"
    fi
    if [[ -f /etc/turnstile/turnstiled.conf ]]; then
      if [[ "${assume_yes:-false}" == true ]] \
          || { [[ "${ask:-true}" == true ]] && tui_confirm "Set turnstile manage_rundir=no for elogind?" "yes"; }; then
        if _setup_service turnstile; then
          log_success "Turnstile configured to use elogind's runtime directory"
        else
          log_warning "Could not configure turnstile for elogind"
          return 1
        fi
      else
        log_warning "Turnstile still manages /run/user; set manage_rundir = no for elogind"
      fi
    fi
    # NetworkManager activation is intentionally deferred until the installer
    # has finished. Replacing Void's base dhcpcd/wpa_supplicant services can
    # briefly interrupt the connection that is still needed during setup.
    # Power Profiles is a base UI capability; Quickshell talks to its system
    # D-Bus service directly, so Void needs the packaged runit service active.
    if [[ ! -d /etc/sv/power-profiles-daemon ]]; then
      log_warning "Power Profiles service directory missing (/etc/sv/power-profiles-daemon); reinstall power-profiles-daemon"
    elif [[ "${assume_yes:-false}" == true ]] \
        || { [[ "${ask:-true}" == true ]] && tui_confirm "Enable power-profiles-daemon system service?" "yes"; }; then
      if _setup_service power-profiles-daemon; then
        log_success "Power Profiles service enabled"
      else
        log_warning "Could not enable power-profiles-daemon"
        return 1
      fi
    else
      log_info "Enable Power Profiles with: sudo ln -s /etc/sv/power-profiles-daemon /var/service/"
    fi
    # Bluetooth toolkit provider: enable bluetoothd via runit with confirmation.
    if ${INSTALL_TOOLKIT:-true}; then
      if [[ -d /etc/sv/bluetoothd ]]; then
        if [[ "${assume_yes:-false}" == true ]] \
            || { [[ "${ask:-true}" == true ]] && tui_confirm "Enable Bluetooth (bluetoothd) system service?" "yes"; }; then
          if _setup_service bluetoothd; then
            log_success "Bluetooth service enabled"
          else
            log_warning "Could not enable Bluetooth service"
            return 1
          fi
        else
          log_info "Enable Bluetooth with: sudo ln -s /etc/sv/bluetoothd /var/service/"
        fi
      else
        log_warning "Bluetooth service directory missing (/etc/sv/bluetoothd); reinstall the bluez package"
      fi
      # ydotool is optional (toolkit): a missing permission is a warning, and inir doctor repairs it later.
      configure_void_ydotool_uinput || log_warning "ydotool can't type yet; inir doctor sets up /dev/uinput once udev runs"
    fi
    return 0
  fi
  
  # Check if systemd is available
  if ! command -v systemctl &>/dev/null || [[ ! -d /run/systemd/system ]]; then
    log_warning "systemd not available, skipping service setup"
    log_info "If using a non-systemd init (runit, openrc, etc.), configure services manually"
    return 0
  fi
  
  local user_manager=false
  has_usable_systemd_user_manager && user_manager=true
  _setup_service systemd "$user_manager" || return

  # SDDM display manager. A machine without a login screen gets SDDM. One that already has another
  # (GDM, plasmalogin...) keeps it: only a first install asks, and the answer defaults to keeping it.
  if command -v sddm &>/dev/null && ! systemctl is-enabled sddm.service &>/dev/null; then
    local current_dm="" take_over=false
    if [[ -L /etc/systemd/system/display-manager.service ]]; then
      current_dm=$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null | xargs basename 2>/dev/null || true)
    fi
    if [[ -z "$current_dm" || "$current_dm" == "sddm.service" ]]; then
      take_over=true
    elif [[ "$ask" != "false" && ! -f "${FIRSTRUN_FILE}" ]] \
        && tui_confirm "Use SDDM as your login screen instead of ${current_dm%.service}?" "no"; then
      take_over=true
    else
      log_info "Keeping ${current_dm%.service} as your login screen (SDDM can be chosen later in ./setup extras)"
    fi

    if [[ "$take_over" == true ]]; then
      _setup_service sddm "$current_dm" || return
      log_success "SDDM service enabled"
      INIR_REBOOT_REASONS+=("SDDM is your login screen now${current_dm:+, instead of ${current_dm%.service}}")
      return 0
    fi
  fi

  log_success "Services configured"
}

#####################################################################################
# Super-tap daemon (tap Super key to toggle overview)
#####################################################################################
setup_super_daemon() {
  inir_native_cli setup-super enable "$(inir_supervisor)" "$REPO_ROOT"
}

disable_super_daemon_if_present() {
  inir_native_cli setup-super disable "$(inir_supervisor)" "$REPO_ROOT"
}

#####################################################################################
# GTK/KDE settings
#####################################################################################
setup_desktop_settings() {
  tui_info "Applying desktop settings..."
  inir_native_cli setup-desktop "$REPO_ROOT" || return
  log_success "Desktop settings applied"
}

#####################################################################################
# Battery and power helpers without a password
#####################################################################################
# Root-owned helpers, each with a polkit action that lets the active session run it: one sets the charge thresholds,
# the other the GPU clock and CPU turbo for the battery saver. Laptops only, and each only where its files exist;
# without them the thresholds ask for a password and the saver leaves the GPU and turbo alone.
function setup_power_helpers(){
  local dir bat=false thresholds=false limits=false
  for dir in /sys/class/power_supply/*; do
    [[ "$(cat "$dir/type" 2>/dev/null)" == Battery ]] || continue
    bat=true
    [[ -f "$dir/charge_control_end_threshold" || -f "$dir/charge_stop_threshold" ]] && thresholds=true
  done
  [[ "$bat" == true ]] || return 0
  compgen -G "/sys/class/drm/card[0-9]*/gt_max_freq_mhz" >/dev/null \
    || compgen -G "/sys/class/drm/card[0-9]*/device/tile[0-9]*/gt[0-9]*/freq0/max_freq" >/dev/null \
    || [[ -f /sys/devices/system/cpu/intel_pstate/no_turbo || -f /sys/devices/system/cpu/cpufreq/boost ]] \
    && limits=true

  local -a pairs=()
  [[ "$thresholds" == true ]] && pairs+=("scripts/battery/inir-battery-thresholds:sdata/system/battery/org.inir.battery.policy")
  [[ "$limits" == true ]] && pairs+=("scripts/power/inir-power-limits:sdata/system/power/org.inir.power.policy")
  local pair helper policy current=true
  for pair in "${pairs[@]}"; do
    helper="${pair%%:*}" policy="${pair#*:}"
    cmp -s "${REPO_ROOT}/$helper" "/usr/local/libexec/${helper##*/}" \
      && cmp -s "${REPO_ROOT}/$policy" "/usr/share/polkit-1/actions/${policy##*/}" || current=false
  done
  [[ "${#pairs[@]}" -gt 0 && "$current" == false ]] || return 0

  if [[ "${assume_yes:-false}" != true ]] \
      && ! { [[ "${ask:-true}" == true ]] && tui_confirm "Let iNiR set the charge limit, GPU clock and CPU turbo without a password?" "yes"; }; then
    log_info "These will ask for a password, or stay as they are; run ./setup install again to change that"
    return 0
  fi
  for pair in "${pairs[@]}"; do
    helper="${pair%%:*}" policy="${pair#*:}"
    pkg_sudo install -D -m 0755 "${REPO_ROOT}/$helper" "/usr/local/libexec/${helper##*/}" || return 1
    pkg_sudo install -D -m 0644 "${REPO_ROOT}/$policy" "/usr/share/polkit-1/actions/${policy##*/}" || return 1
  done
  log_success "Battery and power settings can change without a password"
}

#####################################################################################
# Run setups
#####################################################################################
# a package's groups and system services belong to it (Nix: the NixOS module)
if ! is_packaged_setup; then
  showfun setup_user_groups
  v setup_user_groups

  showfun setup_systemd_services
  v setup_systemd_services

  showfun setup_power_helpers
  v setup_power_helpers
fi

showfun setup_desktop_settings
v setup_desktop_settings

# Super-tap daemon (legacy - optional)
# Disabled by default in favor of Mod+Space ii overview.
# To install anyway, set II_ENABLE_SUPER_DAEMON=1 in the environment.
if [[ "${II_ENABLE_SUPER_DAEMON:-0}" == "1" ]]; then
  showfun setup_super_daemon
  v setup_super_daemon
else
  v disable_super_daemon_if_present
fi

# NOTE: SDDM theme setup is in 3.files.sh AFTER the theming templates are deployed.
# NOTE: On Void, SDDM activation is offered by run_install only after all install
# tasks complete because linking a runit service starts it immediately.
