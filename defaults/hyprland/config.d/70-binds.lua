-- ─────────────────────────────────────────────────────────────────────────────
-- 70 — Key bindings
-- ─────────────────────────────────────────────────────────────────────────────
-- Docs: https://wiki.hypr.land/configuring/core/binds/
--       https://wiki.hypr.land/configuring/core/dispatchers/
--
-- iNiR's shell keys are the same as on Niri; window keys follow the layout of
-- the workspace in front (see 20-layout.lua). iNiR's own actions go through
-- `inir <target> <function>`; `inir --help` lists them. Rebind or remove a key
-- in 90-user-extra.lua:
--   hl.unbind("SUPER + T")
--   hl.bind("SUPER + T", hl.dsp.exec_cmd("kitty"), { description = "Apps: Terminal" })
-- iNiR's cheatsheet (Mod+/) shows each bind by its description,
-- "Section: what it does".
--
-- What the layout keys do:
--   Mod+R      dwindle: turn the split   master: move the main window round
--              scrolling: next column width
--   Mod+C      dwindle: swap the split   master: swap with the main window
--              scrolling: centre the column
--   Mod+- / =  shrink or grow the split, main window or column
--   Mod+[ / ]  scrolling: take in or push out a window
--              master and monocle: previous or next window
--   Mod+Shift+Tab  next layout for this workspace
-- ─────────────────────────────────────────────────────────────────────────────

local mod = "SUPER"

local function key(combo)
    return (combo:gsub("%f[%w]Mod%f[%W]", mod))
end

local function inir(args)
    return hl.dsp.exec_cmd("inir " .. args)
end

local function layout()
    local workspace = hl.get_active_workspace()
    return workspace and workspace.tiled_layout or ""
end

local function laid(dispatcher)
    hl.dispatch(dispatcher)
    hl.dispatch(hl.dsp.event("inir layout"))
end

local function per_layout(messages)
    return function()
        local message = messages[layout()]
        if type(message) == "string" then laid(hl.dsp.layout(message))
        elseif message then laid(message) end
    end
end

local function sideways(direction)
    return per_layout({
        scrolling = "swapcol " .. direction:sub(1, 1),
        dwindle = hl.dsp.window.move({ direction = direction }),
        master = hl.dsp.window.move({ direction = direction }),
        monocle = hl.dsp.layout(direction == "left" and "cycleprev" or "cyclenext"),
    })
end

local function upright(direction)
    return function() laid(hl.dsp.window.move({ direction = direction })) end
end

local section = "Other"

local function bind(combo, dispatcher, what, opts)
    local options = { description = section .. ": " .. what }
    for name, value in pairs(opts or {}) do options[name] = value end
    hl.bind(key(combo), dispatcher, options)
end

local hold = { locked = true, repeating = true }

section = "System"
bind("Mod + Tab", inir("overview toggle"), "iNiR overview")
bind("Mod + SHIFT + E", inir("session toggle"), "Power menu")
bind("Mod + SHIFT + O", function()
    hl.timer(function() hl.dispatch(hl.dsp.dpms({ action = "off" })) end, { timeout = 500, type = "oneshot" })
end, "Turn screens off")

section = "iNiR shell"
bind("SUPER + G", inir("overlay toggle"), "iNiR overlay")
bind("Mod + space", inir("overview toggle"), "iNiR overview")
bind("Mod + V", inir("clipboard toggle"), "Clipboard")
bind("Mod + ALT + L", inir("lock activate"), "Lock screen", { locked = true })
bind("Mod + CTRL + SHIFT + L", inir("lock focus"), "Focus the lock screen", { locked = true })
bind("Mod + SHIFT + S", inir("region menu"), "Region tools")
bind("CTRL + SHIFT + S", inir("region menu"), "Region tools")
bind("Mod + SHIFT + X", inir("region ocr"), "Read text in a region")
bind("Mod + SHIFT + A", inir("region search"), "Search a region by image")
bind("Mod + SHIFT + R", inir("region recordWithSound"), "Record a region with sound")
bind("Mod + ALT + R", inir("record toggle"), "Record the whole screen with sound")
bind("CTRL + ALT + T", inir("wallpaperSelector toggle"), "Wallpaper selector")
bind("Mod + comma", inir("settings"), "Settings")
bind("Mod + slash", inir("cheatsheet toggle"), "Cheatsheet")
bind("Mod + SHIFT + W", inir("panelFamily cycle"), "Next panel style")
bind("Mod + SHIFT + Q", inir("session toggle"), "Power menu")
bind("CTRL + ALT + F", inir("equalizer toggle"), "Equalizer")
bind("ALT + Tab", inir("altSwitcher next"), "Next window")
bind("ALT + SHIFT + Tab", inir("altSwitcher previous"), "Previous window")

section = "Apps"
bind("Mod + T", inir("terminal"), "Terminal")
bind("Mod + Return", inir("terminal"), "Terminal")
bind("SUPER + E", hl.dsp.exec_cmd("nautilus"), "File manager")
bind("SUPER + W", inir("browser"), "Browser")

section = "Windows"
bind("Mod + Q", inir("close-window"), "Close window")
bind("Mod + D", hl.dsp.window.fullscreen({ mode = "maximized" }), "Maximize window")
bind("Mod + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }), "Fullscreen")
bind("Mod + A", hl.dsp.window.float({ action = "toggle" }), "Toggle floating")
bind("Mod + SHIFT + V", function()
    local window = hl.get_active_window()
    local floating = window ~= nil and window.floating
    hl.dispatch(hl.dsp.window.cycle_next({ tiled = floating, floating = not floating }))
end, "Switch float/tile focus")
bind("Mod + P", hl.dsp.window.pin(), "Pin window on every workspace")
bind("Mod + mouse:272", hl.dsp.window.drag(), "Move window", { mouse = true })
bind("Mod + mouse:273", hl.dsp.window.resize(), "Resize window", { mouse = true })

section = "Layout"
bind("Mod + R", per_layout({ dwindle = "togglesplit", master = "orientationnext", scrolling = "colresize +conf" }), "Turn the split, next column width")
bind("Mod + C", per_layout({ dwindle = "swapsplit", master = "swapwithmaster", scrolling = "center" }), "Swap the split or main window, centre the column")
bind("Mod + minus", per_layout({ dwindle = "splitratio -0.1", master = "mfact -0.05", scrolling = "colresize -0.1" }), "Shrink", { repeating = true })
bind("Mod + equal", per_layout({ dwindle = "splitratio +0.1", master = "mfact +0.05", scrolling = "colresize +0.1" }), "Grow", { repeating = true })
bind("Mod + bracketleft", per_layout({ scrolling = "consume_or_expel prev", master = "cycleprev", monocle = "cycleprev" }), "Take in or push out left, previous window")
bind("Mod + bracketright", per_layout({ scrolling = "consume_or_expel next", master = "cyclenext", monocle = "cyclenext" }), "Take in or push out right, next window")
bind("Mod + SHIFT + Tab", inir("tiling cycle"), "Next layout for this workspace")

section = "Focus"
bind("Mod + Left", hl.dsp.focus({ direction = "left" }), "Focus left")
bind("Mod + Right", hl.dsp.focus({ direction = "right" }), "Focus right")
bind("Mod + Up", hl.dsp.focus({ direction = "up" }), "Focus up")
bind("Mod + Down", hl.dsp.focus({ direction = "down" }), "Focus down")
bind("Mod + H", hl.dsp.focus({ direction = "left" }), "Focus left")
bind("Mod + L", hl.dsp.focus({ direction = "right" }), "Focus right")
bind("Mod + K", hl.dsp.focus({ direction = "up" }), "Focus up")
bind("Mod + J", hl.dsp.focus({ direction = "down" }), "Focus down")

section = "Move"
bind("Mod + SHIFT + Left", sideways("left"), "Move left")
bind("Mod + SHIFT + Right", sideways("right"), "Move right")
bind("Mod + SHIFT + H", sideways("left"), "Move left")
bind("Mod + SHIFT + L", sideways("right"), "Move right")
bind("Mod + SHIFT + Up", upright("up"), "Move up")
bind("Mod + SHIFT + Down", upright("down"), "Move down")
bind("Mod + SHIFT + K", upright("up"), "Move up")
bind("Mod + SHIFT + J", upright("down"), "Move down")

section = "Monitors"
bind("Mod + CTRL + Left", hl.dsp.focus({ monitor = "l" }), "Focus monitor left")
bind("Mod + CTRL + Right", hl.dsp.focus({ monitor = "r" }), "Focus monitor right")
bind("Mod + CTRL + Up", hl.dsp.focus({ monitor = "u" }), "Focus monitor up")
bind("Mod + CTRL + Down", hl.dsp.focus({ monitor = "d" }), "Focus monitor down")
bind("Mod + CTRL + SHIFT + Left", hl.dsp.window.move({ monitor = "l" }), "Move to monitor left")
bind("Mod + CTRL + SHIFT + Right", hl.dsp.window.move({ monitor = "r" }), "Move to monitor right")
bind("Mod + CTRL + SHIFT + Up", hl.dsp.window.move({ monitor = "u" }), "Move to monitor up")
bind("Mod + CTRL + SHIFT + Down", hl.dsp.window.move({ monitor = "d" }), "Move to monitor down")

section = "Workspaces"
for i = 1, 9 do
    bind("Mod + " .. i, hl.dsp.focus({ workspace = i }), "Focus workspace " .. i)
    bind("Mod + CTRL + " .. i, hl.dsp.window.move({ workspace = i }), "Move to workspace " .. i)
end
bind("Mod + Page_Down", hl.dsp.focus({ workspace = "r+1" }), "Next workspace")
bind("Mod + Page_Up", hl.dsp.focus({ workspace = "r-1" }), "Previous workspace")
bind("Mod + mouse_down", hl.dsp.focus({ workspace = "r+1" }), "Next workspace")
bind("Mod + mouse_up", hl.dsp.focus({ workspace = "r-1" }), "Previous workspace")
bind("Mod + CTRL + Page_Down", hl.dsp.window.move({ workspace = "r+1" }), "Move to next workspace")
bind("Mod + CTRL + Page_Up", hl.dsp.window.move({ workspace = "r-1" }), "Move to previous workspace")
bind("Mod + CTRL + mouse_down", hl.dsp.window.move({ workspace = "r+1" }), "Move to next workspace")
bind("Mod + CTRL + mouse_up", hl.dsp.window.move({ workspace = "r-1" }), "Move to previous workspace")
bind("Mod + mouse_right", hl.dsp.focus({ direction = "right" }), "Focus right")
bind("Mod + mouse_left", hl.dsp.focus({ direction = "left" }), "Focus left")
bind("Mod + grave", hl.dsp.workspace.toggle_special("scratchpad"), "Show the scratchpad")
bind("Mod + SHIFT + grave", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }), "Send window to the scratchpad")

section = "Screenshots"
bind("Print", inir("region screenshot"), "Screenshot a region")
bind("CTRL + Print", inir("region screen"), "Screenshot the screen")
bind("Mod + Print", inir("region screen"), "Screenshot the screen")
bind("ALT + Print", inir("region window"), "Screenshot the window")

section = "Volume, brightness, media"
bind("XF86AudioRaiseVolume", inir("audio volumeUp"), "Volume up", hold)
bind("XF86AudioLowerVolume", inir("audio volumeDown"), "Volume down", hold)
bind("XF86AudioMute", inir("audio mute"), "Mute audio", { locked = true })
bind("XF86AudioMicMute", inir("audio micMute"), "Mute microphone", { locked = true })
bind("XF86MonBrightnessUp", inir("brightness increment"), "Brightness up", hold)
bind("XF86MonBrightnessDown", inir("brightness decrement"), "Brightness down", hold)
bind("XF86AudioPlay", inir("mpris playPause"), "Play or pause")
bind("XF86AudioPause", inir("mpris playPause"), "Play or pause")
bind("XF86AudioNext", inir("mpris next"), "Next track")
bind("XF86AudioPrev", inir("mpris previous"), "Previous track")
bind("Mod + CTRL + space", inir("mpris playPause"), "Play or pause")
bind("Mod + SHIFT + P", inir("mpris playPause"), "Play or pause")
bind("Mod + ALT + N", inir("mpris next"), "Next track")
bind("Mod + SHIFT + N", inir("mpris next"), "Next track")
bind("Mod + ALT + P", inir("mpris previous"), "Previous track")
bind("Mod + SHIFT + B", inir("mpris previous"), "Previous track")
bind("Mod + SHIFT + M", inir("audio mute"), "Mute audio")
