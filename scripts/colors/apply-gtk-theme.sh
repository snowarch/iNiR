#!/usr/bin/env bash
set -euo pipefail
# Apply Qt/KDE/GTK theme colors from iNiR's generated palette contract.
# Generates:
#   - GTK3 and GTK4/libadwaita CSS overrides
#   - kdeglobals (KDE/Qt app colors for Dolphin, etc.)
#   - Darkly.colors (Qt style color scheme)
#   - Pywalfox colors (Firefox theming)
#   - Vesktop/Discord theme (if enabled)
#   - qt5ct/qt6ct color scheme config
# Prefers palette.json and falls back to colors.json for compatibility.

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
PALETTE_JSON="$XDG_STATE_HOME/quickshell/user/generated/palette.json"
APP_PALETTE_JSON="$XDG_STATE_HOME/quickshell/user/generated/app-palette.json"
COLORS_JSON="$XDG_STATE_HOME/quickshell/user/generated/colors.json"
KDEGLOBALS="$XDG_CONFIG_HOME/kdeglobals"
DARKLY_COLORS="$XDG_DATA_HOME/color-schemes/Darkly.colors"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_LOCK="$XDG_STATE_HOME/quickshell/user/generated/app-theme.lock"
mkdir -p "$(dirname "$THEME_LOCK")"
exec 9>"$THEME_LOCK"
if ! flock -w 15 9; then
    echo "[apply-gtk-theme] timed out waiting for another theme application"
    exit 1
fi

# shellcheck source=scripts/lib/config-path.sh
source "$SCRIPT_DIR/../lib/config-path.sh"
source "$SCRIPT_DIR/lib/gtk-outputs.sh"
SHELL_CONFIG_FILE="$(inir_config_file)"

# Internal repair path: never rewrite Qt, Pywalfox, or other app targets.
repair_gtk=false
if [[ "${1:-}" == --repair-gtk ]]; then
    repair_gtk=true
    shift
fi

# Read config options
enable_apps_shell="true"
enable_qt_apps="true"
if [[ -f "$SHELL_CONFIG_FILE" ]] && command -v jq &>/dev/null; then
    # `// true` would turn an explicit false into true: only a missing key is on
    enable_apps_shell=$(jq -r '.appearance.wallpaperTheming.enableAppsAndShell != false' "$SHELL_CONFIG_FILE")
    enable_qt_apps=$(jq -r '.appearance.wallpaperTheming.enableQtApps != false' "$SHELL_CONFIG_FILE")
fi

if [[ "$repair_gtk" == true ]]; then enable_qt_apps=false; fi

# Exit only when both shell/GTK and Qt app theming are disabled
if [[ "$enable_apps_shell" == "false" && "$enable_qt_apps" == "false" ]]; then
    exit 0
fi

# Read colors from the explicit palette contract first, then fall back to colors.json
COLOR_SOURCE="$APP_PALETTE_JSON"
if [[ ! -f "$COLOR_SOURCE" ]]; then
    COLOR_SOURCE="$PALETTE_JSON"
fi
if [[ ! -f "$COLOR_SOURCE" ]]; then
    COLOR_SOURCE="$COLORS_JSON"
fi

if [[ ! -f "$COLOR_SOURCE" ]] || ! command -v jq &>/dev/null; then
    echo "[apply-gtk-theme] palette/colors JSON not found or jq missing, skipping"
    [[ "$repair_gtk" == false ]] || exit 1
    exit 0
fi

# The icon theme follows the scheme: the chosen theme names a family, and its light or dark sibling
# is applied (WhiteSur-dark draws white symbolic icons, lost on a light scheme). Everything below
# (GTK settings.ini, kdeglobals, qt5ct, qt6ct) reads the applied name.
# org.gnome.desktop.interface keys someone actually set; empty while a key still has
# its schema default. gsettings answers that default too, and after an install from
# a TTY (no session bus, every `gsettings set` lost) it is Adwaita, which would then
# replace iNiR's theme in settings.ini and kdeglobals.
interface_setting() {
    if command -v dconf >/dev/null 2>&1; then
        dconf read "/org/gnome/desktop/interface/$1" 2>/dev/null | tr -d "'"
    else
        gsettings get org.gnome.desktop.interface "$1" 2>/dev/null | tr -d "'"
    fi
}

THEME_MODE=$(jq -r '.mode // empty' "$XDG_STATE_HOME/quickshell/user/generated/theme-meta.json" 2>/dev/null || true)
if [[ "$THEME_MODE" != "light" && "$THEME_MODE" != "dark" ]]; then
    [[ "$(interface_setting color-scheme)" == prefer-light ]] \
        && THEME_MODE="light" || THEME_MODE="dark"
fi
CHOSEN_ICON_THEME=$(jq -r '.appearance.iconTheme // empty' "$SHELL_CONFIG_FILE" 2>/dev/null || true)
[[ -z "$CHOSEN_ICON_THEME" ]] && CHOSEN_ICON_THEME=$(interface_setting icon-theme || true)
APPLIED_ICON_THEME=""
if [[ -n "$CHOSEN_ICON_THEME" ]]; then
    APPLIED_ICON_THEME=$("$SCRIPT_DIR/../lib/accel-run" icon-theme "$CHOSEN_ICON_THEME" "$THEME_MODE" 2>/dev/null || echo "$CHOSEN_ICON_THEME")
    if [[ "$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")" != "$APPLIED_ICON_THEME" ]]; then
        gsettings set org.gnome.desktop.interface icon-theme "$APPLIED_ICON_THEME" 2>/dev/null || true
    fi
    "$SCRIPT_DIR/icon-theme-polarity.sh" "$APPLIED_ICON_THEME" 2>/dev/null || true
fi

BG=$(jq -r '.app_background // .background // empty' "$COLOR_SOURCE" 2>/dev/null || echo "#1e1e2e")
FG=$(jq -r '.app_foreground // .on_background // empty' "$COLOR_SOURCE" 2>/dev/null || echo "#cdd6f4")
PRIMARY=$(jq -r '.app_accent // .primary // empty' "$COLOR_SOURCE" 2>/dev/null || echo "#cba6f7")
ON_PRIMARY=$(jq -r '.app_on_accent // .on_primary // empty' "$COLOR_SOURCE" 2>/dev/null || echo "#1e1e2e")
PRIMARY_CONTAINER=$(jq -r '.primary_container // empty' "$COLOR_SOURCE" 2>/dev/null)
ON_PRIMARY_CONTAINER=$(jq -r '.on_primary_container // empty' "$COLOR_SOURCE" 2>/dev/null)
SURFACE=$(jq -r '.app_view_bg // .surface // empty' "$COLOR_SOURCE" 2>/dev/null || echo "$BG")
ON_SURFACE=$(jq -r '.app_foreground // .on_surface // empty' "$COLOR_SOURCE" 2>/dev/null || echo "$FG")
SURFACE_CONTAINER=$(jq -r '.app_surface_elevated // .surface_container // empty' "$COLOR_SOURCE" 2>/dev/null)
SURFACE_CONTAINER_HIGH=$(jq -r '.app_surface_popup // .surface_container_high // empty' "$COLOR_SOURCE" 2>/dev/null)
SURFACE_CONTAINER_LOW=$(jq -r '.app_surface // .surface_container_low // empty' "$COLOR_SOURCE" 2>/dev/null)
SURFACE_DIM=$(jq -r '.app_window_bg // .surface_dim // empty' "$COLOR_SOURCE" 2>/dev/null)
OUTLINE_VARIANT=$(jq -r '.app_border_subtle // .outline_variant // empty' "$COLOR_SOURCE" 2>/dev/null)
SURFACE_CONTAINER_HIGHEST=$(jq -r '.app_thumbnail_bg // .surface_container_highest // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_HEADERBAR_BG=$(jq -r '.app_headerbar_bg // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SIDEBAR_BG=$(jq -r '.app_sidebar_bg // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_CARD_BG=$(jq -r '.app_card_bg // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_POPOVER_BG=$(jq -r '.app_popover_bg // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_DIALOG_BG=$(jq -r '.app_dialog_bg // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SUBTEXT=$(jq -r '.app_subtext // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SURFACE_HOVER=$(jq -r '.app_surface_hover // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SURFACE_POPUP_HOVER=$(jq -r '.app_surface_popup_hover // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SURFACE_POPUP_ACTIVE=$(jq -r '.app_surface_popup_active // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SELECTION=$(jq -r '.app_selection // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SELECTION_HOVER=$(jq -r '.app_selection_hover // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_ON_SELECTION=$(jq -r '.app_on_selection // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_SUCCESS=$(jq -r '.app_success // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_WARNING=$(jq -r '.app_warning // empty' "$COLOR_SOURCE" 2>/dev/null)
APP_ERROR=$(jq -r '.app_error // empty' "$COLOR_SOURCE" 2>/dev/null)

# Semantic colors from Material tokens
ERROR_COLOR=$(jq -r '.error // empty' "$COLOR_SOURCE" 2>/dev/null)
TERTIARY=$(jq -r '.tertiary // empty' "$COLOR_SOURCE" 2>/dev/null)
SECONDARY=$(jq -r '.secondary // empty' "$COLOR_SOURCE" 2>/dev/null)
SECONDARY_CONTAINER=$(jq -r '.secondary_container // empty' "$COLOR_SOURCE" 2>/dev/null)

# If ThemePresets passes args (bg fg primary on_primary surface surface_dim), use them
# This avoids the race condition between generateColorsJson() writing to disk and this script reading
if [[ -n "${1:-}" ]]; then
    BG="$1"
    FG="${2:-$FG}"
    PRIMARY="${3:-$PRIMARY}"
    ON_PRIMARY="${4:-$ON_PRIMARY}"
    PRIMARY_CONTAINER="${7:-$PRIMARY_CONTAINER}"
    ON_PRIMARY_CONTAINER="${8:-$ON_PRIMARY_CONTAINER}"
    SURFACE="${5:-$SURFACE}"
    SURFACE_DIM="${6:-$SURFACE_DIM}"
    # Derive extra colors from available values when args provided
    ON_SURFACE="$FG"
    SURFACE_CONTAINER="$SURFACE"
    SURFACE_CONTAINER_HIGH="$SURFACE"
    SURFACE_CONTAINER_LOW="$SURFACE_DIM"
    OUTLINE_VARIANT="$SURFACE_DIM"
    SURFACE_CONTAINER_HIGHEST="$SURFACE"
fi

# Helper
adjust_color() {
    local hex="${1#\#}"
    local amount="$2"
    local r=$((0x${hex:0:2} + amount))
    local g=$((0x${hex:2:2} + amount))
    local b=$((0x${hex:4:2} + amount))
    ((r < 0)) && r=0; ((r > 255)) && r=255
    ((g < 0)) && g=0; ((g > 255)) && g=255
    ((b < 0)) && b=0; ((b > 255)) && b=255
    printf "#%02x%02x%02x" $r $g $b
}

# Atomically replace a generated file only when its content changed.
# A symlink is replaced, not followed. 0=changed, 1=unchanged, 2=error.
write_if_changed() {
    local target="$1" temp
    temp=$(mktemp "${target}.tmp.XXXXXX") || return 2
    if ! cat > "$temp"; then rm -f "$temp"; return 2; fi
    if [[ -f "$target" && ! -L "$target" ]] && cmp -s "$temp" "$target"; then
        rm -f "$temp"
        return 1
    fi
    if [[ -f "$target" ]]; then
        chmod --reference="$target" "$temp" 2>/dev/null || chmod 0644 "$temp" || { rm -f "$temp"; return 2; }
    else
        chmod 0644 "$temp" || { rm -f "$temp"; return 2; }
    fi
    if ! mv -fT "$temp" "$target"; then rm -f "$temp"; return 2; fi
    return 0
}

# Derive missing surface variants from BG — fallback when palette.json is incomplete
[[ -z "$SURFACE_DIM" ]]              && SURFACE_DIM=$(adjust_color "$BG" -10)
[[ -z "$SURFACE_CONTAINER" ]]        && SURFACE_CONTAINER=$(adjust_color "$BG" 13)
[[ -z "$SURFACE_CONTAINER_LOW" ]]    && SURFACE_CONTAINER_LOW=$(adjust_color "$BG" 9)
[[ -z "$SURFACE_CONTAINER_HIGH" ]]   && SURFACE_CONTAINER_HIGH=$(adjust_color "$BG" 23)
[[ -z "$SURFACE_CONTAINER_HIGHEST" ]] && SURFACE_CONTAINER_HIGHEST=$(adjust_color "$BG" 34)
[[ -z "$OUTLINE_VARIANT" ]]          && OUTLINE_VARIANT=$(adjust_color "$BG" 52)
[[ -z "$PRIMARY_CONTAINER" ]]        && PRIMARY_CONTAINER=$(adjust_color "$PRIMARY" -26)
[[ -z "$ON_PRIMARY_CONTAINER" ]]     && ON_PRIMARY_CONTAINER="$FG"
[[ -z "$APP_HEADERBAR_BG" ]]         && APP_HEADERBAR_BG="$BG"
[[ -z "$APP_SIDEBAR_BG" ]]           && APP_SIDEBAR_BG="$BG"
[[ -z "$APP_CARD_BG" ]]              && APP_CARD_BG="$SURFACE_CONTAINER_LOW"
[[ -z "$APP_POPOVER_BG" ]]           && APP_POPOVER_BG="$SURFACE_CONTAINER"
[[ -z "$APP_DIALOG_BG" ]]            && APP_DIALOG_BG="$SURFACE_CONTAINER_HIGH"
[[ -z "$APP_SUBTEXT" ]]              && APP_SUBTEXT="$(adjust_color "$FG" -45)"
[[ -z "$APP_SURFACE_HOVER" ]]        && APP_SURFACE_HOVER="$(adjust_color "$SURFACE_CONTAINER_LOW" 14)"
[[ -z "$APP_SURFACE_POPUP_HOVER" ]]  && APP_SURFACE_POPUP_HOVER="$(adjust_color "$SURFACE_CONTAINER_HIGH" 18)"
[[ -z "$APP_SURFACE_POPUP_ACTIVE" ]] && APP_SURFACE_POPUP_ACTIVE="$(adjust_color "$SURFACE_CONTAINER_HIGH" 34)"

# Derive semantic color fallbacks from Material tokens
[[ -z "$ERROR_COLOR" ]] && ERROR_COLOR="#ff6b6b"
[[ -z "$TERTIARY" ]]    && TERTIARY="#ffa94d"
[[ -z "$SECONDARY" ]]   && SECONDARY="#69db7c"
[[ -z "$SECONDARY_CONTAINER" ]] && SECONDARY_CONTAINER=$(adjust_color "$PRIMARY_CONTAINER" 8)

FG_NEGATIVE="${APP_ERROR:-$ERROR_COLOR}"
FG_NEUTRAL="${APP_WARNING:-$TERTIARY}"
FG_POSITIVE="${APP_SUCCESS:-$SECONDARY}"

avg_brightness() {
    local hex="${1#\#}"
    local r=$((0x${hex:0:2}))
    local g=$((0x${hex:2:2}))
    local b=$((0x${hex:4:2}))
    echo $(((r + g + b) / 3))
}

bg_avg=$(avg_brightness "$BG")

# Use smaller deltas for very dark/light colors to avoid clamping to #000000/#ffffff
bg_alt_delta=20
bg_dark_delta=-20

if (( bg_avg < 40 )); then
    bg_alt_delta=12
    bg_dark_delta=-10
fi
BG_ALT=$(adjust_color "$BG" $bg_alt_delta)
BG_DARK=$(adjust_color "$BG" $bg_dark_delta)
FG_INACTIVE="$APP_SUBTEXT"

generate_pywalfox() {
    # Generate pywalfox-compatible JSON from iNiR palette for Firefox theming
    local wallpaper_path=""
    local wp_file="$XDG_STATE_HOME/quickshell/user/generated/wallpaper/path.txt"
    [[ -f "$wp_file" ]] && wallpaper_path=$(cat "$wp_file" | tr -d '\n')

    cat << EOF
{
  "wallpaper": "$wallpaper_path",
  "alpha": "100",
  "special": {
    "background": "$BG",
    "foreground": "$FG",
    "cursor": "$PRIMARY"
  }
}
EOF
}

generate_kdeglobals() {
    local icon_theme font_raw mono_raw font_name font_size mono_name mono_size
    icon_theme="${APPLIED_ICON_THEME:-$(interface_setting icon-theme)}"

    # Read current GTK fonts so wallpaper theme changes don't reset user fonts
    font_raw=$(interface_setting font-name)
    mono_raw=$(interface_setting monospace-font-name)
    if [[ -n "$font_raw" ]]; then
        font_size="${font_raw##* }"
        font_name="${font_raw% *}"
        font_name="${font_name%"${font_name##*[![:space:]]}"}"
    fi
    if [[ -n "$mono_raw" ]]; then
        mono_size="${mono_raw##* }"
        mono_name="${mono_raw% *}"
        mono_name="${mono_name%"${mono_name##*[![:space:]]}"}"
    fi
    if [[ -z "$icon_theme" ]]; then
        if [[ -d "$HOME/.local/share/icons/WhiteSur-dark" || -d "/usr/share/icons/WhiteSur-dark" ]]; then
            icon_theme=$("$SCRIPT_DIR/../lib/accel-run" icon-theme WhiteSur-dark "$THEME_MODE" 2>/dev/null || echo WhiteSur-dark)
        else
            icon_theme="Adwaita"
        fi
    fi
    
    cat << EOF
[ColorEffects:Disabled]
Color=${BG}
ColorAmount=0
ColorEffect=0
ContrastAmount=0.65
ContrastEffect=1
IntensityAmount=0.1
IntensityEffect=2

[ColorEffects:Inactive]
ChangeSelectionColor=true
Color=${BG_DARK}
ColorAmount=0.025
ColorEffect=2
ContrastAmount=0.1
ContrastEffect=2
Enable=false
IntensityAmount=0
IntensityEffect=0

[Colors:Button]
BackgroundAlternate=${KDE_BUTTON_ALT}
BackgroundNormal=${KDE_BUTTON_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Selection]
BackgroundAlternate=${KDE_SELECTION_ALT}
BackgroundNormal=${KDE_SELECTION_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_SELECTION_FG}
ForegroundInactive=${KDE_SELECTION_FG_INACTIVE}
ForegroundLink=${KDE_SELECTION_FG}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${KDE_SELECTION_FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${KDE_SELECTION_FG}

[Colors:Tooltip]
BackgroundAlternate=${KDE_TOOLTIP_ALT}
BackgroundNormal=${KDE_TOOLTIP_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:View]
BackgroundAlternate=${KDE_VIEW_ALT}
BackgroundNormal=${KDE_VIEW_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Window]
BackgroundAlternate=${KDE_WINDOW_ALT}
BackgroundNormal=${KDE_WINDOW_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Complementary]
BackgroundAlternate=${KDE_COMPLEMENTARY_ALT}
BackgroundNormal=${KDE_COMPLEMENTARY_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Header]
BackgroundAlternate=${KDE_HEADER_ALT}
BackgroundNormal=${KDE_HEADER_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Header][Inactive]
BackgroundAlternate=${KDE_HEADER_BG}
BackgroundNormal=${KDE_HEADER_ALT}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[Colors:Menu]
BackgroundAlternate=${KDE_MENU_ALT}
BackgroundNormal=${KDE_MENU_BG}
DecorationFocus=${KDE_DECORATION_FOCUS}
DecorationHover=${KDE_DECORATION_HOVER}
ForegroundActive=${KDE_ACTIVE_FG}
ForegroundInactive=${FG_INACTIVE}
ForegroundLink=${PRIMARY}
ForegroundNegative=${FG_NEGATIVE}
ForegroundNeutral=${FG_NEUTRAL}
ForegroundNormal=${FG}
ForegroundPositive=${FG_POSITIVE}
ForegroundVisited=${PRIMARY}

[General]
ColorScheme=Darkly
${font_name:+fixed=${mono_name:-$font_name},${mono_size:-$font_size},-1,5,50,0,0,0,0,0}
${font_name:+font=${font_name},${font_size},-1,5,50,0,0,0,0,0}
${font_name:+menuFont=${font_name},${font_size},-1,5,50,0,0,0,0,0}
${font_name:+toolBarFont=${font_name},${font_size},-1,5,50,0,0,0,0,0}

[Icons]
Theme=${icon_theme}

[KDE]
contrast=0
widgetStyle=Darkly

[WM]
activeBackground=${KDE_WINDOW_BG}
activeBlend=${PRIMARY}
activeForeground=${FG}
inactiveBackground=${KDE_WINDOW_BG}
inactiveBlend=${FG_INACTIVE}
inactiveForeground=${FG_INACTIVE}
EOF
}

# Helper to convert hex to RGB
hex_to_rgb() {
    local hex="${1#\#}"
    local r=$((0x${hex:0:2}))
    local g=$((0x${hex:2:2}))
    local b=$((0x${hex:4:2}))
    echo "$r,$g,$b"
}

# Blend two hex colors using integer percent of top over base.
# blend_rgb_percent "#base" "#top" 20  => 20% top, 80% base
blend_rgb_percent() {
    local base="${1#\#}"
    local top="${2#\#}"
    local pct="${3:-20}"
    local inv=$((100 - pct))

    local br=$((0x${base:0:2}))
    local bg=$((0x${base:2:2}))
    local bb=$((0x${base:4:2}))

    local tr=$((0x${top:0:2}))
    local tg=$((0x${top:2:2}))
    local tb=$((0x${top:4:2}))

    local r=$(((br * inv + tr * pct + 50) / 100))
    local g=$(((bg * inv + tg * pct + 50) / 100))
    local b=$(((bb * inv + tb * pct + 50) / 100))
    echo "$r,$g,$b"
}

blend_hex_percent() {
    local rgb
    rgb=$(blend_rgb_percent "$1" "$2" "${3:-20}")
    local r g b
    IFS=',' read -r r g b <<< "$rgb"
    printf "#%02X%02X%02X" "$r" "$g" "$b"
}

# Shared interaction tones (Vesktop-like subtle states, not raw accent blocks)
ROW_HOVER_BG=$(blend_hex_percent "$SURFACE_CONTAINER" "$PRIMARY" 12)
ROW_ACTIVE_BG=$(blend_hex_percent "$SURFACE_CONTAINER_HIGH" "$PRIMARY" 18)
ROW_ACTIVE_HOVER_BG=$(blend_hex_percent "$SURFACE_CONTAINER_HIGH" "$PRIMARY" 26)
ROW_SELECTED_FG="$FG"
[[ -n "$APP_SELECTION" ]]       && ROW_ACTIVE_BG="$APP_SELECTION"
[[ -n "$APP_SELECTION_HOVER" ]] && ROW_ACTIVE_HOVER_BG="$APP_SELECTION_HOVER"
[[ -n "$APP_ON_SELECTION" ]]    && ROW_SELECTED_FG="$APP_ON_SELECTION"

# KDE color roles are semantic inputs to the widget style, not literal CSS
# state backgrounds. Keep them sourced from the same app-level palette as GTK.
KDE_BUTTON_BG="$APP_CARD_BG"
KDE_BUTTON_ALT="$APP_SURFACE_HOVER"
# Keep Dolphin visually flat: content, window chrome and headers share the
# same base surface. Popups/dialogs remain the only elevated layers.
KDE_WINDOW_BG="$BG"
KDE_WINDOW_ALT="$SURFACE_CONTAINER_LOW"
KDE_VIEW_BG="$BG"
KDE_VIEW_ALT="$SURFACE_CONTAINER_LOW"
KDE_HEADER_BG="$BG"
KDE_HEADER_ALT="$SURFACE_CONTAINER_LOW"
KDE_MENU_BG="$APP_POPOVER_BG"
KDE_MENU_ALT="$APP_SURFACE_POPUP_HOVER"
KDE_TOOLTIP_BG="$APP_POPOVER_BG"
KDE_TOOLTIP_ALT="$APP_SURFACE_POPUP_HOVER"
KDE_COMPLEMENTARY_BG="$APP_DIALOG_BG"
KDE_COMPLEMENTARY_ALT="$APP_SURFACE_POPUP_ACTIVE"
# KCapacityBar is painted by Darkly through the same QPalette::Highlight role
# used for item selection. Give Highlight a modest visibility lift so disk
# usage/progress bars remain readable without turning selections into raw
# accent blocks.
KDE_SELECTION_BG="${APP_SELECTION:-$(blend_hex_percent "$ROW_ACTIVE_BG" "$PRIMARY" 15)}"
KDE_SELECTION_ALT="${APP_SELECTION_HOVER:-$(blend_hex_percent "$ROW_ACTIVE_HOVER_BG" "$PRIMARY" 12)}"
KDE_SELECTION_FG="${APP_ON_SELECTION:-$ROW_SELECTED_FG}"
KDE_SELECTION_FG_INACTIVE=$(blend_hex_percent "$KDE_SELECTION_FG" "$KDE_SELECTION_BG" 18)
# Darkly fills the chosen menu item and the active tab with DecorationFocus under the window's text, so it stays a
# container tone (the raw accent would put light text on a light fill), from the same family as the selection.
KDE_DECORATION_HOVER="${APP_SELECTION:-$ROW_ACTIVE_BG}"
KDE_DECORATION_FOCUS="${APP_SELECTION_HOVER:-$ROW_ACTIVE_HOVER_BG}"
KDE_ACTIVE_FG="$PRIMARY"

# Generate Darkly.colors for Qt style override
generate_darkly_colors() {
    local bg_rgb=$(hex_to_rgb "$BG")
    local bg_dark_rgb=$(hex_to_rgb "$BG_DARK")
    local fg_rgb=$(hex_to_rgb "$FG")
    local fg_inactive_rgb=$(hex_to_rgb "$FG_INACTIVE")
    local primary_rgb=$(hex_to_rgb "$PRIMARY")
    local error_rgb=$(hex_to_rgb "$FG_NEGATIVE")
    local neutral_rgb=$(hex_to_rgb "$FG_NEUTRAL")
    local positive_rgb=$(hex_to_rgb "$FG_POSITIVE")
    local button_bg_rgb=$(hex_to_rgb "$KDE_BUTTON_BG")
    local button_alt_rgb=$(hex_to_rgb "$KDE_BUTTON_ALT")
    local window_bg_rgb=$(hex_to_rgb "$KDE_WINDOW_BG")
    local window_alt_rgb=$(hex_to_rgb "$KDE_WINDOW_ALT")
    local view_bg_rgb=$(hex_to_rgb "$KDE_VIEW_BG")
    local view_alt_rgb=$(hex_to_rgb "$KDE_VIEW_ALT")
    local header_bg_rgb=$(hex_to_rgb "$KDE_HEADER_BG")
    local header_alt_rgb=$(hex_to_rgb "$KDE_HEADER_ALT")
    local menu_bg_rgb=$(hex_to_rgb "$KDE_MENU_BG")
    local menu_alt_rgb=$(hex_to_rgb "$KDE_MENU_ALT")
    local tooltip_bg_rgb=$(hex_to_rgb "$KDE_TOOLTIP_BG")
    local tooltip_alt_rgb=$(hex_to_rgb "$KDE_TOOLTIP_ALT")
    local complementary_bg_rgb=$(hex_to_rgb "$KDE_COMPLEMENTARY_BG")
    local complementary_alt_rgb=$(hex_to_rgb "$KDE_COMPLEMENTARY_ALT")
    local selection_bg_rgb=$(hex_to_rgb "$KDE_SELECTION_BG")
    local selection_alt_rgb=$(hex_to_rgb "$KDE_SELECTION_ALT")
    local selection_fg_rgb=$(hex_to_rgb "$KDE_SELECTION_FG")
    local decoration_hover_rgb=$(hex_to_rgb "$KDE_DECORATION_HOVER")
    local decoration_focus_rgb=$(hex_to_rgb "$KDE_DECORATION_FOCUS")
    
    cat << EOF
[ColorEffects:Disabled]
Color=${bg_rgb}
ColorAmount=0
ColorEffect=0
ContrastAmount=0.65
ContrastEffect=1
IntensityAmount=0.1
IntensityEffect=2

[ColorEffects:Inactive]
ChangeSelectionColor=true
Color=${bg_dark_rgb}
ColorAmount=0.025
ColorEffect=2
ContrastAmount=0.1
ContrastEffect=2
Enable=false
IntensityAmount=0
IntensityEffect=0

[Colors:Button]
BackgroundAlternate=${button_alt_rgb}
BackgroundNormal=${button_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Complementary]
BackgroundAlternate=${complementary_alt_rgb}
BackgroundNormal=${complementary_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Selection]
BackgroundAlternate=${selection_alt_rgb}
BackgroundNormal=${selection_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${selection_fg_rgb}
ForegroundInactive=$(hex_to_rgb "$KDE_SELECTION_FG_INACTIVE")
ForegroundLink=${selection_fg_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${selection_fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Header]
BackgroundAlternate=${header_alt_rgb}
BackgroundNormal=${header_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Header][Inactive]
BackgroundAlternate=${header_bg_rgb}
BackgroundNormal=${header_alt_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${selection_fg_rgb}

[Colors:Tooltip]
BackgroundAlternate=${tooltip_alt_rgb}
BackgroundNormal=${tooltip_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:View]
BackgroundAlternate=${view_alt_rgb}
BackgroundNormal=${view_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Window]
BackgroundAlternate=${window_alt_rgb}
BackgroundNormal=${window_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[Colors:Menu]
BackgroundAlternate=${menu_alt_rgb}
BackgroundNormal=${menu_bg_rgb}
DecorationFocus=${decoration_focus_rgb}
DecorationHover=${decoration_hover_rgb}
ForegroundActive=${primary_rgb}
ForegroundInactive=${fg_inactive_rgb}
ForegroundLink=${primary_rgb}
ForegroundNegative=${error_rgb}
ForegroundNeutral=${neutral_rgb}
ForegroundNormal=${fg_rgb}
ForegroundPositive=${positive_rgb}
ForegroundVisited=${primary_rgb}

[General]
ColorScheme=Darkly
Name=Darkly
shadeSortColumn=true

[KDE]
contrast=0

[WM]
activeBackground=${window_bg_rgb}
activeBlend=${primary_rgb}
activeForeground=${fg_rgb}
inactiveBackground=${window_bg_rgb}
inactiveBlend=${fg_inactive_rgb}
inactiveForeground=${fg_inactive_rgb}
EOF
}

# Apply KDE/Qt theming if enabled
if [[ "$enable_qt_apps" != "false" ]]; then
    mkdir -p "$(dirname "$KDEGLOBALS")"
    generate_kdeglobals > "$KDEGLOBALS"
    
    # Generate Darkly color scheme for Qt style
    mkdir -p "$(dirname "$DARKLY_COLORS")"
    generate_darkly_colors > "$DARKLY_COLORS"
fi

# Generate Pywalfox colors for Firefox theming
if [[ "$enable_apps_shell" != false && "$repair_gtk" == false ]]; then
    mkdir -p "$XDG_STATE_HOME/quickshell/user/generated"
    generate_pywalfox > "$XDG_STATE_HOME/quickshell/user/generated/pywalfox-colors.json"
fi

# Generate GTK3 CSS (legacy apps)
gtk_css_changed=false
if [[ "$enable_apps_shell" != false ]]; then
# adw-gtk3 hardcodes white text on suggested actions, even when our
# palette supplies a light accent with dark ink. Keep the enabled filled
# action states on the accent pair; tint away from its ink for contrast.
ACTION_TINT="#ffffff"
if [[ "$THEME_MODE" == light ]]; then ACTION_TINT="#000000"; fi
GTK3_CSS="$XDG_CONFIG_HOME/gtk-3.0/gtk.css"
mkdir -p "$(dirname "$GTK3_CSS")"
if write_if_changed "$GTK3_CSS" << EOF
/*
 * GTK Colors - Generated with iNiR theming
 * This file is overwritten when you change wallpaper
 */

@define-color accent_color ${PRIMARY};
@define-color accent_fg_color ${ON_PRIMARY};
@define-color accent_bg_color ${PRIMARY};

@define-color window_bg_color ${BG};
@define-color window_fg_color ${FG};

@define-color headerbar_bg_color ${APP_HEADERBAR_BG};
@define-color headerbar_fg_color ${FG};

@define-color popover_bg_color ${APP_POPOVER_BG};
@define-color popover_fg_color ${ON_SURFACE};

@define-color view_bg_color ${BG};
@define-color view_fg_color ${FG};

@define-color card_bg_color ${APP_CARD_BG};
@define-color card_fg_color ${ON_SURFACE};

@define-color success_color ${FG_POSITIVE};
@define-color warning_color ${FG_NEUTRAL};
@define-color error_color ${FG_NEGATIVE};
@define-color destructive_color ${FG_NEGATIVE};
@define-color success_bg_color ${FG_POSITIVE};
@define-color warning_bg_color ${FG_NEUTRAL};
@define-color error_bg_color ${FG_NEGATIVE};
@define-color destructive_bg_color ${FG_NEGATIVE};
@define-color success_fg_color ${BG};
@define-color warning_fg_color ${BG};
@define-color error_fg_color ${BG};
@define-color destructive_fg_color ${BG};

@define-color sidebar_bg_color ${APP_SIDEBAR_BG};
@define-color sidebar_fg_color ${FG};
@define-color sidebar_border_color ${BG};
@define-color sidebar_backdrop_color ${BG};

headerbar {
    background-color: ${APP_HEADERBAR_BG};
    box-shadow: none;
    border-bottom: none;
}

headerbar separator {
    background-color: transparent;
}

.nautilus-window .sidebar,
.nautilus-window sidebar,
placessidebar,
placessidebar list {
    background-color: ${APP_SIDEBAR_BG};
    color: ${FG};
    border-right: none;
}

placessidebar row {
    background-color: transparent;
    color: ${FG};
}

placessidebar row:hover {
    background-color: ${ROW_HOVER_BG};
}

placessidebar row:selected,
placessidebar row:selected:hover {
    background-color: ${ROW_ACTIVE_BG};
    color: ${ROW_SELECTED_FG};
}

placessidebar image {
    color: inherit;
}

.view {
    background-color: ${BG};
}

separator.sidebar {
    background-color: transparent;
    min-width: 0;
}

/* Generic file/list selection. xdg-desktop-portal-gtk can use GtkTreeView
 * independently of Nautilus, so sidebar-only rules are not sufficient. */
treeview.view:selected,
.view:selected,
list row:selected,
listbox row:selected {
    background-color: ${ROW_ACTIVE_BG};
    color: ${ROW_SELECTED_FG};
}

treeview.view:selected:hover,
.view:selected:hover,
list row:selected:hover,
listbox row:selected:hover {
    background-color: ${ROW_ACTIVE_HOVER_BG};
    color: ${ROW_SELECTED_FG};
}

/* Context menus and popovers */
popover,
popover.background {
    background-color: ${APP_POPOVER_BG};
    color: ${ON_SURFACE};
}

menu,
.context-menu,
.popup {
    background-color: ${APP_POPOVER_BG};
    color: ${ON_SURFACE};
}

menuitem {
    color: ${ON_SURFACE};
}

menuitem:hover,
menuitem:selected {
    background-color: ${ROW_HOVER_BG};
}

menuitem:active,
menuitem:selected:active {
    background-color: ${ROW_ACTIVE_BG};
    color: ${ROW_SELECTED_FG};
}

button:hover {
    background-color: ${ROW_HOVER_BG};
}

button:active {
    background-color: ${ROW_ACTIVE_BG};
    color: ${ROW_SELECTED_FG};
}

button.suggested-action:not(.flat):not(:disabled) {
    background-color: @accent_bg_color;
    color: @accent_fg_color;
    text-shadow: none;
}

button.suggested-action:not(.flat):not(:disabled):hover {
    background-color: mix(@accent_bg_color, ${ACTION_TINT}, 0.08);
}

button.suggested-action:not(.flat):not(:disabled):active,
button.suggested-action:not(.flat):not(:disabled):checked {
    background-color: mix(@accent_bg_color, ${ACTION_TINT}, 0.15);
}

entry:focus,
textview:focus,
spinbutton:focus {
    border-color: alpha(${PRIMARY}, 0.60);
    box-shadow: 0 0 0 1px alpha(${PRIMARY}, 0.25) inset;
}

menu separator {
    background-color: alpha(${ON_SURFACE}, 0.12);
}
EOF
then
    gtk_css_changed=true
else
    [[ $? == 1 ]] || exit 1
fi

# Generate GTK4/libadwaita CSS (Nautilus, GNOME apps)
# GTK4 does NOT support !important - use CSS custom properties instead
GTK4_CSS="$XDG_CONFIG_HOME/gtk-4.0/gtk.css"
mkdir -p "$(dirname "$GTK4_CSS")"
if write_if_changed "$GTK4_CSS" << EOF
/*
 * GTK4/libadwaita Colors — Generated by iNiR theming
 * This file is overwritten when you change wallpaper or apply a color theme.
 *
 * GTK4 does not support !important - colors are set via CSS custom properties
 * which libadwaita widgets read from :root. Priority USER (800) > theme (200).
 */

/* CSS custom properties for libadwaita color overrides */
:root {
    /* Accent */
    --accent-bg-color: ${PRIMARY};
    --accent-fg-color: ${ON_PRIMARY};
    --accent-color: ${PRIMARY};

    /* Window */
    --window-bg-color: ${BG};
    --window-fg-color: ${FG};

    /* View */
    --view-bg-color: ${BG};
    --view-fg-color: ${FG};

    /* Headerbar */
    --headerbar-bg-color: ${APP_HEADERBAR_BG};
    --headerbar-fg-color: ${FG};
    --headerbar-backdrop-color: ${APP_HEADERBAR_BG};
    --headerbar-border-color: transparent;
    --headerbar-shade-color: transparent;
    --headerbar-darker-shade-color: transparent;

    /* Sidebar */
    --sidebar-bg-color: ${APP_SIDEBAR_BG};
    --sidebar-fg-color: ${FG};
    --sidebar-backdrop-color: ${APP_SIDEBAR_BG};
    --sidebar-border-color: transparent;
    --sidebar-shade-color: rgba(0, 0, 0, 0.25);

    /* Secondary Sidebar (Nautilus places) */
    --secondary-sidebar-bg-color: ${APP_SIDEBAR_BG};
    --secondary-sidebar-fg-color: ${FG};
    --secondary-sidebar-backdrop-color: ${APP_SIDEBAR_BG};
    --secondary-sidebar-border-color: transparent;
    --secondary-sidebar-shade-color: rgba(0, 0, 0, 0.25);

    /* Popover */
    --popover-bg-color: ${APP_POPOVER_BG};
    --popover-fg-color: ${ON_SURFACE};
    --popover-shade-color: rgba(0, 0, 0, 0.25);

    /* Dialog */
    --dialog-bg-color: ${APP_DIALOG_BG};
    --dialog-fg-color: ${ON_SURFACE};

    /* Card */
    --card-bg-color: ${APP_CARD_BG};
    --card-fg-color: ${ON_SURFACE};
    --card-shade-color: rgba(0, 0, 0, 0.15);

    /* Thumbnail */
    --thumbnail-bg-color: ${SURFACE_CONTAINER_HIGHEST};
    --thumbnail-fg-color: ${ON_SURFACE};

    /* Status: the palette's own green, amber and red, the same KDE uses */
    --success-color: ${FG_POSITIVE};
    --success-bg-color: ${FG_POSITIVE};
    --success-fg-color: ${BG};
    --warning-color: ${FG_NEUTRAL};
    --warning-bg-color: ${FG_NEUTRAL};
    --warning-fg-color: ${BG};
    --error-color: ${FG_NEGATIVE};
    --error-bg-color: ${FG_NEGATIVE};
    --error-fg-color: ${BG};
    --destructive-color: ${FG_NEGATIVE};
    --destructive-bg-color: ${FG_NEGATIVE};
    --destructive-fg-color: ${BG};

    /* Misc */
    --shade-color: rgba(0, 0, 0, 0.25);
    --scrollbar-outline-color: rgba(255, 255, 255, 0.1);
}

/* Explicit selection states for GTK4 file choosers and list/grid views.
 * The portal file chooser is a separate GTK process and cannot rely on
 * Nautilus-specific selectors. */
columnview row:selected,
listview row:selected,
gridview child:selected,
listbox row:selected,
row:selected,
.view:selected {
    background-color: ${ROW_ACTIVE_BG};
    color: ${ROW_SELECTED_FG};
}

columnview row:selected:hover,
listview row:selected:hover,
gridview child:selected:hover,
listbox row:selected:hover,
row:selected:hover,
.view:selected:hover {
    background-color: ${ROW_ACTIVE_HOVER_BG};
    color: ${ROW_SELECTED_FG};
}

/* Tooltip styling - children need transparent bg */
tooltip * {
    background-color: transparent;
}

tooltip.background {
    background-color: ${APP_POPOVER_BG};
    color: ${ON_SURFACE};
}
EOF
then
    gtk_css_changed=true
else
    [[ $? == 1 ]] || exit 1
fi

fi

# qt5ct/qt6ct (the platform theme where plasma-integration is missing) read a palette of their own: QPalette's roles in
# enum order. A KDE .colors file as their color_scheme_path left Qt apps light. Role mapping after jturbide's (#309).
QTCT_PALETTE="$XDG_DATA_HOME/color-schemes/iNiR-qtct.conf"
qtct_color() { local h=${1#\#}; printf '#ff%s' "${h,,}"; }
# a role lighter or darker than the button, as Qt derives Light, Midlight, Dark and Mid
qtct_shade() {
    local hex=${1#\#} out="" i v
    for i in 0 2 4; do
        v=$(( 16#${hex:i:2} * $2 / 100 ))
        (( v > 255 )) && v=255
        out+=$(printf '%02x' "$v")
    done
    printf '#ff%s' "$out"
}
qtct_roles() {
    local fg=$FG bright=$KDE_SELECTION_FG high=$KDE_SELECTION_BG high_fg=$KDE_SELECTION_FG link=$PRIMARY
    if [[ "$1" == disabled ]]; then
        fg=$FG_INACTIVE bright=$KDE_SELECTION_FG_INACTIVE high=$KDE_VIEW_ALT high_fg=$FG_INACTIVE link=$FG_INACTIVE
    fi
    # WindowText Button Light Midlight Dark Mid Text BrightText ButtonText Base Window Shadow Highlight HighlightedText
    # Link LinkVisited AlternateBase NoRole ToolTipBase ToolTipText PlaceholderText Accent (Qt 6; Qt 5 stops before it)
    local roles=(
        "$(qtct_color "$fg")" "$(qtct_color "$KDE_BUTTON_BG")"
        "$(qtct_shade "$KDE_BUTTON_BG" 150)" "$(qtct_shade "$KDE_BUTTON_BG" 125)"
        "$(qtct_shade "$KDE_BUTTON_BG" 67)" "$(qtct_shade "$KDE_BUTTON_BG" 80)"
        "$(qtct_color "$fg")" "$(qtct_color "$bright")" "$(qtct_color "$fg")"
        "$(qtct_color "$KDE_VIEW_BG")" "$(qtct_color "$KDE_WINDOW_BG")" "#ff000000"
        "$(qtct_color "$high")" "$(qtct_color "$high_fg")" "$(qtct_color "$link")" "$(qtct_color "$link")"
        "$(qtct_color "$KDE_VIEW_ALT")" "$(qtct_color "$KDE_WINDOW_BG")" "$(qtct_color "$KDE_TOOLTIP_BG")"
        "$(qtct_color "$fg")" "$(qtct_color "$FG_INACTIVE")" "$(qtct_color "$link")"
    )
    printf '%s' "${roles[0]}"
    printf ', %s' "${roles[@]:1}"
}

if [[ "$enable_qt_apps" != "false" ]]; then
    printf '[ColorScheme]\nactive_colors=%s\ndisabled_colors=%s\ninactive_colors=%s\n' \
        "$(qtct_roles active)" "$(qtct_roles disabled)" "$(qtct_roles active)" > "$QTCT_PALETTE"
    # Only the keys iNiR owns change, in place: the person's fonts and other settings stay.
    for QTCT_CONF in "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf" "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf"; do
        "$SCRIPT_DIR/../lib/accel-run" ini-set "$QTCT_CONF" Appearance color_scheme_path "$QTCT_PALETTE" || continue
        "$SCRIPT_DIR/../lib/accel-run" ini-set "$QTCT_CONF" Appearance custom_palette true
        QTCT_ICONS="$APPLIED_ICON_THEME"
        if [[ -z "$QTCT_ICONS" ]] && ! grep -q '^icon_theme=.' "$QTCT_CONF"; then
            if [[ -d "$HOME/.local/share/icons/WhiteSur-dark" || -d "/usr/share/icons/WhiteSur-dark" ]]; then
                QTCT_ICONS=$("$SCRIPT_DIR/../lib/accel-run" icon-theme WhiteSur-dark "$THEME_MODE" 2>/dev/null || echo WhiteSur-dark)
            else
                QTCT_ICONS="Adwaita"
            fi
        fi
        [[ -z "$QTCT_ICONS" ]] || "$SCRIPT_DIR/../lib/accel-run" ini-set "$QTCT_CONF" Appearance icon_theme "$QTCT_ICONS"
        grep -q '^style=.' "$QTCT_CONF" || "$SCRIPT_DIR/../lib/accel-run" ini-set "$QTCT_CONF" Appearance style Darkly
    done
fi

# Keep static GTK settings aligned with GSettings. GTK applications are split
# between the desktop settings service and settings.ini readers, so stale files
# otherwise produce different fonts/themes depending on which process owns a
# dialog (notably xdg-desktop-portal-gtk file choosers).
gtk_settings_changed=false
ensure_valid_gtk_settings_ini() {
    local settings_file="$1"
    local defaults_file="$2"

    if [[ -f "$settings_file" ]] && grep -q '^\[Settings\][[:space:]]*$' "$settings_file"; then
        return 0
    fi

    mkdir -p "$(dirname "$settings_file")"
    if [[ -s "$settings_file" ]]; then
        local backup="${settings_file}.corrupt-$(date +%Y%m%d-%H%M%S).bak"
        cp -a "$settings_file" "$backup"
        echo "[apply-gtk-theme] backed up invalid GTK settings to $backup" >&2
    fi

    if [[ -f "$defaults_file" ]]; then
        cp -f "$defaults_file" "$settings_file"
    else
        printf '[Settings]\n' > "$settings_file"
    fi
    gtk_settings_changed=true
}

set_gtk_setting() {
    local settings_file="$1"
    local key="$2"
    local value="$3"
    [[ -n "$value" ]] || return 0

    local escaped
    escaped=$(printf '%s' "$value" | sed 's/[\\&|]/\\&/g')
    if grep -q "^${key}=" "$settings_file"; then
        sed -i "s|^${key}=.*|${key}=${escaped}|" "$settings_file"
    else
        printf '\n%s=%s\n' "$key" "$value" >> "$settings_file"
    fi
}

remove_gtk_setting() {
    local settings_file="$1"
    local key="$2"

    if grep -q "^${key}=" "$settings_file"; then
        sed -i "/^${key}=/d" "$settings_file"
    fi
}

# Remove only the obsolete module, preserving every other module and key.
remove_obsolete_gtk_module() {
    local settings_file="$1" output
    if ! gtk_obsolete_module "$settings_file"; then return 0; fi
    output="$(awk '
        /^[[:space:]]*gtk-modules[[:space:]]*=/ {
            prefix=$0; sub(/=.*/, "=", prefix)
            value=$0; sub(/^[^=]*=/, "", value)
            n=split(value, modules, ":"); kept=""
            for (i=1; i<=n; i++) {
                token=modules[i]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", token)
                if (token == "colorreload-gtk-module") continue
                kept=kept (kept == "" ? "" : ":") modules[i]
            }
            if (kept != "") print prefix kept
            next
        }
        { print }
    ' "$settings_file")" || return 1
    if write_if_changed "$settings_file" <<< "$output"; then
        gtk_settings_changed=true
    else
        [[ $? == 1 ]] || return 1
    fi
}

sync_gtk_settings_ini() {
    local settings_file="$1"
    local defaults_file="$2"
    local legacy_dark_preference="${3:-false}"
    ensure_valid_gtk_settings_ini "$settings_file" "$defaults_file"

    local before current_icon current_cursor current_font current_theme current_scheme prefer_dark
    before=$(cksum "$settings_file" 2>/dev/null || true)
    current_icon="${APPLIED_ICON_THEME:-$(interface_setting icon-theme)}"
    current_cursor=$(interface_setting cursor-theme)
    current_font=$(interface_setting font-name)
    current_theme=$(interface_setting gtk-theme)
    current_scheme=$(interface_setting color-scheme)
    prefer_dark=0
    [[ "$current_scheme" == "prefer-dark" || ( -z "$current_scheme" && "$THEME_MODE" == dark ) ]] && prefer_dark=1

    remove_obsolete_gtk_module "$settings_file" || return 1
    set_gtk_setting "$settings_file" "gtk-icon-theme-name" "$current_icon"
    set_gtk_setting "$settings_file" "gtk-cursor-theme-name" "$current_cursor"
    set_gtk_setting "$settings_file" "gtk-font-name" "$current_font"
    set_gtk_setting "$settings_file" "gtk-theme-name" "$current_theme"
    if [[ "$legacy_dark_preference" == "true" ]]; then
        set_gtk_setting "$settings_file" "gtk-application-prefer-dark-theme" "$prefer_dark"
    else
        # GTK4/libadwaita takes dark preference from the standardized
        # org.gnome.desktop.interface color-scheme setting. Keeping the old
        # GtkSettings key makes libadwaita emit a warning on every process
        # startup and can disagree with AdwStyleManager.
        remove_gtk_setting "$settings_file" "gtk-application-prefer-dark-theme"
    fi

    if [[ "$before" != "$(cksum "$settings_file" 2>/dev/null || true)" ]]; then
        gtk_settings_changed=true
    fi
}

if [[ "$enable_apps_shell" != false ]]; then
    sync_gtk_settings_ini "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" "$SCRIPT_DIR/../../defaults/gtk-3.0/settings.ini" true
    sync_gtk_settings_ini "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" "$SCRIPT_DIR/../../defaults/gtk-4.0/settings.ini" false
    gtk_outputs_record
fi

# GTK user CSS is loaded per process. Refresh only consumers that are known to
# stay alive across theme changes; restarting the GTK portal backend makes new
# file chooser/access dialogs use the current generated palette.
if [[ "$gtk_css_changed" == true || "$gtk_settings_changed" == true ]]; then
    if pgrep -x nautilus >/dev/null 2>&1; then
        nautilus -q >/dev/null 2>&1 || true
    fi
    if [[ -S "${XDG_RUNTIME_DIR:-}/systemd/private" ]] \
            && command -v systemctl >/dev/null 2>&1 \
            && timeout 3s systemctl --user show-environment >/dev/null 2>&1 \
            && systemctl --user is-active --quiet xdg-desktop-portal-gtk.service; then
        systemctl --user try-restart xdg-desktop-portal-gtk.service >/dev/null 2>&1 || true
    fi
fi
