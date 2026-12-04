-- ─────────────────────────────────────────────────────────────────────────────
-- 10 — Input, touchpad, mouse, cursor, gestures
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/Configuring/Basics/Variables/#input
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

-- Three fingers sideways scroll the strip of windows, up and down change workspace.
hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move" })
hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })
