-- ─────────────────────────────────────────────────────────────────────────────
-- 40 — Environment variables
-- ─────────────────────────────────────────────────────────────────────────────
-- Set for every process Hyprland starts (startup, keybinds). They do not reach
-- TTY/SSH sessions: iNiR's setup writes those into your shell's config.
-- ─────────────────────────────────────────────────────────────────────────────

-- Use Plasma's app-menu prefix so kbuildsycoca6 indexes .desktop files and
-- "Open With" menus in Dolphin and Nautilus work.
hl.env("XDG_MENU_PREFIX", "plasma-")

-- Qt and Electron apps on Wayland.
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Qt theming: "kde" reads colours from kdeglobals (plasma-integration);
-- without it iNiR's setup writes "qt6ct" here.
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("QT_STYLE_OVERRIDE", "Darkly")

-- Java (AWT/Swing) apps draw blank windows without it.
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")
