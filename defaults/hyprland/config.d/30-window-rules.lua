-- ─────────────────────────────────────────────────────────────────────────────
-- 30 — Window rules
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/core/rules/window-rules/
-- `hyprctl clients` shows a window's class and title.
-- ─────────────────────────────────────────────────────────────────────────────

-- Apps ask to maximize themselves on open; the layout decides their size instead.
hl.window_rule({ name = "inir-no-maximize-request", match = { class = ".*" }, suppress_event = "maximize" })

-- iNiR Settings opens wide enough for its pages.
hl.window_rule({
    name = "inir-settings",
    match = { class = "^(inir|inir-settings|org\\.quickshell)$", title = "^(iNiR Settings|Settings — iNiR)$" },
    scrolling_width = 0.667,
})

-- Games and their launchers: square corners, nothing clipped.
hl.window_rule({
    name = "inir-games",
    match = { class = "^(gamescope|steam_app_[0-9]+|dota2|lutris|net\\.lutris\\..*|heroic|com\\.heroicgameslauncher\\.hgl|org\\.prismlauncher\\.PrismLauncher|minecraft|wine|wine64)$" },
    rounding = 0,
})

hl.window_rule({ name = "inir-pip", match = { title = "(?i)^picture.in.picture$" }, float = true })

hl.window_rule({
    name = "inir-steam-toasts",
    match = { class = "^steam$", title = "^notificationtoasts_\\d+_desktop$" },
    float = true,
    no_initial_focus = true,
    move = "monitor_w-window_w-10 monitor_h-window_h-10",
})

hl.window_rule({
    name = "inir-xembed",
    match = { class = "^xembedsniproxy$" },
    float = true,
    no_initial_focus = true,
    no_focus = true,
    opacity = "0.0 override",
    no_shadow = true,
    no_blur = true,
})

-- Xwayland drag icons and menus with no class or title never take focus
-- (Hyprland's own default).
hl.window_rule({
    name = "inir-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
