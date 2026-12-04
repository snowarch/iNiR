-- ─────────────────────────────────────────────────────────────────────────────
-- 10 — Input, touchpad, mouse, cursor, gestures
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/core/config-options/#input
--       https://wiki.hypr.land/configuring/core/binds/keyboard-layouts/
--       https://wiki.hypr.land/configuring/core/binds/gestures/
--
-- Your keyboard layout comes from Niri when iNiR finds it there
-- (60-from-niri.lua) and from Settings, Keyboard; set it here otherwise.
-- ─────────────────────────────────────────────────────────────────────────────

hl.config({
    input = {
        kb_layout = "us",
        repeat_delay = 250,
        repeat_rate = 50,
        follow_mouse = 1,
        accel_profile = "flat",
        touchpad = {
            tap_to_click = true,
            tap_button_map = "lrm",
        },
    },
    cursor = {
        hide_on_key_press = true,
    },
})

hl.env("XCURSOR_THEME", "capitaine-cursors-light")
hl.env("XCURSOR_SIZE", "24")

-- Three fingers sideways change workspace, as workspaces slide sideways.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
