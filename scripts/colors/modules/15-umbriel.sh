#!/usr/bin/env bash
# Umbriel in the theme's colours: borders, the overview, tab and title bars, its own panels. Written only for a person
# whose ~/.config/umbriel is iNiR's (it includes this file as optional); Umbriel reloads it by itself.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/module-runtime.sh"
COLOR_MODULE_ID="umbriel"
native_target "$@"

UMBRIEL_CONFIG="$XDG_CONFIG_HOME/umbriel/config.toml"
COLORS_FILE="$STATE_DIR/user/generated/colors.json"
OUT="$STATE_DIR/user/generated/umbriel-colors.toml"

grep -qs '^# iNiR — Umbriel configuration' "$UMBRIEL_CONFIG" || exit 0
command -v jq >/dev/null 2>&1 || exit 0

glass="$(config_json '.iris.appearance.glass.mode // "wallpaper"' wallpaper)"
family="$(config_json '.panelFamily // "ii"' ii)"

# The same managed layer rules are refreshed when Effects changes, not only
# after wallpaper theming. An explicit snapshot avoids racing Config's save.
policy="${1:-}"
if [[ -z "$policy" ]]; then
    policy="$(config_json '
        . as $c | ($c.material // {}) as $m |
        (($m.framed == true) and ($m.bar.appearanceStyle == "m3") and ($m.bar.vertical != true)) as $framed |
        { enabled: (($c.performance.compositorBlur != false) and ($c.performance.lowPower != true)),
          style: ($m.style.globalStyle // "material"),
          backend: ($c.performance.blurBackend // "auto"),
          areas: ($c.performance.blurAreas // {}),
          barArea: (if ($framed | not) and $m.bar.appearanceStyle == "islands" then "islands" else "bar" end),
          dockArea: (if ($framed | not) and $m.dock.style == "island" then "islands" else "dock" end),
          scrim: (($m.settingsUi.overlayAppearance.scrimDim // 35) / 200),
          backdrop: (($m.settingsUi.overlayAppearance.backdropBlur // 0) > 0)
        }' '{}')"
fi
if [[ "$family" != ii && ! -f "$COLORS_FILE" ]]; then exit 0; fi
ensure_generated_dirs
color_input="$COLORS_FILE"
has_colors=true
if [[ ! -f "$color_input" ]]; then color_input=/dev/null; has_colors=false; fi

tmp="$(mktemp "$OUT.XXXXXX")"
jq -nr --arg glass "$glass" --arg family "$family" --argjson policy "$policy" \
  --slurpfile colors "$color_input" --argjson has_colors "$has_colors" '
  def c($k; $a): ((.[$k] // "#808080") | ascii_upcase) + $a;
  def wants($area):
    ($policy.areas[$area] // "inherit") as $override |
    (if $override == "inherit" then ($policy.backend // "auto") else $override end) as $backend |
    ($policy.enabled == true) and ($backend == "compositor" or
        ($backend == "auto" and ($policy.style == "material" or $policy.style == "cards")));
  def rule($name; $area; $threshold):
    (wants($area)) as $blur | (wants("panels")) as $popups |
    if $blur or $popups then [
      "", "[[layer_rule]]", "match.namespace = \"\($name)\"",
      "blur = \($blur)", "blur_popups = \($popups)",
      "blur_ignore_alpha = \($threshold)", "blur_optimized = false"
    ] else [] end;
  ($colors[0] // {}) |
  (if $has_colors then [
    "# Written by iNiR from the theme on every colour change; edits here are lost. Your own: config.d/90-user-extra.toml.",
    "",
    "[colors]",
    "background = \"\(c("surface_container"; "FF"))\"",
    "text_primary = \"\(c("on_surface"; "FF"))\"",
    "text_muted = \"\(c("on_surface_variant"; "FF"))\"",
    "accent_primary = \"\(c("primary"; "FF"))\"",
    "accent_secondary = \"\(c("tertiary"; "FF"))\"",
    "warning = \"\(c("tertiary"; "FF"))\"",
    "error = \"\(c("error"; "FF"))\"",
    "insert_hint = \"\(c("primary"; "55"))\"",
    "shadow = \"#00000070\"",
    "",
    "[colors.border]",
    "focused = \"\(c("primary"; "FF"))\"",
    "unfocused = \"\(c("outline_variant"; "FF"))\"",
    "outer = \"\(c("surface"; "FF"))\"",
    "",
    "[colors.overview]",
    "background_tint = \"\(c("surface"; "66"))\"",
    "workspace_background = \"\(c("surface_container_low"; "88"))\"",
    "badge = \"\(c("primary"; "FF"))\"",
    "",
    "[colors.tab_bar]",
    "background = \"\(c("surface_container"; "FF"))\"",
    "text = \"\(c("on_surface_variant"; "FF"))\"",
    "active = \"\(c("primary"; "FF"))\"",
    "active_text = \"\(c("on_primary"; "FF"))\"",
    "active_unfocused = \"\(c("surface_container_highest"; "FF"))\"",
    "active_unfocused_text = \"\(c("on_surface"; "FF"))\"",
    "urgent = \"\(c("error"; "FF"))\"",
    "urgent_text = \"\(c("on_error"; "FF"))\"",
    "",
    "[colors.title_bar]",
    "background = \"\(c("surface_container_high"; "FF"))\"",
    "background_unfocused = \"\(c("surface_container"; "FF"))\"",
    "text = \"\(c("on_surface"; "FF"))\"",
    "text_unfocused = \"\(c("on_surface_variant"; "FF"))\"",
    "close = \"\(c("error"; "FF"))\"",
    "close_glyph = \"\(c("on_error"; "FF"))\"",
    "close_glyph_hover = \"\(c("on_error"; "FF"))\"",
    "maximize = \"\(c("primary"; "FF"))\"",
    "maximize_glyph = \"\(c("on_primary"; "FF"))\"",
    "maximize_glyph_hover = \"\(c("on_primary"; "FF"))\"",
    "minimize = \"\(c("tertiary"; "FF"))\"",
    "minimize_glyph = \"\(c("on_tertiary"; "FF"))\"",
    "minimize_glyph_hover = \"\(c("on_tertiary"; "FF"))\""
  ] else ["# iNiR managed compositor glass; generated without theme colours."] end)
  + (if $family == "iris" and $glass == "compositor" then [
    "",
    "# iRiS asked for compositor glass. Umbriel has no blur region: it blurs every pixel of a matched surface above",
    "# the alpha threshold. So only the surfaces that publish a region under Niri are matched, and the threshold sits",
    "# over the iRiS shadows and scrims (Prism included, kept under 0.1) and under its glass (0.12+).",
    "# Their popups (tray menus) take the same threshold, so only the menu itself is glass, never its box.",
    "[[layer_rule]]",
    "match.namespace = \"^quickshell:iris-(chassis|sidebar-|notifications|osd|osk|menu|edit|settings|prism)\"",
    "blur = true",
    "blur_popups = true",
    "blur_ignore_alpha = 0.1",
    "blur_optimized = false",
    "",
    "# Settings as a window: its panel is a veil over the blur, as over the desktop.",
    "[[window_rule]]",
    "match.app_id = \"^(inir|inir-settings|org\\\\.quickshell)$\"",
    "match.title = \"^iNiR Settings$\"",
    "blur = true",
    "blur_optimized = false",
    "",
    "# The Umbriel blur dims and flattens what it blurs (0.9); the Niri one does neither. These are the Niri values",
    "# (3 passes of 3, saturation 1.5), so the glass reads the same on both.",
    "# Settings writes after this file: what a person picks there wins.",
    "[appearance.blur]",
    "passes = 3",
    "radius = 3",
    "brightness = 1.0",
    "contrast = 1.0",
    "saturation = 1.5"
  ] else [] end)
  + (if $family == "ii" then
    (["bar","dock","panels","islands"] | map(select(wants(.)))) as $areas |
    ["", "# iNiR native glass areas: \($areas | join(","))"]
    + rule("^quickshell:bar$"; ($policy.barArea // "bar"); 0.1)
    + rule("^(quickshell:(verticalBar|material-frame)|inir-pill)$"; "bar"; 0.1)
    + rule("^quickshell:dock$"; ($policy.dockArea // "dock"); 0.1)
    + rule("^(quickshell:(sidebarLeft|sidebarRight|controlPanel|dashboard|notificationPopup|onScreenDisplay|m3-popup|popup)|inir-pill-tray)$"; "panels"; 0.1)
    + rule("^quickshell:settingsOverlay$"; "panels";
        (if $policy.backdrop == true then 0.001 else
            ([0,([1,($policy.scrim // 0.175)] | min)] | max) as $s |
            ($s+(1-$s)*0.075) end))
    + (if ($areas|length)>0 then [
      "", "[appearance.blur]", "passes = 3", "radius = 3",
      "brightness = 1.0", "contrast = 1.0", "saturation = 1.5"
    ] else [] end)
  else [] end)
  | .[]' > "$tmp"
if cmp -s "$tmp" "$OUT"; then rm -f "$tmp"; else mv -f "$tmp" "$OUT"; fi
