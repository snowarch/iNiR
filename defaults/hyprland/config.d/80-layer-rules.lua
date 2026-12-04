-- ─────────────────────────────────────────────────────────────────────────────
-- 80 — Layer rules (iNiR's surfaces)
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/core/rules/layer-rules/
-- `hyprctl layers` lists every surface and its namespace.
--
-- iNiR draws its own blur regions (glass set to Blur), so no layer gets a
-- blanket blur here, and its panels animate themselves.
-- ─────────────────────────────────────────────────────────────────────────────

hl.layer_rule({ name = "inir-own-motion", match = { namespace = "^quickshell" }, no_anim = true })

-- iRiS glass blurs the wallpaper and windows behind it, never only the wallpaper.
hl.layer_rule({ name = "inir-iris-no-xray", match = { namespace = "^quickshell:iris-" }, xray = false })
