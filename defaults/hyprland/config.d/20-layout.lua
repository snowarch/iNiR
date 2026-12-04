-- ─────────────────────────────────────────────────────────────────────────────
-- 20 — Layouts, gaps, rounding, shadows, blur
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/layouts/
--
-- dwindle  each new window splits the focused one in two (Hyprland's own)
-- master   one main window, the rest stacked beside it
-- scrolling columns on a strip that scrolls sideways
-- monocle  one window fills the screen, the others wait behind it
--
-- Pick one in Settings, Windows, or for one workspace in 90-user-extra.lua:
--   hl.workspace_rule({ workspace = "3", layout = "scrolling" })
-- Mod+Shift+Tab cycles the workspace in front through them.
-- ─────────────────────────────────────────────────────────────────────────────

hl.config({
    general = {
        layout = "dwindle",
        gaps_in = 12,
        gaps_out = 25,
        border_size = 0,
        resize_on_border = true,
    },
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
        mfact = 0.55,
    },
    scrolling = {
        column_width = 0.5,
        explicit_column_widths = "0.333, 0.5, 0.667, 1.0",
        fullscreen_on_one_column = false,
        focus_fit_method = 1,
    },
    decoration = {
        rounding = 16,
        inactive_opacity = 0.9,
        shadow = {
            enabled = true,
            range = 30,
            render_power = 3,
            offset = "0 5",
            color = "rgba(00000077)",
        },
        -- Blur is drawn only where something asks for it: iNiR's surfaces when
        -- glass is set to Blur (see 80-layer-rules.lua). Windows stay sharp.
        blur = {
            enabled = true,
            size = 3,
            passes = 3,
            noise = 0.02,
            vibrancy = 0.17,
            xray = false,
        },
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        focus_on_activate = true,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
})
