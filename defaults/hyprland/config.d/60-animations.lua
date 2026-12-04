-- ─────────────────────────────────────────────────────────────────────────────
-- 60 — Animations
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
--
-- Movement uses springs (critically damped: fast, no overshoot), opening and
-- closing Material's emphasized curves, as iNiR's Niri config does.
-- Turn everything off with: hl.config({ animations = { enabled = false } })
-- ─────────────────────────────────────────────────────────────────────────────

hl.config({ animations = { enabled = true } })

hl.curve("inirDecel", { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1.0 } } })
hl.curve("inirAccel", { type = "bezier", points = { { 0.2, 0.0 }, { 0.0, 1.0 } } })
hl.curve("inirMove", { type = "spring", mass = 1, stiffness = 850, damping = 53.6 })
hl.curve("inirSwitch", { type = "spring", mass = 1, stiffness = 1000, damping = 63.2 })

hl.animation({ leaf = "global", enabled = true, speed = 3, bezier = "inirDecel" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.2, bezier = "inirDecel", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "inirAccel", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, spring = "inirMove" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.2, bezier = "inirDecel" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.6, bezier = "inirAccel" })
hl.animation({ leaf = "fadeSwitch", enabled = true, speed = 2, bezier = "inirDecel" })
hl.animation({ leaf = "fadeDim", enabled = true, speed = 2, bezier = "inirDecel" })
hl.animation({ leaf = "border", enabled = true, speed = 2, bezier = "inirDecel" })
hl.animation({ leaf = "layers", enabled = true, speed = 2.2, bezier = "inirDecel", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, spring = "inirSwitch", style = "slidevert" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.5, bezier = "inirDecel", style = "slidefadevert 20%" })
