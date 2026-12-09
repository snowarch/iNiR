#!/usr/bin/env bash
set -euo pipefail
#
# Supports both package names: "pear-desktop" (AUR) and "youtube-music" (CachyOS).
# They are the same Electron app — auto-detected at runtime.
#
# Port 9223 avoids conflict with Spotify/Spicetify which uses 9222.
#
# Called from: scripts/colors/applycolor.sh (color pipeline)

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/module-runtime.sh"
COLOR_MODULE_ID="pear-desktop"
native_target "$@"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
PEAR_CONFIG_DIR="$XDG_CONFIG_HOME/YouTube Music"
PEAR_CONFIG_FILE="$PEAR_CONFIG_DIR/config.json"

GENERATED_CSS="$STATE_DIR/user/generated/pear-desktop-theme.css"
PEAR_LITERALS_CSS="$SCRIPT_DIR/templates/pear-desktop-literals.css"
PEAR_FINISH_CSS="$SCRIPT_DIR/templates/pear-desktop-finish.css"
COLORS_JSON="$STATE_DIR/user/generated/app-palette.json"
[[ -f "$COLORS_JSON" ]] || COLORS_JSON="$STATE_DIR/user/generated/palette.json"
[[ -f "$COLORS_JSON" ]] || COLORS_JSON="$STATE_DIR/user/generated/colors.json"
CDP_PORT=9223

# --- Package detection ---
# Pear Desktop and YouTube Music are the same Electron app (th-ch/youtube-music
# renamed to pear-devs/pear-desktop). CachyOS ships "youtube-music", AUR ships
# "pear-desktop". They conflict — only one can be installed. Detect which.

PEAR_BINARY=""
PEAR_ASAR_PATTERN=""

detect_package() {
  if command -v pear-desktop &>/dev/null; then
    PEAR_BINARY="pear-desktop"
    PEAR_ASAR_PATTERN="pear-desktop/app.asar"
  elif command -v youtube-music &>/dev/null; then
    PEAR_BINARY="youtube-music"
    PEAR_ASAR_PATTERN="youtube-music/app.asar"
  elif [[ -d "$PEAR_CONFIG_DIR" ]]; then
    # No binary on PATH but the app's config is here (an AppImage): themed through that config; the DevTools flag stays alone without a known launcher.
    PEAR_ASAR_PATTERN="(pear-desktop|youtube-music)/app\.asar"
  else
    return 1
  fi
  return 0
}

# Pear inserts this file once at load (webContents.insertCSS) and the live update appends a <style> over it,
# so every value here must be able to lose to the next one: same selectors, no rule outside them.

read_hex() {
  local token="$1" fallback="${2:-#000000}"
  local hex
  hex=$(jq -r ".${token} // empty" "$COLORS_JSON" 2>/dev/null) || true
  if [[ -n "$hex" ]]; then
    printf '%s' "$hex"
  else
    printf '%s' "$fallback"
  fi
}

generate_css_from_colors_json() {
  local bg surface raised popup fg subtext border accent on_accent accent_container on_accent_container error selection

  bg=$(read_hex 'app_background // .surface' "#121318")
  surface=$(read_hex 'app_surface // .surface_container_low' "#1a1b20")
  raised=$(read_hex 'app_surface_elevated // .surface_container' "#1e1f25")
  popup=$(read_hex 'app_surface_popup // .surface_container_high' "#292a2f")
  fg=$(read_hex 'app_foreground // .on_surface' "#e3e2e9")
  subtext=$(read_hex 'app_subtext // .on_surface_variant' "#c5c6d0")
  border=$(read_hex 'app_border_subtle // .outline_variant' "#44464f")
  accent=$(read_hex 'app_accent // .primary' "#b2c5ff")
  on_accent=$(read_hex 'app_on_accent // .on_primary' "#182e60")
  accent_container=$(read_hex 'app_accent_container // .primary_container' "#304578")
  on_accent_container=$(read_hex on_primary_container "#dae2ff")
  error=$(read_hex error "#ffb4ab")
  selection=$(read_hex 'app_selection // .secondary_container' "#404659")

  local mode
  mode="$(theme_mode)"
  sed \
    -e "s/\${bg}/$bg/g" \
    -e "s/\${surface}/$surface/g" \
    -e "s/\${raised}/$raised/g" \
    -e "s/\${popup}/$popup/g" \
    -e "s/\${fg}/$fg/g" \
    -e "s/\${subtext}/$subtext/g" \
    -e "s/\${border}/$border/g" \
    -e "s/\${accent}/$accent/g" \
    -e "s/\${on_accent}/$on_accent/g" \
    -e "s/\${accent_container}/$accent_container/g" \
    -e "s/\${on_accent_container}/$on_accent_container/g" \
    -e "s/\${error}/$error/g" \
    -e "s/\${selection}/$selection/g" \
    -e "s/\${mode}/$mode/g" \
    "$SCRIPT_DIR/templates/pear-desktop.css"
  [[ -f "$PEAR_LITERALS_CSS" ]] && cat "$PEAR_LITERALS_CSS"
  cat "$SCRIPT_DIR/templates/pear-desktop-chips.css"
  local font
  font="$(shell_font_family)"
  printf '\n:root { --inir-font: "%s"; }\n' "${font:-Roboto}"
  [[ -f "$PEAR_FINISH_CSS" ]] && cat "$PEAR_FINISH_CSS"
  return 0
}

# --- Config registration ---

register_theme_in_config() {
  local css_path="$1"

  [[ -d "$PEAR_CONFIG_DIR" ]] || {
    log_module "config dir not found — app not installed?"
    return 1
  }

  # Create config.json if missing
  [[ -f "$PEAR_CONFIG_FILE" ]] || echo '{}' > "$PEAR_CONFIG_FILE"

  # Check if our theme is already registered
  if jq -e --arg p "$css_path" '.options.themes // [] | index($p) != null' "$PEAR_CONFIG_FILE" >/dev/null 2>&1; then
    return 0
  fi

  # Add theme to themes array
  local tmp
  tmp=$(mktemp)
  if jq --arg p "$css_path" '.options.themes = ((.options.themes // []) + [$p] | unique)' "$PEAR_CONFIG_FILE" > "$tmp" 2>/dev/null; then
    mv "$tmp" "$PEAR_CONFIG_FILE"
    log_module "registered theme CSS in pear-desktop config"
  else
    rm -f "$tmp"
    log_module "failed to update pear-desktop config"
    return 1
  fi
}

# The Arch wrapper appends ~/.config/pear-flags.conf to every launch (menu, tray, autostart, terminal),
# so the port goes there. Other packages get a user .desktop override of the entry that runs the binary.

PEAR_FLAGS_FILE="$XDG_CONFIG_HOME/pear-flags.conf"

ensure_cdp_flag() {
  [[ -n "$PEAR_BINARY" ]] || return 0
  local flag="--remote-debugging-port=$CDP_PORT" launcher
  launcher="$(command -v "$PEAR_BINARY" 2>/dev/null || true)"

  if [[ -n "$launcher" ]] && grep -qs 'pear-flags.conf' "$launcher"; then
    if append_line_once "$PEAR_FLAGS_FILE" "$flag"; then
      log_module "added $flag to $PEAR_FLAGS_FILE (live theme updates from the next launch)"
    fi
    return 0
  fi

  local user_apps="$HOME/.local/share/applications" system_desktop="" candidate override
  for candidate in /usr/share/applications/*.desktop; do
    [[ -f "$candidate" ]] || continue
    if grep -qE "^Exec=(/usr/bin/)?${PEAR_BINARY}( |$)" "$candidate"; then
      system_desktop="$candidate"
      break
    fi
  done
  [[ -n "$system_desktop" ]] || return 0
  override="$user_apps/$(basename "$system_desktop")"
  if [[ -f "$override" ]] && grep -q -- "$flag" "$override" 2>/dev/null; then
    return 0
  fi
  mkdir -p "$user_apps"
  sed -E "s|^Exec=((/usr/bin/)?${PEAR_BINARY})|Exec=\\1 $flag|" "$system_desktop" > "$override"
  log_module "created $(basename "$override") override with $flag"
}

# --- Live reload via CDP ---

inject_css_cdp() {
  local css_file="$1"
  local result

  # Check if pear-desktop is running with CDP enabled
  if ! curl -s --connect-timeout 1 "http://127.0.0.1:${CDP_PORT}/json" >/dev/null 2>&1; then
    return 1
  fi

  result="$("$SCRIPT_DIR/../lib/accel-run" pear-css-inject "$css_file" --port "$CDP_PORT" 2>/dev/null)" || return 1
  if [[ "$result" == "injected" ]]; then
    log_module "injected CSS via CDP (live update)"
  else
    log_module "live CSS already current"
  fi
  return 0
}

reload_pear() {
  local css_file="$1"

  # Try CDP injection first (instant, no flicker)
  if inject_css_cdp "$css_file"; then
    return 0
  fi

  # CDP unavailable — check if app is running at all
  if ! pgrep -f "$PEAR_ASAR_PATTERN" >/dev/null 2>&1; then
    log_module "pear-desktop not running"
    return 0
  fi

  # App is running but without CDP — CSS is deployed to config and will apply on next launch.
  # Never kill and restart the app: the user perceives it as the app crashing.
  log_module "CDP unavailable — CSS registered in config, will apply on next app launch"
}

# --- Main ---

main() {
  local enabled
  enabled=$(config_bool '.appearance.wallpaperTheming.enablePearDesktop' true)
  [[ "$enabled" == 'true' ]] || {
    log_module "disabled in config"
    exit 0
  }

  # Detect which package is installed (youtube-music or pear-desktop)
  if ! detect_package; then
    log_module "pear-desktop / youtube-music not installed — skipping"
    exit 0
  fi
  log_module "detected package: ${PEAR_BINARY:-an install without a binary on PATH (AppImage)}"

  # Generate CSS from generated palette
  local css_file="$GENERATED_CSS"
  if [[ ! -f "$COLORS_JSON" ]]; then
    log_module "no generated palette — skipping"
    exit 0
  fi
  command -v jq &>/dev/null || { log_module "jq not installed — skipping"; exit 0; }
  ensure_generated_dirs
  if generate_css_from_colors_json | write_if_changed "$css_file"; then
    log_module "generated CSS: $css_file"
  fi

  # Register theme in pear-desktop config (for disk-based loading on next app start)
  register_theme_in_config "$css_file" || true

  ensure_cdp_flag

  # Reload app with new CSS (CDP injection or restart)
  reload_pear "$css_file"

  log_module "done"
}

main "$@"
