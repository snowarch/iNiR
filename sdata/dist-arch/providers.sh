# shellcheck shell=bash
# Arch providers. Arch builds nothing; the inir binary needs from bash an AUR helper before AUR packages and the
# power profiles daemon, which depends on what the machine already has. Definitions only, no top-level code.

provider_power-profiles() {
  power_profiles_wanted || return 0
  local flags="--needed"
  ${ask:-true} || flags="$flags --noconfirm"
  command -v powerprofilesctl &>/dev/null || pkg_sudo pacman -S $flags power-profiles-daemon || return 1
  power_profiles_enable power-profiles-daemon.service
}

provider_aur-helper() {
  ensure_aur_helper
}
