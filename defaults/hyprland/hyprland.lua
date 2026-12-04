-- ─────────────────────────────────────────────────────────────────────────────
-- iNiR — Hyprland configuration (Hyprland 0.55 or newer: Lua config)
-- ─────────────────────────────────────────────────────────────────────────────
--
-- Split into modular files under config.d/ so you can edit one section without
-- touching the rest. Hyprland reloads on save.
--
--   10  Input, touchpad, mouse, cursor, gestures
--   20  Layout (scrolling), gaps, rounding, shadows, blur
--   30  Window rules (per-app tweaks)
--   40  Environment variables (Qt, XDG, theming)
--   50  Processes started at login
--   60  Animations
--   70  Key bindings (iNiR shell + window management)
--   80  Layer rules (iNiR's surfaces)
--   90  Your personal overrides (never touched by updates)
--
-- Docs: https://wiki.hypr.land/Configuring/
-- ─────────────────────────────────────────────────────────────────────────────

require("./config.d/10-input")
require("./config.d/20-layout")
require("./config.d/30-window-rules")
require("./config.d/40-environment")
require("./config.d/50-startup")
require("./config.d/60-animations")
require("./config.d/70-binds")
require("./config.d/80-layer-rules")

-- Colours iNiR writes from your wallpaper and theme (borders), refreshed on every theme change.
pcall(require, "~/.local/state/quickshell/user/generated/hyprland-colors.lua")

require("./config.d/90-user-extra")
