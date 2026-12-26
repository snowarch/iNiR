# Core functions for iNiR installer
# This is NOT a script for execution, but for loading functions

# shellcheck shell=bash

if [[ -f "${BASH_SOURCE[0]%/*}/cli-binary.sh" ]]; then
  source "${BASH_SOURCE[0]%/*}/cli-binary.sh"
fi


function try { "$@" || sleep 0; }

function v(){
  if ! ${quiet:-false}; then
    echo -e "  ${STY_FAINT}▶${STY_RST} ${STY_GREEN}$*${STY_RST}"
  fi
  local execute=true
  if $ask;then
    while true;do
      echo -e "${STY_BLUE}Execute? ${STY_RST}"
      echo "  y = Yes (default)"
      echo "  e = Exit now"
      echo "  s = Skip this command"
      echo "  yesforall = Yes and don't ask again"
      
      # Read with timeout (60s), default to Yes if timeout
      local p
      if read -t 60 -p "====> " p; then
        :
      else
        echo ""
        echo -e "${STY_YELLOW}Timeout reached, assuming Yes...${STY_RST}"
        p="y"
      fi
      
      case $p in
        [yY] | "") break ;;
        [eE]) echo -e "${STY_BLUE}Exiting...${STY_RST}" ;exit ;break ;;
        [sS]) echo -e "${STY_BLUE}Alright, skipping...${STY_RST}" ;execute=false ;break ;;
        "yesforall") ask=false ;break ;;
        *) echo -e "${STY_RED}Please enter [y/e/s/yesforall].${STY_RST}";;
      esac
    done
  fi
  if $execute;then x "$@";else
    if ! ${quiet:-false}; then
      echo -e "${STY_YELLOW}[$0]: Skipped \"$*\"${STY_RST}"
    fi
  fi
}

function x(){
  if "$@";then local cmdstatus=0;else local cmdstatus=1;fi
  
  # In non-interactive mode, fail immediately on error
  if ! $ask && [ $cmdstatus == 1 ]; then
     echo -e "${STY_RED}[$0]: Command \"${STY_GREEN}$*${STY_RED}\" failed in non-interactive mode. Exiting...${STY_RST}"
     exit 1
  fi

  while [ $cmdstatus == 1 ] ;do
    echo -e "${STY_RED}[$0]: Command \"${STY_GREEN}$*${STY_RED}\" has failed."
    echo -e "You may need to resolve the problem manually.${STY_RST}"
    echo "  r = Repeat this command (DEFAULT)"
    echo "  e = Exit now"
    echo "  i = Ignore this error and continue"
    
    local p
    if read -t 60 -p " [R/e/i]: " p; then
        :
    else
        echo ""
        echo -e "${STY_YELLOW}Timeout reached, exiting to be safe...${STY_RST}"
        p="e"
    fi

    case $p in
      [iI]) echo -e "${STY_BLUE}Alright, ignoring...${STY_RST}";cmdstatus=2;;
      [eE]) echo -e "${STY_BLUE}Exiting...${STY_RST}";break;;
      [rR] | "") echo -e "${STY_BLUE}Repeating...${STY_RST}"
         if "$@";then cmdstatus=0;else cmdstatus=1;fi
         ;;
      *) echo -e "${STY_BLUE}Repeating...${STY_RST}"
         if "$@";then cmdstatus=0;else cmdstatus=1;fi
         ;;
    esac
  done
  case $cmdstatus in
    0) ;;
    1) echo -e "${STY_RED}[$0]: Command \"${STY_GREEN}$*${STY_RED}\" failed. Exiting...${STY_RST}";exit 1;;
    2) echo -e "${STY_RED}[$0]: Command \"${STY_GREEN}$*${STY_RED}\" failed but ignored.${STY_RST}";;
  esac
}

function showfun(){
  if ! ${quiet:-false}; then
    echo -e "\n  ${STY_PURPLE}${STY_BOLD}❯${STY_RST} ${STY_BOLD}$1${STY_RST}"
  fi
}

function prevent_sudo_or_root(){
  case $(whoami) in
    root) echo -e "${STY_RED}[$0]: Do NOT run as root. Aborting...${STY_RST}";exit 1;;
  esac
}

# The inir binary's install wizard runs setup quietly and follows it through the
# descriptor in INIR_EVENTS_FD: one "kind<TAB>text" line per thing worth showing.
function inir_event() {
  [[ -n "${INIR_EVENTS_FD:-}" ]] || return 0
  local text="${2//$'\n'/ }"
  printf '%s\t%s\n' "$1" "${text//$'\t'/ }" >&"${INIR_EVENTS_FD}" 2>/dev/null || true
}

function log_info() {
  inir_event info "$1"
  if ! ${quiet:-false}; then
    echo -e "  ${STY_BLUE}→${STY_RST} $1"
  fi
}

function log_success() {
  inir_event ok "$1"
  if ! ${quiet:-false}; then
    echo -e "  ${STY_GREEN}✓${STY_RST} $1"
  fi
}

function log_warning() {
  inir_event warn "$1"
  echo -e "  ${STY_YELLOW}⚠${STY_RST} $1"
}

function log_error() {
  inir_event error "$1"
  echo -e "  ${STY_RED}✗${STY_RST} $1" >&2
}

# A file Home Manager (or any Nix tool) manages is a link into the read-only store: setup leaves it to its owner
nix_managed() { [[ -L "$1" && "$(readlink -f "$1")" == /nix/store/* ]]; }

# xdg_data_path SUBPATH: the first data dir holding it (XDG_DATA_HOME, then XDG_DATA_DIRS: the Nix profiles there,
# /usr/share everywhere); fails when none does
xdg_data_path() {
  local dir IFS=:
  for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share} /usr/share; do
    [[ -n "$dir" && -e "$dir/$1" ]] && { printf '%s/%s\n' "$dir" "$1"; return 0; }
  done
  return 1
}

# qt_plugin_on_path PLUGIN: a Qt plugin where Nix's Qt finds it: QT_PLUGIN_PATH, then each Nix profile (Home Manager
# sets no QT_PLUGIN_PATH; nixpkgs' Qt looks beside the profiles on PATH). Distros answer by package.
qt_plugin_on_path() {
  local dir IFS=:
  for dir in ${QT_PLUGIN_PATH:-} "$HOME/.nix-profile/lib/qt-6/plugins" "$HOME/.local/state/nix/profile/lib/qt-6/plugins" \
      "/etc/profiles/per-user/${USER:-}/lib/qt-6/plugins" /run/current-system/sw/lib/qt-6/plugins \
      /nix/var/nix/profiles/default/lib/qt-6/plugins; do
    [[ -n "$dir" && -e "$dir/$1" ]] && return 0
  done
  return 1
}

# kde_platform_theme_present: KDE's Qt platform theme (plasma-integration) is installed
kde_platform_theme_present() {
  xbps-query -p pkgver plasma-integration >/dev/null 2>&1 \
    || pacman -Q plasma-integration >/dev/null 2>&1 \
    || dpkg -l plasma-integration 2>/dev/null | grep -q '^ii' \
    || rpm -q plasma-integration >/dev/null 2>&1 \
    || [[ -f /usr/lib/qt6/plugins/platformthemes/KDEPlasmaPlatformTheme6.so ]] \
    || qt_plugin_on_path platformthemes/KDEPlasmaPlatformTheme6.so
}

# repair_qt_platform_theme: a Niri config setup left on the qt6ct fallback (no plasma-integration then) takes KDE's
# theme once it is there, as a fresh install would; never the other way. Sets INIR_QT_THEME_REPAIRED.
repair_qt_platform_theme() {
  local niri="${XDG_CONFIG_HOME:-$HOME/.config}/niri" f
  INIR_QT_THEME_REPAIRED=0
  for f in "$niri/config.d/40-environment.kdl" "$niri/config.kdl"; do
    [[ -f "$f" ]] && ! nix_managed "$f" && grep -q 'QT_QPA_PLATFORMTHEME "qt6ct"' "$f" || continue
    kde_platform_theme_present || return 0
    sed -i 's/QT_QPA_PLATFORMTHEME "qt6ct"/QT_QPA_PLATFORMTHEME "kde"/' "$f" || return 1
    INIR_QT_THEME_REPAIRED=1
  done
}

# awk_in_place FILE AWK_ARGS...: FILE takes awk's output when awk exits 0, written through a link with its mode kept;
# rc 1 when awk declined, 2 when the write failed
awk_in_place() {
  local file="$1" tmp rc=0
  shift
  tmp="$(mktemp "${TMPDIR:-/tmp}/inir-awk.XXXXXX")" || return 2
  if awk "$@" "$file" > "$tmp"; then cat "$tmp" > "$file" || rc=2; else rc=1; fi
  rm -f "$tmp"
  return "$rc"
}

# repair_java_awt_environment: the Niri and Umbriel environment setup wrote gets _JAVA_AWT_WM_NONREPARENTING, as a
# fresh install has it (Java AWT apps on xwayland-satellite draw blank windows without it): first in the block, so no
# brace or table end has to be found. Never twice, never where the person's config names it already. Sets
# INIR_JAVA_ENV_REPAIRED.
repair_java_awt_environment() {
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}" name=_JAVA_AWT_WM_NONREPARENTING f rc
  local why="Java (AWT/Swing) apps on xwayland-satellite draw blank windows without it."
  INIR_JAVA_ENV_REPAIRED=0

  # Niri: the file the launcher reads the environment from (_niri_app_environment_file, scripts/inir)
  f="$cfg/niri/config.d/40-environment.kdl"
  if [[ ! -f "$f" ]] || { [[ -f "$cfg/niri/config.kdl" ]] \
      && ! grep -Eq '^[[:space:]]*include[[:space:]]+"config\.d/40-environment\.kdl"[[:space:]]*(//.*)?$' "$cfg/niri/config.kdl"; }; then
    f="$cfg/niri/config.kdl"
  fi
  if [[ -f "$f" ]] && ! nix_managed "$f" && ! grep -qs "$name" "$cfg/niri/config.kdl" "$cfg/niri"/config.d/*.kdl; then
    rc=0
    awk_in_place "$f" -v c="    // $why" -v v="    $name \"1\"" '
      { print }
      !done && /^[[:space:]]*environment[[:space:]]*[{][[:space:]]*(\/\/.*)?$/ { print c; print v; print ""; done = 1 }
      END { exit !done }' || rc=$?
    [[ "$rc" -eq 2 ]] && return 1
    [[ "$rc" -eq 0 ]] && INIR_JAVA_ENV_REPAIRED=$((INIR_JAVA_ENV_REPAIRED + 1))
  fi

  # Umbriel: its 40-environment.toml, under the [environment] header
  f="$cfg/umbriel/config.d/40-environment.toml"
  if [[ -f "$f" ]] && ! nix_managed "$f" && ! grep -qs "$name" "$cfg/umbriel/config.toml" "$cfg/umbriel"/config.d/*.toml; then
    rc=0
    awk_in_place "$f" -v c="# $why" -v v="$name = \"1\"" '
      { print }
      !done && /^[[:space:]]*\[[[:space:]]*environment[[:space:]]*\][[:space:]]*(#.*)?$/ { print c; print v; done = 1 }
      END { exit !done }' || rc=$?
    [[ "$rc" -eq 2 ]] && return 1
    [[ "$rc" -eq 0 ]] && INIR_JAVA_ENV_REPAIRED=$((INIR_JAVA_ENV_REPAIRED + 1))
  fi
  return 0
}

# Generate rsync exclusions from the same policy used by package delivery and manifests.
# Resolve relative paths against the source checkout, not the copied directory's basename.
source "$(dirname "${BASH_SOURCE[0]}")/runtime-payload.sh"
# Keep user templates during upgrades. GTK CSS has a separate writer; remove
# only its output entries, not unrelated custom templates or metadata.
install_theming_templates() {
  nix_managed "$2" && return 0
  inir_native_cli setup-assets templates "$INIR_PAYLOAD_ROOT" "$1" "$2" "$INSTALLED_LISTFILE"
}

inir_rc_block() {
  inir_native_cli integration rc-block "$@"
}

# v2 ran its helpers in a Python venv; inir-accel runs them now. It goes once the installed shell never reads it
# (a rollback to v2 still does): an update calls this before touching anything and once the new shell loaded. The
# fish file and the rc lines only ever carried its path.
retire_python_venv() {
  local runtime="${II_TARGET:-${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/inir}"
  local fish="${XDG_CONFIG_HOME:-$HOME/.config}/fish/conf.d/inir-env.fish" rc
  [[ -e "$runtime/sdata/uv/requirements.txt" ]] && return 0
  rm -rf -- "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/.venv"
  if [[ -f "$fish" ]] && ! grep -qv -e '^#' -e '^$' -e '^set -gx INIR_VENV ' -e '^set -gx ILLOGICAL_IMPULSE_VIRTUAL_ENV ' "$fish"; then
    rm -f -- "$fish"
  fi
  for rc in bash zsh; do
    [[ -f "$HOME/.${rc}rc" ]] && grep -q '^export INIR_VENV=' "$HOME/.${rc}rc" && grep -qxF '# iNiR environment' "$HOME/.${rc}rc" \
      && write_inir_shell_env "$HOME/.${rc}rc" "$rc"
  done
  return 0
}

# Writes the iNiR environment block into a bash or zsh rc file.
write_inir_shell_env() {
  local rc_file="$1" shell_name="$2"
  sed -i '/iNiR-env.sh/d' "$rc_file" 2>/dev/null || true
  inir_rc_block set env "$rc_file" <<EOF
# Terminal colors (Material You from the wallpaper) and the prompt only where someone types: ssh commands, scp and
# scripts that read this file get clean output
case \$- in *i*)
  if [ -f ~/.local/state/quickshell/user/generated/terminal/sequences.txt ]; then
    cat ~/.local/state/quickshell/user/generated/terminal/sequences.txt
  fi
  # Starship prompt (fish is wired via config.fish; ${shell_name} needs its own init)
  if command -v starship >/dev/null 2>&1; then
    eval "\$(starship init ${shell_name})"
  fi
  ;;
esac
EOF
}

repair_legacy_niri_shell_startup() {
  INIR_LEGACY_NIRI_STARTUP_REPAIRED="$(inir_native_cli integration legacy-startup)"
}

# What v2 installs still carry, set right on every update and safe to repeat: the clipboard watcher on the
# deleted clipboard-store.py, borders that made self-drawn windows opaque, Waffle's own hide-city switch, and
# (only on the first update off v2, while its migrations.json is still there) the clock faded at Dimming 70.
repair_v2_leftovers() {
  INIR_V2_LEFTOVERS_REPAIRED=0
  local niri="${XDG_CONFIG_HOME:-$HOME/.config}/niri" conf state file rules line tmp accel dest shell
  # `inir completions install` linked into scripts/completions, which left the base: the binary writes its own.
  for dest in "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/inir" \
      "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions/_inir" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/fish/completions/inir.fish"; do
    [[ -L "$dest" && "$(readlink "$dest")" == */scripts/completions/inir.* ]] || continue
    case "$dest" in
      */bash-completion/*) shell=bash ;;
      */_inir) shell=zsh ;;
      *) shell=fish ;;
    esac
    rm -f "$dest"
    "${INIR_CLI:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/cli/inir}" completions install "$shell" >/dev/null 2>&1 || true
    ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
  done
  declare -F inir_config_file >/dev/null || source "${REPO_ROOT}/scripts/lib/config-path.sh"
  conf="$(inir_config_file)"
  state="$(inir_config_dir)/migrations.json"

  file="$niri/config.d/50-startup.kdl"
  if [[ -f "$file" ]] && grep -q 'scripts/clipboard-store\.py' "$file"; then
    sed -i 's|scripts/clipboard-store\.py|scripts/lib/accel-run clipboard-store|g' "$file" || return 1
    ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
  fi

  # Retired image watcher: keep existing owned startup files working across updates.
  for file in "$niri/config.d/50-startup.kdl" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/umbriel/config.d/50-startup.toml" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/config.d/50-startup.lua"; do
    if [[ -f "$file" ]] && grep -Fq '~/.config/quickshell/inir/scripts/clipboard-image-store.sh' "$file"; then
      sed -i 's|~/.config/quickshell/inir/scripts/clipboard-image-store.sh|inir __clipboard-image-store|g' "$file" || return 1
      ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
    fi
  done

  rules="$niri/config.d/30-window-rules.kdl"
  if [[ -f "$rules" ]] && ! grep -Eqs '^[[:space:]]*draw-border-with-background[[:space:]]' "$niri/config.kdl" "$niri"/config.d/*.kdl; then
    # the first window-rule with no match or exclude: the one every window takes
    line="$(awk '
      /^[[:space:]]*\/\// { next }
      /^[[:space:]]*window-rule[[:space:]]*\{[[:space:]]*$/ { start = NR; scoped = 0; next }
      start && /^[[:space:]]*(match|exclude)[[:space:]]/ { scoped = 1 }
      start && /^[[:space:]]*\}[[:space:]]*$/ { if (!scoped) { print start; exit } start = 0 }
    ' "$rules")"
    if [[ -n "$line" ]]; then
      sed -i "${line}a\\    draw-border-with-background false" "$rules" || return 1
      ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
    fi
  fi

  # the shell and its Settings window carry app id "inir-settings" (the welcome "inir") since 2.34: the rule that
  # opens Settings at two thirds matched only org.quickshell (Niri's KDL and Umbriel's TOML spell it differently)
  local old_id new_id
  for file in "$rules" "${XDG_CONFIG_HOME:-$HOME/.config}/umbriel/config.d/30-window-rules.toml"; do
    case "$file" in
      *.kdl) old_id='app-id=r#"^org\.quickshell$"# title="^' new_id='app-id=r#"^(inir|inir-settings|org\.quickshell)$"# title="^' ;;
      *) old_id='match.app_id = "^org\\.quickshell$"' new_id='match.app_id = "^(inir|inir-settings|org\\.quickshell)$"' ;;
    esac
    [[ -f "$file" ]] && grep -qF "$old_id" "$file" || continue
    OLD="$old_id" NEW="$new_id" perl -0pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$file" || return 1
    ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
  done

  # v2.33 floated picture-in-picture only for Firefox and Zen by app-id: Chromium browsers title it "Picture in
  # picture" and Brave gave it no app-id (#302). The block exactly as v2.33 wrote it becomes the title rule.
  if [[ -f "$rules" ]] && grep -qF 'match app-id=r#"firefox$"# title="^Picture-in-Picture$"' "$rules" \
      && ! grep -qF 'picture.in.picture' "$rules"; then
    perl -0pi -e 's{// Firefox / Zen: picture-in-picture window opens floating\.\nwindow-rule \{\n    match app-id=r#"firefox\$"# title="\^Picture-in-Picture\$"\n    open-floating true\n\}\nwindow-rule \{\n    match app-id=r#"zen\$"# title="\^Picture-in-Picture\$"\n    open-floating true\n\}}{// Picture-in-picture opens floating: Firefox and Zen title it "Picture-in-Picture", Chromium browsers\n// "Picture in picture" and, before Brave 1.96, with no app-id at all, so the title alone decides.\nwindow-rule {\n    match title=r#"(?i)^picture.in.picture\$"#\n    open-floating true\n}}' "$rules" || return 1
    grep -qF 'picture.in.picture' "$rules" && { ((INIR_V2_LEFTOVERS_REPAIRED++)) || true; }
  fi

  # the opt-in Super-tap daemon ran a python file from ~/.local/bin; inir-accel runs it now
  # (until accel is in place the old python keeps working, and the next update gets here)
  accel="${XDG_DATA_HOME:-$HOME/.local/share}/inir/accel/current/inir-accel"
  for file in "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/inir-super-overview.service" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/service/inir-super-overview/run"; do
    if [[ -x "$accel" && -f "$file" ]] && grep -q 'inir_super_overview_daemon\.py' "$file"; then
      line="$(printf '%s' "$accel" | sed 's/[&|\\]/\\&/g')"
      sed -i "s|/usr/bin/env python3 .*inir_super_overview_daemon\.py'\\?|'${line}' super-overview-daemon|" "$file" || return 1
      rm -f "$HOME/.local/bin/inir_super_overview_daemon.py"
      if [[ "$file" == *.service ]]; then
        systemctl --user daemon-reload >/dev/null 2>&1 && systemctl --user try-restart inir-super-overview.service >/dev/null 2>&1
      elif command -v sv >/dev/null 2>&1 && sv status "${file%/run}" 2>/dev/null | grep -q '^run:'; then
        sv restart "${file%/run}" >/dev/null 2>&1
      fi
      ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
    fi
  done

  if [[ -f "$conf" ]]; then
    # the state file is the only sign of a v2 clock; keep it until jq can run
    command -v jq >/dev/null 2>&1 || return 0
    tmp="${conf}.inir-repair.$$"
    if jq -e '.waffles.widgetsPanel | has("weatherHideLocation")' "$conf" >/dev/null 2>&1; then
      jq '(.waffles.widgetsPanel.weatherHideLocation == true) as $hidden
          | .weather.hideLocation = ((.weather.hideLocation // .bar.weather.hideLocation // false) or $hidden)
          | del(.waffles.widgetsPanel.weatherHideLocation)' "$conf" >"$tmp" && mv "$tmp" "$conf" || { rm -f "$tmp"; return 1; }
      ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
    fi
    if [[ -f "$state" ]] && ! grep -q '046-desktop-clock-full-strength' "$state" \
        && jq -e '.background.widgets.clock.dim == 70' "$conf" >/dev/null 2>&1; then
      jq '.background.widgets.clock.dim = 0' "$conf" >"$tmp" && mv "$tmp" "$conf" || { rm -f "$tmp"; return 1; }
      ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
    fi
    repair_v2_shipped_wallpapers || return 1
  fi
  rm -f "$state"
  return 0
}

# v2's welcome wizard set the wallpaper to a picture inside the shell's own files (assets/wallpapers/qs-niri.jpg), and
# those pictures left the base, as the factory ones do when they are renewed: each one the config still names goes to the
# person's wallpaper folder (their own copy there wins, then the installed file, then the checkout's history) and the
# config and the wallpaper state follow it. The update runs it before the payload sync too, so the old shell moves to
# the copy before its picture goes.
repair_v2_shipped_wallpapers() {
  command -v jq >/dev/null 2>&1 || return 0
  declare -F inir_config_file >/dev/null || source "${REPO_ROOT}/scripts/lib/config-path.sh"
  local conf pictures dir path name dest rel commit tmp
  local state="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/wallpaper/path.txt"
  conf="$(inir_config_file)"
  [[ -f "$conf" ]] || return 0
  tmp="${conf}.inir-repair.$$"
  pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
  [[ -n "$pictures" && "$pictures" == /* && "$pictures" != "$HOME" ]] || pictures="$HOME/Pictures"
  dir="$pictures/Wallpapers"
  while IFS= read -r path; do
    name="${path##*/}" dest="$dir/$name" rel="assets/wallpapers/${path##*/}"
    [[ -s "$path" && -s "$REPO_ROOT/$rel" ]] && continue
    if [[ ! -s "$dest" && -s "$path" ]]; then
      mkdir -p "$dir" && cp -- "$path" "$dest.tmp" && mv "$dest.tmp" "$dest" || { rm -f "$dest.tmp"; return 1; }
    elif [[ ! -s "$dest" ]]; then
      commit="$(git -C "$REPO_ROOT" rev-list -1 HEAD -- "$rel" 2>/dev/null || true)"
      [[ -n "$commit" ]] && git -C "$REPO_ROOT" cat-file -e "${commit}^:$rel" 2>/dev/null || continue
      mkdir -p "$dir" || return 1
      git -C "$REPO_ROOT" show "${commit}^:$rel" >"$dest.tmp" && mv "$dest.tmp" "$dest" || { rm -f "$dest.tmp"; return 1; }
    fi
    jq --arg from "$path" --arg to "$dest" 'walk(if type == "string" then (split($from) | join($to)) else . end)' \
      "$conf" >"$tmp" && mv "$tmp" "$conf" || { rm -f "$tmp"; return 1; }
    [[ -f "$state" && "$(<"$state")" == *"$path"* ]] && printf '%s' "$dest" >"$state"
    ((INIR_V2_LEFTOVERS_REPAIRED++)) || true
  done < <(grep -oE '(file://)?/[^"]*/quickshell/(inir|ii)/assets/wallpapers/[^"/]+' "$conf" | sed 's|^file://||' | sort -u)
  return 0
}

sync_user_desktop_integration_from_repo() {
  INIR_DESKTOP_INTEGRATION_CHANGED="$(inir_native_cli integration desktop-integration "$REPO_ROOT")"
}

function niri_can_resolve_launcher_dir(){
  local launcher_dir="$1"
  local niri_pid=""
  local niri_path=""

  command -v pgrep >/dev/null 2>&1 || return 1
  niri_pid="$(pgrep -xo niri 2>/dev/null || true)"
  [[ -n "$niri_pid" ]] || return 0
  [[ -r "/proc/${niri_pid}/environ" ]] || return 1

  niri_path="$(tr '\0' '\n' < "/proc/${niri_pid}/environ" \
    | sed -n 's/^PATH=//p' | head -1)"
  [[ -n "$niri_path" ]] || return 1

  case ":${niri_path}:" in
    *":${launcher_dir}:"*) return 0 ;;
    *) return 1 ;;
  esac
}

backup_clashing_targets() {
  inir_native_cli install-files backup-clashes "$1" "$2" "$3"
}

# Intelligent privilege escalation: sudo for terminal, pkexec for graphical/IPC mode
# Usage: elevate command [args...]
# Returns: exit code of the elevated command
function elevate() {
  if [[ -t 0 ]] && [[ -t 1 ]]; then
    # Interactive terminal available — use sudo
    sudo "$@"
  elif sudo -n true 2>/dev/null; then
    # No terminal but passwordless sudo works (automation, VM checkers)
    sudo "$@"
  elif command -v pkexec &>/dev/null; then
    # No terminal but pkexec available — use graphical auth dialog
    pkexec "$@"
  else
    # Fallback to sudo (will likely fail without terminal, but try anyway)
    sudo "$@"
  fi
}

# A fingerprint-only PAM stack must be installed in the system trust boundary.
# Existing administrator policy is never overwritten, and missing optional
# biometric support must not prevent password unlock or unattended updates.
function setup_fingerprint_pam() {
  command -v fprintd-list >/dev/null 2>&1 || return 0
  [[ -f /etc/pam.d/inir-fprintd ]] && return 0
  if ! can_elevate || ! elevate install -o root -g root -m 0644 "$REPO_ROOT/sdata/pam/inir-fprintd" /etc/pam.d/inir-fprintd; then
    log_warning "Fingerprint PAM service not installed; password unlock remains available. Run setup again with system authorization."
  fi
  return 0
}

# Check if we can elevate privileges (either via terminal sudo or pkexec)
# Returns: 0 if elevation is possible, 1 otherwise
function can_elevate() {
  if [[ -t 0 ]] && [[ -t 1 ]]; then
    return 0  # Terminal available for sudo
  elif sudo -n true 2>/dev/null; then
    return 0  # Passwordless sudo available (automation)
  elif command -v pkexec &>/dev/null && [[ -n "$DISPLAY" || -n "$WAYLAND_DISPLAY" ]]; then
    return 0  # Graphical session with pkexec available
  else
    return 1  # No way to elevate
  fi
}

inir_user_service_is_masked() {
  local service_path="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/inir.service"
  local state

  if [[ -L "$service_path" ]] && [[ "$(readlink -f "$service_path" 2>/dev/null || true)" == "/dev/null" ]]; then
    return 0
  fi

  has_usable_systemd_user_manager || return 1
  state="$(systemctl --user is-enabled inir.service 2>/dev/null || true)"
  [[ "$state" == "masked" || "$state" == "masked-runtime" ]]
}

repair_legacy_quickshell_malloc_environment() {
  local conf="${XDG_CONFIG_HOME:-$HOME/.config}/environment.d/quickshell-mem.conf"
  local repaired=0

  INIR_LEGACY_MALLOC_ENV_REPAIRED=0
  INIR_LEGACY_MALLOC_ENV_CURRENT_PROCESS=0

  if [[ -f "$conf" ]] && grep -Eq \
      '^[[:space:]]*MALLOC_ARENA_MAX=2[[:space:]]*$|^[[:space:]]*MALLOC_MMAP_THRESHOLD_=131072[[:space:]]*$' \
      "$conf" 2>/dev/null; then
    local tmp="${conf}.inir-repair.$$"

    local filter_rc=0
    grep -Ev \
        '^[[:space:]]*MALLOC_ARENA_MAX=2[[:space:]]*$|^[[:space:]]*MALLOC_MMAP_THRESHOLD_=131072[[:space:]]*$|^# Quickshell/iNiR memory optimization[[:space:]]*$|^# Prevents glibc malloc arenas from retaining freed wallpaper textures\.[[:space:]]*$|^# See: scripts/quickshell-env\.sh for details\.[[:space:]]*$' \
        "$conf" > "$tmp" || filter_rc=$?
    # grep returns 1 when every line matched the removal filter. That is the
    # expected "delete the now-empty legacy file" case, not a read/filter error.
    if [[ "$filter_rc" -gt 1 ]]; then
      rm -f "$tmp"
      return 1
    fi

    if grep -q '[^[:space:]]' "$tmp" 2>/dev/null; then
      mv "$tmp" "$conf"
    else
      rm -f "$tmp" "$conf"
    fi
    ((repaired++)) || true
  fi

  # The environment.d file can already be gone while the user manager still
  # carries values imported earlier in the login session.  Cleanup must not be
  # gated on finding the file or Doctor reports success while future services
  # keep inheriting the retired allocator policy.
  if [[ "${MALLOC_ARENA_MAX:-}" == "2" ]]; then
    unset MALLOC_ARENA_MAX
    INIR_LEGACY_MALLOC_ENV_CURRENT_PROCESS=1
    ((repaired++)) || true
  fi
  if [[ "${MALLOC_MMAP_THRESHOLD_:-}" == "131072" ]]; then
    unset MALLOC_MMAP_THRESHOLD_
    INIR_LEGACY_MALLOC_ENV_CURRENT_PROCESS=1
    ((repaired++)) || true
  fi

  if has_usable_systemd_user_manager; then
    local manager_env=""
    manager_env="$(systemctl --user show-environment 2>/dev/null || true)"
    if grep -qx 'MALLOC_ARENA_MAX=2' <<< "$manager_env"; then
      if systemctl --user unset-environment MALLOC_ARENA_MAX >/dev/null 2>&1; then
        ((repaired++)) || true
      fi
    fi
    if grep -qx 'MALLOC_MMAP_THRESHOLD_=131072' <<< "$manager_env"; then
      if systemctl --user unset-environment MALLOC_MMAP_THRESHOLD_ >/dev/null 2>&1; then
        ((repaired++)) || true
      fi
    fi
  fi

  INIR_LEGACY_MALLOC_ENV_REPAIRED=$repaired
  return 0
}

# A systemctl binary alone does not prove the user manager is usable. The socket exists only while the manager
# runs: a probe that times out is a busy manager, still systemd. Reading it as runit would move a systemd host
# to runsvdir and strip its import-environment line.
# Render the repo-copy unit consistently for installation and rollback.
function render_inir_user_service() {
    local asset="$1" launcher="$2"
    launcher="${launcher//\\/\\\\}"
    launcher="${launcher//&/\\&}"
    launcher="${launcher//|/\\|}"
    sed -e "s|^ExecStart=.*|ExecStart=${launcher} run --session|" \
        -e "s|^ExecStopPost=-.*|ExecStopPost=-${launcher} cleanup-orphans|" "$asset"
}

function has_usable_systemd_user_manager() {
  [[ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/systemd/private" ]] || return 1
  timeout 3s systemctl --user show-environment >/dev/null 2>&1
  local rc=$?
  [[ $rc -eq 0 || $rc -eq 124 ]]
}

has_active_turnstile() {
  local service_path="${INIR_TURNSTILED_SERVICE_PATH:-/var/service/turnstiled}"
  [[ -e "$service_path" ]] || return 1
  if command -v sv >/dev/null 2>&1 && sv status "$service_path" 2>/dev/null | grep -q '^run:'; then
    return 0
  fi
  pgrep -x turnstiled >/dev/null 2>&1
}

inir_supervisor() {
  if has_usable_systemd_user_manager; then
    printf 'systemd\n'
  elif has_active_turnstile; then
    printf 'turnstile\n'
  else
    printf 'runsvdir\n'
  fi
}

# elogind's runit service mounts /run/user before starting it, but D-Bus can start elogind first: that later mount
# hides every /run/user/<uid> and logins hang on turnstile. Mounted at stage 1, the order stops mattering.
ensure_void_elogind_mounts() {
  [[ "${OS_GROUP_ID:-}" == void && -d /etc/runit/core-services && -e /etc/sv/elogind ]] || return 0
  local target=/etc/runit/core-services/90-inir-elogind.sh tmp rc
  tmp=$(mktemp) || return 1
  cat >"$tmp" <<'EOF'
# iNiR: the mounts elogind's runit service makes, done before any service can start elogind through D-Bus
mkdir -p /sys/fs/cgroup/elogind
mountpoint -q /sys/fs/cgroup/elogind || mount -t cgroup -o none,name=elogind cgroup /sys/fs/cgroup/elogind
for _inir_d in /run/systemd /run/user; do
  mountpoint -q "$_inir_d" || { mkdir -p "$_inir_d" && mount -t tmpfs -o nosuid,nodev,noexec,mode=0755 none "$_inir_d"; }
done
unset _inir_d
EOF
  if cmp -s "$tmp" "$target"; then rm -f "$tmp"; return 0; fi
  elevate install -Dm644 "$tmp" "$target"; rc=$?
  rm -f "$tmp"; return $rc
}

configure_void_ydotool_uinput() {
  [[ "${OS_GROUP_ID:-}" == void && "${INSTALL_TOOLKIT:-true}" == true ]] || return 0
  command -v ydotoold >/dev/null 2>&1 || return 0

  local module_conf=/etc/modules-load.d/inir-ydotool.conf
  local udev_rule=/etc/udev/rules.d/80-inir-ydotool.rules
  local rule='KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"'
  if [[ "$(cat "$module_conf" 2>/dev/null)" == uinput ]] \
      && grep -Fxq "$rule" "$udev_rule" 2>/dev/null \
      && [[ -c /dev/uinput ]] \
      && [[ "$(stat -c %G /dev/uinput 2>/dev/null)" == input ]] \
      && [[ "$(stat -c %a /dev/uinput 2>/dev/null)" == 660 ]]; then
    log_success "ydotool uinput permissions already configured"
    return 0
  fi

  if [[ "${ask:-true}" != true ]] \
      || tui_confirm "Configure uinput permissions for ydotool?" "yes"; then
    USE_ELEVATE="${USE_ELEVATE:-false}" inir_native_cli setup-services uinput
    return
  fi

  log_info "Configure ydotool with: echo uinput | sudo tee /etc/modules-load.d/inir-ydotool.conf"
  log_info "Then add a udev rule granting group input mode 0660 on /dev/uinput and load the uinput module"
}

# Never replace another enabled display manager.
configure_void_sddm_service() {
  [[ "${OS_GROUP_ID:-}" == void ]] || return 0

  local service_dir="${INIR_SDDM_SERVICE_DIR:-/etc/sv/sddm}"
  local service_root="${INIR_RUNIT_SERVICE_ROOT:-/var/service}"
  local service_link="${service_root}/sddm"
  local niri_session_entry="${INIR_NIRI_SESSION_ENTRY:-/usr/share/wayland-sessions/niri.desktop}"
  local dbus_system_socket="${INIR_DBUS_SYSTEM_SOCKET:-/run/dbus/system_bus_socket}"
  local dm competitor attempt
  local dbus_ready=false

  if [[ ! -d "$service_dir" ]]; then
    log_warning "SDDM service directory missing (${service_dir}); reinstall the sddm package"
    return 1
  fi

  if [[ ! -f "$niri_session_entry" ]] \
      || ! grep -Eq '^Exec=.*/niri[[:space:]]+--session([[:space:]]|$)' "$niri_session_entry"; then
    log_warning "Niri display-manager session entry is missing or invalid (${niri_session_entry})"
    return 1
  fi

  if [[ ! -L "${service_root}/dbus" ]]; then
    log_warning "D-Bus runit service is not enabled; refusing to enable SDDM"
    log_info "Enable the Void session services first, then retry ./setup install"
    return 1
  fi

  if [[ -S "$dbus_system_socket" ]]; then
    dbus_ready=true
  elif command -v sv >/dev/null 2>&1; then
    for attempt in 1 2 3; do
      if sv status "${service_root}/dbus" 2>/dev/null | grep -q '^run:'; then
        dbus_ready=true
        break
      fi
      sleep 1
    done
  fi
  if [[ "$dbus_ready" != true ]]; then
    log_warning "D-Bus system bus is not reachable; refusing to enable SDDM"
    return 1
  fi

  if [[ -L "$service_link" ]] \
      && [[ "$(readlink -f "$service_link" 2>/dev/null)" == "$(readlink -f "$service_dir" 2>/dev/null)" ]]; then
    log_success "SDDM runit service already enabled"
    return 0
  fi

  if [[ -e "$service_link" || -L "$service_link" ]]; then
    log_warning "Existing ${service_link} is not the packaged SDDM service; leaving it unchanged"
    return 0
  fi

  for dm in gdm lightdm lxdm greetd xdm; do
    competitor="${service_root}/${dm}"
    if [[ -e "$competitor" || -L "$competitor" ]]; then
      log_warning "Competing display manager detected (${dm}); skipping SDDM activation"
      log_info "Disable ${competitor} first if you want SDDM to own graphical login"
      return 0
    fi
  done

  if [[ "${ask:-true}" == true ]]; then
    if ! tui_confirm "Enable SDDM display manager?" "yes"; then
      log_info "SDDM left disabled; start Niri manually with: niri --session"
      log_info "Enable later with: sudo ln -s ${service_dir} ${service_link}"
      return 0
    fi
  elif [[ "${assume_yes:-false}" != true ]]; then
    log_info "SDDM left disabled in non-interactive mode"
    log_info "Enable later with: sudo ln -s ${service_dir} ${service_link}"
    return 0
  fi

  USE_ELEVATE="${USE_ELEVATE:-false}" inir_native_cli setup-services void-sddm
}

# Migrate network ownership atomically so failed activation can restore the previous services.
configure_void_networkmanager_service() {
  [[ "${OS_GROUP_ID:-}" == void ]] || return 0

  local service_dir="${INIR_NETWORKMANAGER_SERVICE_DIR:-/etc/sv/NetworkManager}"
  local service_root="${INIR_RUNIT_SERVICE_ROOT:-/var/service}"
  local service_link="${service_root}/NetworkManager"
  local competitor link index
  local networkmanager_enabled=false
  local -a competitors=(dhcpcd wpa_supplicant wicd)
  local -a enabled_links=()
  local -a enabled_targets=()

  if [[ ! -d "$service_dir" ]]; then
    log_warning "NetworkManager service directory missing (${service_dir}); reinstall the NetworkManager package"
    return 1
  fi
  if [[ ! -d "$service_root" ]]; then
    log_warning "Void runit service root is missing (${service_root})"
    return 1
  fi

  if [[ -L "$service_link" ]] \
      && [[ "$(readlink -f "$service_link" 2>/dev/null)" == "$(readlink -f "$service_dir" 2>/dev/null)" ]]; then
    networkmanager_enabled=true
  elif [[ -e "$service_link" || -L "$service_link" ]]; then
    log_warning "Existing ${service_link} is not the packaged NetworkManager service; leaving it unchanged"
    return 1
  fi

  for competitor in "${competitors[@]}"; do
    link="${service_root}/${competitor}"
    if [[ -L "$link" ]]; then
      enabled_links+=("$link")
      enabled_targets+=("$(readlink "$link")")
    fi
  done

  if [[ "$networkmanager_enabled" == true && ${#enabled_links[@]} -eq 0 ]]; then
    log_success "NetworkManager runit service already enabled"
    return 0
  fi

  if [[ ${#enabled_links[@]} -gt 0 ]]; then
    if [[ "${ask:-true}" != true && "${assume_yes:-false}" != true ]]; then
      log_info "NetworkManager migration left unchanged in non-interactive mode"
      log_info "Disable dhcpcd/wpa_supplicant/wicd and enable NetworkManager when a brief network interruption is acceptable"
      return 0
    fi
    if [[ "${ask:-true}" == true ]]; then
      log_warning "Switching network managers may briefly interrupt connectivity"
      if ! tui_confirm "Replace enabled dhcpcd/wpa_supplicant/wicd services with NetworkManager?" "yes"; then
        log_info "Existing Void network services left unchanged"
        return 0
      fi
    fi

  elif [[ "$networkmanager_enabled" != true ]]; then
    if [[ "${ask:-true}" != true && "${assume_yes:-false}" != true ]]; then
      log_info "NetworkManager left disabled in non-interactive mode"
      log_info "Enable later with: sudo ln -s ${service_dir} ${service_link}"
      return 0
    fi
    if [[ "${ask:-true}" == true ]] && ! tui_confirm "Enable NetworkManager system service?" "yes"; then
      log_info "NetworkManager left disabled"
      return 0
    fi
  fi

  local -a approved=()
  for index in "${!enabled_links[@]}"; do
    approved+=("${enabled_links[$index]}" "${enabled_targets[$index]}")
  done
  USE_ELEVATE="${USE_ELEVATE:-false}" inir_native_cli setup-services void-network "${approved[@]}"
}

# Install only iNiR-owned service files; never replace a local WARP service.
configure_void_warp_service() {
  [[ "${OS_GROUP_ID:-}" == void ]] || return 0
  [[ -x /usr/local/bin/warp-svc ]] || return 0
  local rc=0
  inir_native_cli void-warp service check || rc=$?
  [[ $rc == 10 ]] || return "$rc"
  if [[ "${ask:-true}" != true ]] || tui_confirm "Enable Cloudflare WARP system service?" "yes"; then
    inir_native_cli void-warp service enable || return 1
  fi
}

reconcile_inir_supervisor() {
  inir_native_cli setup-supervisor "$(inir_supervisor)" "${OS_GROUP_ID:-}" "${INSTALL_TOOLKIT:-true}"
}
