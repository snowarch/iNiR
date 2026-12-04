-- ─────────────────────────────────────────────────────────────────────────────
-- 50 — Processes started at login
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/core/autostart/
--
-- The iNiR shell is not here: inir.service starts it with Hyprland's session
-- (hyprland-session.target). A line for it here would give you two shells.
-- ─────────────────────────────────────────────────────────────────────────────

hl.on("hyprland.start", function()
    -- Rebuild the app menu database so KDE and Qt apps see every .desktop entry.
    hl.exec_cmd("systemctl --user import-environment XDG_MENU_PREFIX && kbuildsycoca6")
    -- Where no systemd user manager runs the shell (Void), this starts it.
    hl.exec_cmd("sh ~/.config/quickshell/inir/scripts/lib/runit-session.sh")
    -- Clipboard history for iNiR's clipboard (Mod+V). Text goes through
    -- inir-accel, which strips browser markup.
    hl.exec_cmd("wl-paste --no-newline --type text --watch ~/.config/quickshell/inir/scripts/lib/accel-run clipboard-store")
    hl.exec_cmd("wl-paste --type image --watch ~/.config/quickshell/inir/scripts/clipboard-image-store.sh")
    -- >>> inir-managed-autostart >>>
    -- Managed by iNiR Settings — add or remove entries via Settings › Autostart.
    -- <<< inir-managed-autostart <<<
end)
