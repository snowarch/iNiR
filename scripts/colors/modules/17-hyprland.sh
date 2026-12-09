#!/usr/bin/env bash
# Hyprland in the theme's colours: window borders, group borders and group bars. Written only for a person whose
# ~/.config/hypr/hyprland.lua is iNiR's (it requires this file through pcall); Hyprland reloads when it changes.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/module-runtime.sh"
COLOR_MODULE_ID="hyprland"
native_target "$@"

HYPR_CONFIG="$XDG_CONFIG_HOME/hypr/hyprland.lua"
COLORS_FILE="$STATE_DIR/user/generated/colors.json"
OUT="$STATE_DIR/user/generated/hyprland-colors.lua"

grep -qs '^-- iNiR — Hyprland configuration' "$HYPR_CONFIG" || exit 0
[[ -f "$COLORS_FILE" ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
ensure_generated_dirs

tmp="$(mktemp "$OUT.XXXXXX")"
jq -r '
  def c($k; $a): "rgba(" + (((.[$k] // "#808080") | ltrimstr("#") | ascii_downcase) + $a) + ")";
  "-- Written by iNiR from the theme on every colour change; edits here are lost. Your own: config.d/90-user-extra.lua.",
  "hl.config({",
  "    general = { col = { active_border = \"\(c("primary"; "ff"))\", inactive_border = \"\(c("outline_variant"; "ff"))\" } },",
  "    group = {",
  "        col = {",
  "            border_active = \"\(c("primary"; "ff"))\", border_inactive = \"\(c("outline_variant"; "ff"))\",",
  "            border_locked_active = \"\(c("tertiary"; "ff"))\", border_locked_inactive = \"\(c("outline_variant"; "ff"))\",",
  "        },",
  "        groupbar = {",
  "            col = {",
  "                active = \"\(c("primary"; "ff"))\", inactive = \"\(c("surface_container_highest"; "ff"))\",",
  "                locked_active = \"\(c("tertiary"; "ff"))\", locked_inactive = \"\(c("surface_container_highest"; "ff"))\",",
  "            },",
  "            text_color = \"\(c("on_primary"; "ff"))\", text_color_inactive = \"\(c("on_surface"; "ff"))\",",
  "        },",
  "    },",
  "    misc = { background_color = \"\(c("surface"; "ff"))\" },",
  "})"
' "$COLORS_FILE" > "$tmp"
if cmp -s "$tmp" "$OUT"; then rm -f "$tmp"; exit 0; fi
existed=false
[[ -f "$OUT" ]] && existed=true
mv -f "$tmp" "$OUT"
log_module "hyprland colours written"
if [[ "$existed" == false && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi
