#!/usr/bin/env bash
#
# apply-spicetify-theme.sh - Generate and apply Spicetify color scheme
# from iNiR Material colors using custom theme with live updates.
#
# Design:
# - Always regenerate theme files (color.ini, user.css bridge) from the
#   current matugen palette.
# - Sync the generated user.css directly into the live xpui install so the
#   running client and the next launch use the same colors.
# - If the live install is not patched yet, fall back to `spicetify -n apply`
#   so disk state is updated without opening Spotify.
# - This script never starts/opens Spotify itself.
#
# Reads: app-palette.json first, then palette.json/colors.json fallback
# Writes: ~/.config/spicetify/Themes/Inir/{color.ini,user.css}
#         ~/.config/spicetify/Themes/InirTUI/{color.ini,user.css}

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/module-runtime.sh"
COLOR_MODULE_ID="spicetify"
native_target "$@"

# ─── Configuration ─────────────────────────────────────────────────────────────

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_DIR="$XDG_STATE_HOME/quickshell"
PALETTE_JSON="$STATE_DIR/user/generated/palette.json"
APP_PALETTE_JSON="$STATE_DIR/user/generated/app-palette.json"
COLORS_JSON="$STATE_DIR/user/generated/colors.json"
LOG_FILE="$STATE_DIR/user/generated/spicetify_theme.log"

THEME_NAME="Inir"
TUI_THEME_NAME="InirTUI"
SCHEME_NAME="matugen"
TEXT_CSS_URL="https://raw.githubusercontent.com/spicetify/spicetify-themes/master/text/user.css"
REQUESTED_THEME=""
INIR_FINISH_CSS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/templates/spotify-finish.css"
TUI_FINISH_CSS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/templates/spotify-tui-finish.css"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/config-path.sh"
ACCEL_RUN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/accel-run"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --theme)
      REQUESTED_THEME="${2:-}"
      shift 2
      ;;
    *)
      shift
      ;;
  esac
done

# Global associative array for colors
declare -A COLORS
declare -A SPICE_COLORS

# ─── Setup directories and logging ─────────────────────────────────────────────

mkdir -p "$STATE_DIR/user/generated" 2>/dev/null || true

if ! touch "$LOG_FILE" 2>/dev/null; then
  LOG_FILE="/tmp/spicetify_theme_$$.log"
  touch "$LOG_FILE" 2>/dev/null || LOG_FILE="/dev/null"
fi

log() {
  local timestamp
  timestamp=$(date '+%H:%M:%S')
  printf "[%s] [spicetify] %s\n" "$timestamp" "$*" >> "$LOG_FILE"
}

# ─── Helper functions ───────────────────────────────────────────────────────────

strip_hash() {
  local color="${1#\#}"
  echo "${color,,}"
}

# Convert a #rrggbb hex color to "r,g,b" decimal string for CSS rgba() calls
hex_to_rgb() {
  local hex="${1#\#}"
  hex="${hex,,}"
  local r g b
  r=$((16#${hex:0:2}))
  g=$((16#${hex:2:2}))
  b=$((16#${hex:4:2}))
  echo "$r,$g,$b"
}

get_spicetify_config_path() {
  local config_path="${SPICETIFY_CONFIG_PATH:-$XDG_CONFIG_HOME/spicetify/config-xpui.ini}"
  local cmd_config
  if cmd_config=$(spicetify -c 2>/dev/null) && [[ -n "$cmd_config" ]]; then
    config_path="$cmd_config"
  fi
  echo "$config_path"
}

get_spotify_xpui_dir() {
  local root path
  # spotify_path from [Setting] the way configparser reads it: any case, `=` or `:`, trimmed.
  root="$(awk '
    /^[ \t]*\[/ { s = $0; gsub(/^[ \t]*\[|\][ \t\r]*$/, "", s); in_setting = (s == "Setting"); next }
    in_setting && match($0, /[=:]/) {
      k = substr($0, 1, RSTART - 1); v = substr($0, RSTART + 1)
      gsub(/^[ \t]+|[ \t\r]+$/, "", k); gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      if (tolower(k) == "spotify_path") { print v; exit }
    }' "$1" 2>/dev/null)" || return 0
  [[ -n "$root" ]] || return 0
  [[ "$root" == "~" || "$root" == "~/"* ]] && root="$HOME${root:1}"
  root="${root%/}"
  for path in "$root/Apps/xpui" "$root/xpui"; do
    if [[ -f "$path/index.html" ]]; then
      printf '%s\n' "$path"
      return 0
    fi
  done
}

is_live_install_patched() {
  local xpui_dir="$1"
  local index_html="$xpui_dir/index.html"
  [[ -f "$index_html" ]] || return 1
  grep -q "helper/spicetifyWrapper.js" "$index_html" && grep -q "class='userCSS' href='user.css'" "$index_html"
}

get_debugger_port() {
  pgrep -af 'spotify.*remote-debugging-port=' 2>/dev/null | sed -n 's/.*--remote-debugging-port=\([0-9]\+\).*/\1/p' | head -n1 || true
}

reload_running_spotify() {
  "$ACCEL_RUN" spicetify-reload "$1"
}

is_process_running() {
  pgrep -x "$1" >/dev/null 2>&1
}

# ─── Color extraction ───────────────────────────────────────────────────────────

read_colors() {
  local color_source="$APP_PALETTE_JSON"
  [[ -f "$color_source" ]] || color_source="$PALETTE_JSON"
  [[ -f "$color_source" ]] || color_source="$COLORS_JSON"

  if [[ ! -f "$color_source" ]]; then
    log "palette/colors JSON not found at $APP_PALETTE_JSON, $PALETTE_JSON, or $COLORS_JSON"
    return 1
  fi

  if ! command -v jq &>/dev/null; then
    log "jq not available"
    return 1
  fi

  COLORS[primary]=$(jq -r '.app_accent // .primary // "#8caaee"' "$color_source")
  COLORS[on_primary]=$(jq -r '.app_on_accent // .on_primary // "#1e3a5f"' "$color_source")
  COLORS[on_primary_container]=$(jq -r '.app_on_selection // .on_primary_container // "#dce0e8"' "$color_source")
  COLORS[on_surface]=$(jq -r '.app_foreground // .on_surface // "#dce0e8"' "$color_source")
  COLORS[on_surface_variant]=$(jq -r '.app_subtext // .on_surface_variant // "#a6adc8"' "$color_source")
  COLORS[surface]=$(jq -r '.app_background // .surface // "#1e1e2e"' "$color_source")
  COLORS[surface_variant]=$(jq -r '.app_surface_elevated // .surface_variant // "#45475a"' "$color_source")
  COLORS[surface_container_low]=$(jq -r '.app_sidebar_bg // .app_surface // .surface_container_low // "#181825"' "$color_source")
  COLORS[surface_container]=$(jq -r '.app_surface // .surface_container // "#313244"' "$color_source")
  COLORS[surface_container_high]=$(jq -r '.app_card_bg // .app_surface_elevated // .surface_container_high // "#45475a"' "$color_source")
  COLORS[surface_container_highest]=$(jq -r '.app_surface_popup // .app_thumbnail_bg // .surface_container_highest // "#494d64"' "$color_source")
  COLORS[primary_container]=$(jq -r '.app_selection // .primary_container // "#313244"' "$color_source")
  COLORS[secondary]=$(jq -r '.secondary // "#89b4fa"' "$color_source")
  COLORS[secondary_container]=$(jq -r '.app_selection_hover // .secondary_container // "#3d4c6b"' "$color_source")
  COLORS[tertiary]=$(jq -r '.tertiary // "#94e2d5"' "$color_source")
  COLORS[outline]=$(jq -r '.app_border // .outline // "#585b70"' "$color_source")
  COLORS[outline_variant]=$(jq -r '.app_border_subtle // .outline_variant // "#45475a"' "$color_source")
  COLORS[error]=$(jq -r '.error // "#f38ba8"' "$color_source")
  COLORS[shadow]=$(jq -r '.shadow // "#000000"' "$color_source")
}

derive_spicetify_colors() {
  SPICE_COLORS[text]="${COLORS[on_surface]}"
  SPICE_COLORS[subtext]="${COLORS[on_surface_variant]}"
  SPICE_COLORS[main]="${COLORS[surface]}"
  SPICE_COLORS[sidebar]="${COLORS[surface_container_low]}"
  SPICE_COLORS[player]="${COLORS[surface_container]}"
  SPICE_COLORS[card]="${COLORS[surface_container_high]}"
  SPICE_COLORS[popup]="${COLORS[surface_container_highest]}"
  SPICE_COLORS[selection_hover]="${COLORS[secondary_container]}"
  SPICE_COLORS[accent]="${COLORS[primary]}"
  SPICE_COLORS[disabled]="${COLORS[outline_variant]}"
  SPICE_COLORS[border]="${COLORS[outline]}"
  SPICE_COLORS[notification]="${COLORS[tertiary]}"
  SPICE_COLORS[error]="${COLORS[error]}"
  SPICE_COLORS[shadow]="${COLORS[shadow]}"
  local key value
  for key in "${!COLORS[@]}"; do
    value=$(strip_hash "${COLORS[$key]}")
    printf -v "hex_$key" '%s' "$value"
    value=$(hex_to_rgb "${COLORS[$key]}")
    printf -v "rgb_$key" '%s' "$value"
  done
}

# ─── Theme generation ───────────────────────────────────────────────────────────

generate_color_ini() {
  local color_file="$1"

  render_color_template "$SCRIPT_DIR/templates/spotify-colors.ini" > "$color_file"
}

generate_tui_color_ini() {
  local color_file="$1"

  render_color_template "$SCRIPT_DIR/templates/spotify-tui-colors.ini" > "$color_file"
}

regenerate_user_css_bridge() {
  local css_file="$1"

  [[ -f "$css_file" ]] || return 0

  # ── Derive bridge values from matugen palette ─────────────────────────────
  # main-secondary / highlight: elevated surface layers for clear hierarchy
  local main_secondary="${COLORS[surface_container]}"
  local main_elevated="${COLORS[surface_container_high]}"
  local highlight="${COLORS[surface_container_high]}"
  local highlight_elevated="${COLORS[surface_container_highest]}"
  # nav-active uses an explicit container+on-container pair for readability
  local nav_active="${COLORS[primary_container]}"
  local nav_active_text="${COLORS[on_primary_container]}"
  local playback_bar="${COLORS[on_surface_variant]}"
  local play_button="${COLORS[primary]}"
  local play_button_active="${COLORS[secondary_container]}"
  local button_secondary="${COLORS[on_surface_variant]}"
  local spice_hover="rgba($(hex_to_rgb "${COLORS[primary]}"), 0.10)"
  local spice_active="rgba($(hex_to_rgb "${COLORS[primary]}"), 0.18)"
  local spice_border="${COLORS[outline_variant]}"

  # ── Build the bridge block ────────────────────────────────────────────────
  local bridge_block
  bridge_block="$(render_color_template "$SCRIPT_DIR/templates/spotify-bridge.css")"

  # ── Replace only the bridge block in user.css (keep everything else) ──────
  # Every copy goes (stale duplicates from older runs too) and one fresh block
  # lands at the end, so these variables win the cascade.
  "$ACCEL_RUN" spicetify-block "$css_file" bridge "$bridge_block"

  log "CSS variable bridge regenerated from current palette"
}

regenerate_playback_controls_fix() {
  local css_file="$1"

  [[ -f "$css_file" ]] || return 0

  local playback_rgb
  playback_rgb="$(hex_to_rgb "${COLORS[on_surface_variant]}")"

  local playback_block
  playback_block="$(render_color_template "$SCRIPT_DIR/templates/spotify-playback.css")"

  "$ACCEL_RUN" spicetify-block "$css_file" playback "$playback_block"

  log "Playback controls fix regenerated from current palette"
}

write_inir_user_css() {
  local css_file="$1" font
  font="$(grep -s '^gtk-font-name=' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" | head -n1)"
  font="${font#gtk-font-name=}"
  font="$(sed -E 's/[[:space:]]+[0-9]+(\.[0-9]+)?$//' <<<"$font")"
  font="${font//\"/}"
  {
    printf '/* iNiR for Spotify. Generated from the shell; edits are overwritten. */\n'
    printf ':root { --inir-font: "%s"; }\n' "${font:-Inter}"
    cat "$INIR_FINISH_CSS"
  } > "$css_file"
}

download_text_css() {
  local css_file="$1"
  # Older iNiR TUI revisions appended the Sleek palette bridge to text. Refresh
  # those files once from upstream so the text theme owns its complete CSS again.
  if [[ ! -f "$css_file" ]] || grep -q 'iNiR CSS variable bridge' "$css_file"; then
    log "Downloading current text theme CSS..."
    if curl -L --fail --create-dirs -o "$css_file" "$TEXT_CSS_URL" 2>/dev/null; then
      log "Downloaded current text base CSS"
    else
      log "Warning: Failed to download text base CSS"
      return 1
    fi
  fi
}

regenerate_tui_color_bridge() {
  local css_file="$1"
  [[ -f "$css_file" ]] || return 0

  local color_block
  color_block="$(render_color_template "$SCRIPT_DIR/templates/spotify-tui-colors.css")"

  "$ACCEL_RUN" spicetify-block "$css_file" colors "$color_block"

  log "TUI color bridge regenerated from current palette"
}

regenerate_tui_overrides() {
  local css_file="$1"
  [[ -f "$css_file" ]] || return 0

  local mono_font
  mono_font=$(jq -r '.appearance.typography.monospaceFont // empty' "$(inir_config_dir)/config.json" 2>/dev/null) || true
  mono_font="${mono_font:-JetBrainsMono Nerd Font}"
  local tui_block
  local tui_finish
  tui_finish="$(cat "$TUI_FINISH_CSS" 2>/dev/null)"
  tui_block="$(render_color_template "$SCRIPT_DIR/templates/spotify-tui-overrides.css")"

  "$ACCEL_RUN" spicetify-block "$css_file" tui "$tui_block"

  log "TUI overrides regenerated"
}

# ─── Spicetify operations ──────────────────────────────────────────────────────

CDP_PORT=8976

# Live updates need Spotify's DevTools port. The Arch wrapper appends ~/.config/spotify-flags.conf to every
# launch (menu, tray, autostart, terminal); elsewhere a user .desktop override carries it from the menu.
ensure_spotify_cdp_flag() {
  local flag="--remote-debugging-port=$CDP_PORT" launcher flags_file="$XDG_CONFIG_HOME/spotify-flags.conf"
  launcher="$(command -v spotify 2>/dev/null || true)"
  if [[ -n "$launcher" ]] && grep -qs 'spotify-flags.conf' "$launcher"; then
    if ! grep -qsxF -- "$flag" "$flags_file"; then
      mkdir -p "$(dirname "$flags_file")"
      # On a line of its own even when the file ends without a newline
      [[ -s "$flags_file" && -n "$(tail -c1 "$flags_file")" ]] && printf '\n' >> "$flags_file"
      printf '%s\n' "$flag" >> "$flags_file"
      log "Added $flag to $flags_file"
    fi
  fi

  local user_apps="$HOME/.local/share/applications"
  local override="$user_apps/spotify.desktop"
  local system_desktop="/usr/share/applications/spotify.desktop"

  # Already has the port? Skip.
  if [[ -f "$override" ]] && grep -q "remote-debugging-port=$CDP_PORT" "$override" 2>/dev/null; then
    return 0
  fi

  [[ -f "$system_desktop" ]] || return 0
  mkdir -p "$user_apps" 2>/dev/null || return 0

  sed -e "s|^Exec=spotify|Exec=spotify --remote-debugging-port=$CDP_PORT|" \
    -e 's|^TryExec=.*|TryExec=spotify|' "$system_desktop" > "$override"
  log "Created Spotify desktop override with CDP port $CDP_PORT"
}

# Spicetify rewrites its config on every `config` call: only when a value differs.
spicetify_config_set() {
  local config_file="$1"; shift
  local key value current changed=()
  while [[ $# -ge 2 ]]; do
    key="$1" value="$2"; shift 2
    current="$(awk -F'= *' -v k="$key" '$1 ~ "^"k"[[:space:]]*$" {print $2; exit}' "$config_file" 2>/dev/null | xargs)"
    [[ "$current" == "$value" ]] || changed+=("$key" "$value")
  done
  [[ ${#changed[@]} -eq 0 ]] && return 0
  spicetify config "${changed[@]}" >> "$LOG_FILE" 2>&1 || true
}

configure_spicetify() {
  local theme_dir="$1"
  local tui_theme_dir="$2"
  local active_theme="$3"
  local color_file="$theme_dir/color.ini"
  local user_css="$theme_dir/user.css"
  local tui_color_file="$tui_theme_dir/color.ini"
  local tui_user_css="$tui_theme_dir/user.css"

  mkdir -p "$theme_dir" "$tui_theme_dir" 2>/dev/null || return 1

  # Read the palette first so COLORS array is populated for both steps
  read_colors || return 1
  derive_spicetify_colors

  write_inir_user_css "$user_css"
  # Write user.css bridge FIRST so the live xpui sync always ships the full
  # variable set in a single file copy.
  regenerate_user_css_bridge "$user_css"
  regenerate_playback_controls_fix "$user_css"
  generate_color_ini "$color_file" || return 1

  download_text_css "$tui_user_css"
  regenerate_tui_color_bridge "$tui_user_css"
  regenerate_tui_overrides "$tui_user_css"
  generate_tui_color_ini "$tui_color_file" || return 1

  spicetify_config_set "$(get_spicetify_config_path)" inject_css 1 replace_colors 1 \
    current_theme "$active_theme" color_scheme "$SCHEME_NAME"
}

apply_spicetify_theme() {
  local apply_out
  if apply_out=$(spicetify -n apply 2>&1); then
    printf "%s\n" "$apply_out" >> "$LOG_FILE" 2>&1
    return 0
  fi

  printf "%s\n" "$apply_out" >> "$LOG_FILE" 2>&1

  if printf "%s" "$apply_out" | grep -Eqi "backup|cannot find backup"; then
    log "Running spicetify -n backup apply..."
    local backup_out
    if backup_out=$(spicetify -n backup apply 2>&1); then
      printf "%s\n" "$backup_out" >> "$LOG_FILE" 2>&1
      return 0
    fi
    printf "%s\n" "$backup_out" >> "$LOG_FILE" 2>&1
    return 1
  fi

  return 1
}
# 0: copied, 1: no install, 2: the live copy already matches (the running client needs nothing).
sync_live_user_css() {
  local user_css="$1"
  local xpui_dir="$2"
  local live_user_css="$xpui_dir/user.css"
  [[ -d "$xpui_dir" ]] || return 1
  cmp -s "$user_css" "$live_user_css" && return 2
  cp "$user_css" "$live_user_css"
}

find_spicetify_wrapper_source() {
  local candidate base

  # setup/spotify.sh builds this asset for source-built Spicetify packages that
  # omit it. This theme script does not build dependencies; it only preserves a
  # working patched Spotify bundle across later theme reapplies.
  if [[ -s "/opt/spicetify-cli/jsHelper/spicetifyWrapper.js" ]]; then
    printf '%s\n' "/opt/spicetify-cli/jsHelper/spicetifyWrapper.js"
    return 0
  fi

  for base in "$HOME/.cache/paru/clone/spicetify-cli" "$HOME/.cache/yay/spicetify-cli"; do
    [[ -d "$base" ]] || continue
    candidate="$(
      find "$base" -maxdepth 5 -type f -path '*/jsHelper/spicetifyWrapper.js' -print 2>/dev/null \
        | sort -Vr \
        | head -n1
    )"
    if [[ -s "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
}

sync_spicetify_wrapper() {
  local xpui_dir="$1"
  local index_html="$xpui_dir/index.html"
  local live_wrapper="$xpui_dir/helper/spicetifyWrapper.js"

  [[ -f "$index_html" ]] || return 1
  grep -q "helper/spicetifyWrapper.js" "$index_html" || return 0
  [[ -s "$live_wrapper" ]] && return 0

  local wrapper_source=""
  wrapper_source="$(find_spicetify_wrapper_source || true)"

  if [[ -z "$wrapper_source" ]]; then
    log "spicetifyWrapper.js is missing; run setup-spotify or pnpm build:wrapper in the Spicetify source tree"
    return 1
  fi

  mkdir -p "$xpui_dir/helper"
  cp "$wrapper_source" "$live_wrapper"
  log "Synced missing spicetifyWrapper.js from $wrapper_source"
}

# ─── Main logic ────────────────────────────────────────────────────────────────

main() {
  if ! command -v spicetify &>/dev/null; then
    log "spicetify not installed, skipping"
    exit 0
  fi

  local spicetify_config
  spicetify_config=$(get_spicetify_config_path)
  local spicetify_root
  spicetify_root="$(dirname "$spicetify_config")"
  local theme_dir="$spicetify_root/Themes/$THEME_NAME"
  local tui_theme_dir="$spicetify_root/Themes/$TUI_THEME_NAME"
  local active_theme="$THEME_NAME"
  if [[ "$REQUESTED_THEME" == "$TUI_THEME_NAME" || "$REQUESTED_THEME" == "$THEME_NAME" ]]; then
    active_theme="$REQUESTED_THEME"
  elif [[ -f "$spicetify_config" ]]; then
    local configured_theme
    configured_theme="$(awk -F'= *' '/^current_theme[[:space:]]*=/{print $2; exit}' "$spicetify_config" | xargs)"
    [[ "$configured_theme" == "$TUI_THEME_NAME" ]] && active_theme="$TUI_THEME_NAME"
  fi
  local active_theme_dir="$theme_dir"
  [[ "$active_theme" == "$TUI_THEME_NAME" ]] && active_theme_dir="$tui_theme_dir"
  local xpui_dir
  xpui_dir="$(get_spotify_xpui_dir "$spicetify_config")"

  configure_spicetify "$theme_dir" "$tui_theme_dir" "$active_theme" || {
    log "Failed to configure spicetify"
    exit 1
  }

  # Ensure Spotify launches with CDP for live reload on next start
  ensure_spotify_cdp_flag

  local spotify_running=false
  is_process_running "spotify" && spotify_running=true

  if [[ -n "$xpui_dir" ]]; then
    sync_spicetify_wrapper "$xpui_dir" || true
  fi

  if [[ -n "$xpui_dir" ]] && is_live_install_patched "$xpui_dir"; then
    local sync_status=0
    sync_live_user_css "$active_theme_dir/user.css" "$xpui_dir" || sync_status=$?
    if [[ "$sync_status" -eq 2 ]]; then
      log "Spotify theme unchanged - client left alone"
      exit 0
    fi
    if [[ "$sync_status" -eq 0 ]]; then
      log "Synced live Spotify user.css"
      if $spotify_running; then
        local debugger_port
        debugger_port="$(get_debugger_port)"
        if [[ -n "$debugger_port" ]] && reload_running_spotify "$debugger_port"; then
          log "Spotify live theme reloaded without restart"
          exit 0
        fi
        log "Live user.css synced; debugger reload unavailable"
        exit 0
      fi
      log "Spotify not running - live user.css synced for next launch"
      exit 0
    fi
  fi

  if ! apply_spicetify_theme; then
    log "spicetify -n apply failed; theme files written but install was not patched"
    exit 1
  fi

  xpui_dir="$(get_spotify_xpui_dir "$spicetify_config")"
  if [[ -n "$xpui_dir" ]]; then
    sync_spicetify_wrapper "$xpui_dir" || true
  fi

  # Some spicetify versions launch Spotify as a side effect despite -n.
  # Kill it if it wasn't running before we called apply.
  if ! $spotify_running && is_process_running "spotify"; then
    pkill -x spotify 2>/dev/null || true
    log "Killed Spotify spawned as side effect of spicetify apply"
  fi

  if ! $spotify_running; then
    log "Spotify not running - theme applied to bundle for next launch"
    exit 0
  fi

  if [[ -n "$xpui_dir" ]] && is_live_install_patched "$xpui_dir"; then
    sync_live_user_css "$active_theme_dir/user.css" "$xpui_dir" || true
    local debugger_port
    debugger_port="$(get_debugger_port)"
    if [[ -n "$debugger_port" ]] && reload_running_spotify "$debugger_port"; then
      log "Spotify live theme reloaded after no-restart apply"
      exit 0
    fi
  fi

  log "Spotify running - disk theme updated without restart"

  exit 0
}

main "$@"
