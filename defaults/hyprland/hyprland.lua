-- ─────────────────────────────────────────────────────────────────────────────
-- iNiR — Hyprland configuration (Hyprland 0.55 or newer: Lua config)
-- ─────────────────────────────────────────────────────────────────────────────
--
-- Split into modular files under config.d/ so you can edit one section without
-- touching the rest. Hyprland reloads on save.
--
--   10  Input, touchpad, mouse, cursor, gestures
--   20  Layouts (dwindle, master, scrolling, monocle), gaps, rounding, blur
--   30  Window rules (per-app tweaks)
--   40  Environment variables (Qt, XDG, theming)
--   50  Processes started at login
--   60  Animations
--   70  Key bindings (iNiR shell + window management)
--   80  Layer rules (iNiR's surfaces)
--   90  Your personal overrides (never touched by updates)
--
-- iNiR writes two more files and never touches yours:
--   60-from-niri  your Niri keyboard and the keys you added there
--                 (`inir compositor sync`; only where Niri is set up)
--   95-settings   what you change in iNiR's Settings; it loads last
--
-- Updates bring each of these files up to date unless you changed it.
-- Docs: https://wiki.hypr.land/configuring/
-- ─────────────────────────────────────────────────────────────────────────────

require("./config.d/10-input")
require("./config.d/20-layout")
require("./config.d/30-window-rules")
require("./config.d/40-environment")
require("./config.d/50-startup")
require("./config.d/60-animations")
require("./config.d/70-binds")
require("./config.d/80-layer-rules")
pcall(require, "./config.d/60-from-niri")

-- Colours iNiR writes from your wallpaper and theme (borders), refreshed on every theme change.
pcall(require, "~/.local/state/quickshell/user/generated/hyprland-colors.lua")

require("./config.d/90-user-extra")
pcall(require, "./config.d/95-settings")
