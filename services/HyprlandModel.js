.pragma library
.import "UmbrielModel.js" as UmbrielModel

const snapshotRequest = "[[BATCH]]j/monitors all;j/workspaces;j/clients;j/devices;j/activewindow;j/getoption decoration:blur:enabled;repl "
    + "local o = {} for _, w in ipairs(hl.get_windows()) do local l = w.layout "
    + "if type(l) == \"table\" and l.column then o[#o+1] = w.address .. \" \" .. l.column.index .. \" \" .. l.index_in_column end end "
    + "return table.concat(o, \",\")"

function newIds() {
    const ids = UmbrielModel.newIds()
    ids.addressOf = {}
    ids.windowAt = {}
    ids.workspaceRef = {}
    ids.monitorName = {}
    ids.urgent = {}
    ids.layoutNames = null
    return ids
}

function address(text) {
    return String(text ?? "").trim().replace(/^0x/i, "").toLowerCase()
}

function windowAt(ids, text) {
    const key = address(text)
    return key.length > 0 && key !== "0" ? ids.windowAt[key] ?? null : null
}

function markUrgent(ids, text) {
    const key = address(text)
    if (key.length > 0) ids.urgent[key] = true
}

function _special(name) {
    return String(name ?? "").startsWith("special:")
}

function _workspaceKey(workspace) {
    return Number(workspace?.id) > 0 ? "#" + Number(workspace.id) : "name:" + String(workspace?.name ?? "")
}

function _workspaceRef(workspace) {
    return Number(workspace?.id) > 0 ? Number(workspace.id) : "name:" + String(workspace?.name ?? "")
}

function _transform(t) {
    return ["Normal", "_90", "_180", "_270", "Flipped", "Flipped90", "Flipped180", "Flipped270"][Number(t) & 7] ?? "Normal"
}

function outputs(ids, list) {
    const result = {}
    ids.monitorName = {}
    for (const m of (Array.isArray(list) ? list : [])) {
        ids.monitorName[m.id] = m.name
        const scale = Number(m.scale) > 0 ? Number(m.scale) : 1
        const turned = (Number(m.transform) & 1) === 1
        const refresh = Math.round(Number(m.refreshRate ?? 0) * 1000)
        const modes = (Array.isArray(m.availableModes) ? m.availableModes : []).map(text => {
            const mode = String(text).match(/^(\d+)x(\d+)@([\d.]+)Hz$/)
            return mode ? { width: Number(mode[1]), height: Number(mode[2]), refresh_rate: Math.round(Number(mode[3]) * 1000), is_preferred: false } : null
        }).filter(mode => mode !== null)
        const current = modes.findIndex(mode => mode.width === m.width && mode.height === m.height && Math.abs(mode.refresh_rate - refresh) <= 10)
        result[m.name] = {
            name: m.name,
            make: m.make ?? "",
            model: m.model ?? "",
            serial: m.serial || null,
            physical_size: [Number(m.physicalWidth ?? 0), Number(m.physicalHeight ?? 0)],
            modes: modes,
            current_mode: current >= 0 ? current : null,
            vrr_supported: !!m.hardwareDetails?.vrrCapable,
            vrr_enabled: !!m.vrr,
            logical: m.disabled ? null : {
                x: Number(m.x ?? 0), y: Number(m.y ?? 0),
                width: Math.round((turned ? m.height : m.width) / scale), height: Math.round((turned ? m.width : m.height) / scale),
                scale: scale, transform: _transform(m.transform)
            },
            is_focused: !!m.focused,
            powered: m.dpmsStatus !== false
        }
    }
    ids.outputs = result
    return result
}

function _columns(text) {
    const result = {}
    for (const part of String(text ?? "").split(",")) {
        const fields = part.trim().split(/\s+/)
        if (fields.length === 3) result[address(fields[0])] = [Number(fields[1]) + 1, Number(fields[2]) + 1]
    }
    return result
}

function _grid(clients) {
    const byWorkspace = {}
    for (const c of clients) {
        const key = _workspaceKey(c.workspace)
        if (!byWorkspace[key]) byWorkspace[key] = []
        byWorkspace[key].push(c)
    }
    const result = {}
    for (const key in byWorkspace) {
        const tiles = byWorkspace[key]
        const left = c => Math.round(Number(c.at?.[0] ?? 0))
        const xs = Array.from(new Set(tiles.map(left))).sort((a, b) => a - b)
        for (const c of tiles) {
            const row = tiles.filter(o => left(o) === left(c) && Number(o.at?.[1] ?? 0) < Number(c.at?.[1] ?? 0)).length
            result[address(c.address)] = [xs.indexOf(left(c)) + 1, row + 1]
        }
    }
    return result
}

function windows(ids, clients, focusedAddress, columns, now) {
    const entries = (Array.isArray(clients) ? clients : []).filter(c => c?.mapped !== false && c?.stableId)
    UmbrielModel._prune(ids.window, entries.map(c => String(c.stableId)))
    const placed = _columns(columns)
    const grid = _grid(entries.filter(c => !c.floating && !_special(c.workspace?.name) && !placed[address(c.address)]))
    const focused = address(focusedAddress)
    const urgent = {}
    const stamps = {}
    const result = []
    ids.addressOf = {}
    ids.windowAt = {}
    for (const c of entries) {
        const key = String(c.stableId)
        const at = address(c.address)
        const id = UmbrielModel._num(ids.window, key)
        ids.addressOf[id] = "0x" + at
        ids.windowAt[at] = id
        const special = _special(c.workspace?.name)
        const output = ids.monitorName[c.monitor] ?? ""
        const box = ids.outputs[output]?.logical
        const isFocused = at === focused
        if (ids.urgent[at] && !isFocused) urgent[at] = true
        const seen = ids.focusStamp[key]
        const stamp = isFocused && !seen?.active ? now : (seen?.at ?? now - 1 - Number(c.focusHistoryID ?? 0))
        stamps[key] = { at: stamp, active: isFocused }
        const size = Array.isArray(c.size) ? c.size : [0, 0]
        result.push({
            id: id,
            title: c.title ?? "",
            app_id: c.class ?? "",
            pid: c.pid > 0 ? c.pid : null,
            workspace_id: special ? null : UmbrielModel._num(ids.workspace, _workspaceKey(c.workspace)),
            is_focused: isFocused,
            is_floating: !!c.floating,
            is_urgent: !!urgent[at],
            focus_timestamp: { secs: Math.floor(stamp / 1000), nanos: (stamp % 1000) * 1e6 },
            layout: {
                pos_in_scrolling_layout: c.floating || special ? null : (placed[at] ?? grid[at] ?? null),
                tile_size: size,
                window_size: size,
                tile_pos_in_workspace_view: c.visible !== false && box && Array.isArray(c.at) ? [c.at[0] - box.x, c.at[1] - box.y] : null,
                window_offset_in_tile: [0, 0]
            },
            is_fullscreen: (Number(c.fullscreen) & 2) === 2,
            is_maximized: (Number(c.fullscreen) & 1) === 1,
            is_pinned: !!c.pinned,
            is_visible: c.visible !== false,
            scratchpad: special ? String(c.workspace.name).slice(8) : "",
            tabbed: Array.isArray(c.grouped) && c.grouped.length > 1,
            tab_hidden: !!c.hidden,
            output: output,
            umbriel_id: key
        })
    }
    ids.urgent = urgent
    ids.focusStamp = stamps
    return result
}

function workspaces(ids, list, monitors, windowList) {
    const shown = {}
    let focusedOutput = ""
    for (const m of (Array.isArray(monitors) ? monitors : [])) {
        shown[m.name] = _workspaceKey(m.activeWorkspace)
        if (m.focused) focusedOutput = m.name
    }
    const known = Object.keys(ids.outputs).length > 0
    const entries = (Array.isArray(list) ? list : [])
        .filter(w => w.type !== "special" && !_special(w.name) && (!known || ids.outputs[w.monitor]?.logical))
    UmbrielModel._prune(ids.workspace, entries.map(_workspaceKey))
    const top = {}
    for (const w of entries) {
        if (Number(w.id) > 0) top[w.monitor] = Math.max(top[w.monitor] ?? 0, Number(w.id))
    }
    const urgent = {}
    for (const win of (Array.isArray(windowList) ? windowList : [])) {
        if (win.is_urgent && win.workspace_id !== null) urgent[win.workspace_id] = true
    }
    const named = {}
    ids.workspaceRef = {}
    return entries.map(w => {
        const key = _workspaceKey(w)
        const id = UmbrielModel._num(ids.workspace, key)
        const numbered = Number(w.id) > 0
        if (!numbered) named[w.monitor] = (named[w.monitor] ?? 0) + 1
        const active = shown[w.monitor] === key
        ids.workspaceRef[id] = _workspaceRef(w)
        return {
            id: id,
            idx: numbered ? Number(w.id) : (top[w.monitor] ?? 0) + named[w.monitor],
            name: numbered && String(w.name) === String(w.id) ? null : String(w.name ?? ""),
            output: w.monitor,
            is_active: active,
            is_focused: active && w.monitor === focusedOutput,
            is_urgent: !!urgent[id],
            active_window_id: windowAt(ids, w.lastwindow),
            layout: w.tiledLayout ?? "scrolling",
            window_count: Number(w.windows ?? 0)
        }
    })
}

function bindsFrom(binds) {
    const modifiers = ["Shift", "Caps", "Ctrl", "Alt", "Mod2", "Mod3", "Super", "Mod5"]
    const groups = new Map()
    for (const bind of binds) {
        let key = bind.key || (bind.keycode > 0 ? `code:${bind.keycode}` : "")
        if (!key) continue
        if (/^[a-z]$/.test(key) || /^(space|slash|comma|period|home|end|escape|return|tab|print)$/i.test(key))
            key = key[0].toUpperCase() + key.slice(1)
        const desc = String(bind.description ?? "").trim()
        const split = desc.indexOf(": ")
        const name = bind.submap || (split > 0 ? desc.slice(0, split) : "Other")
        const comment = split > 0 ? desc.slice(split + 2) : desc
        if (!groups.has(name)) groups.set(name, { name: name, children: [{ keybinds: [] }] })
        const mods = modifiers.filter((_, i) => bind.modmask & (1 << i))
        groups.get(name).children[0].keybinds.push({ mods: mods, key: key, comment: comment })
    }
    return Array.from(groups.values())
}

function layoutCatalog(text) {
    const result = {}
    let section = ""
    for (const line of String(text ?? "").split("\n")) {
        if (line.startsWith("!")) {
            section = line.slice(1).trim()
            continue
        }
        const entry = line.match(/^\s+(\S+)\s+(.+)$/)
        if (!entry) continue
        if (section === "layout") {
            result[entry[1]] = entry[2].trim()
        } else if (section === "variant") {
            const owned = entry[2].match(/^(\S+):\s*(.+)$/)
            if (owned) result[owned[1] + ":" + entry[1]] = owned[2].trim()
        }
    }
    return result
}

function keyboardLayouts(devices, catalog) {
    const keyboards = Array.isArray(devices?.keyboards) ? devices.keyboards : []
    const main = keyboards.find(k => k.main) ?? keyboards[0]
    if (!main) return { names: [], current_idx: 0, codes: 0 }
    const codes = String(main.layout ?? "").split(",").map(code => code.trim())
    const variants = String(main.variant ?? "").split(",").map(variant => variant.trim())
    const index = Number(main.active_layout_index ?? 0)
    const names = codes.map((code, i) => {
        if (i === index && main.active_keymap) return String(main.active_keymap)
        const variant = variants[i] ?? ""
        return (catalog ?? {})[variant.length > 0 ? code + ":" + variant : code] ?? (catalog ?? {})[code] ?? code
    })
    return { names: names, current_idx: isNaN(index) ? 0 : index, codes: codes.length }
}

function _q(text) {
    return "\"" + String(text ?? "").replace(/[\\"]/g, c => "\\" + c)
        .replace(/[\x00-\x1f\x7f]/g, c => "\\" + String(c.charCodeAt(0)).padStart(3, "0")) + "\""
}

function _t(fields) {
    const parts = []
    for (const name in fields) {
        const value = fields[name]
        if (value === undefined || value === null) continue
        parts.push(name + " = " + (typeof value === "number" || typeof value === "boolean" ? String(value) : _q(value)))
    }
    return "{ " + parts.join(", ") + " }"
}

function _d(call) {
    return "eval hl.dispatch(" + call + ")"
}

function cursorZoom(factor) {
    return "eval hl.config({ cursor = { zoom_factor = " + Math.max(1, Number(factor) || 1).toFixed(2) + " } })"
}

function _width(change) {
    let fraction = null
    let sign = ""
    if (typeof change === "string") {
        const m = change.match(/^([+-]?)(\d+(?:\.\d+)?)%$/)
        if (!m) return null
        sign = m[1]
        fraction = Number(m[2]) / 100
    } else if (change?.SetProportion !== undefined) {
        fraction = Number(change.SetProportion) / 100
    } else if (change?.AdjustProportion !== undefined) {
        const value = Number(change.AdjustProportion) / 100
        sign = value < 0 ? "-" : "+"
        fraction = Math.abs(value)
    }
    return fraction === null || isNaN(fraction) ? null : "colresize " + sign + fraction
}

function workspaceRule(ids, workspaceId, layout, orientation) {
    const ref = ids.workspaceRef[workspaceId]
    if (ref === undefined) return null
    const options = orientation ? ", layout_opts = " + _t({ orientation: orientation }) : ""
    return "eval hl.workspace_rule({ workspace = " + _q(String(ref)) + ", layout = " + _q(layout) + options + " })"
}

function actionRequests(ids, request, ctx) {
    const body = request?.Action
    if (!body || typeof body !== "object") return []
    const name = Object.keys(body)[0]
    const args = body[name] ?? {}
    const given = id => id !== undefined && id !== null
    const win = id => given(id) && ids.addressOf[id] ? "address:" + ids.addressOf[id] : undefined
    const lost = id => given(id) && !ids.addressOf[id]
    const ws = reference => {
        const r = reference ?? {}
        if (r.Index !== undefined) return Number(r.Index)
        if (r.Name !== undefined) return "name:" + String(r.Name)
        if (r.Id !== undefined) return ids.workspaceRef[r.Id]
        return undefined
    }
    const onWindow = (id, call, fields) => lost(id) ? [] : [_d(call + "(" + _t(Object.assign({ window: win(id) }, fields ?? {})) + ")")]
    const layout = message => [_d("hl.dsp.layout(" + _q(message) + ")")]
    const pad = args.scratchpad || "scratchpad"
    switch (name) {
    case "FocusWindow": return given(args.id) && !lost(args.id) ? [_d("hl.dsp.focus(" + _t({ window: win(args.id) }) + ")")] : []
    case "CloseWindow": return onWindow(args.id, "hl.dsp.window.close")
    case "ToggleWindowFloating": return onWindow(args.id, "hl.dsp.window.float", { action: "toggle" })
    case "FullscreenWindow": return onWindow(args.id, "hl.dsp.window.fullscreen", { action: "toggle", mode: "fullscreen" })
    case "MaximizeColumn": return [_d("hl.dsp.window.fullscreen(" + _t({ action: "toggle", mode: "maximized" }) + ")")]
    case "MoveWindowToScratchpad": return onWindow(args.id, "hl.dsp.window.move", { workspace: "special:" + pad, follow: false })
    case "RestoreWindowFromScratchpad": {
        const target = ctx.activeWorkspaceRef()
        return target === undefined ? [] : onWindow(args.id, "hl.dsp.window.move", { workspace: target })
    }
    case "ToggleScratchpad": return [_d("hl.dsp.workspace.toggle_special(" + _q(pad) + ")")]
    case "FocusWorkspace": {
        const target = ws(args.reference)
        return target === undefined ? [] : [_d("hl.dsp.focus(" + _t({ workspace: target }) + ")")]
    }
    case "MoveWindowToWorkspace": {
        const target = ws(args.reference)
        return target === undefined ? [] : onWindow(args.window_id, "hl.dsp.window.move", { workspace: target, follow: args.focus !== false })
    }
    case "MoveColumnToWorkspace": {
        const target = ws(args.reference)
        return target === undefined ? [] : [_d("hl.dsp.window.move(" + _t({ workspace: target, follow: args.focus !== false }) + ")")]
    }
    case "MoveWindowToMonitor": return args.output ? onWindow(args.id, "hl.dsp.window.move", { monitor: String(args.output) }) : []
    case "PowerOffMonitors": return ["eval hl.timer(function() hl.dispatch(hl.dsp.dpms({ action = \"off\" })) end, { timeout = 500, type = \"oneshot\" })"]
    case "PowerOnMonitors": return [_d("hl.dsp.dpms({ action = \"on\" })")]
    case "Quit": return [_d("hl.dsp.exit()")]
    case "FocusWorkspaceUp": return [_d("hl.dsp.focus({ workspace = \"r-1\" })")]
    case "FocusWorkspaceDown": return [_d("hl.dsp.focus({ workspace = \"r+1\" })")]
    case "FocusWorkspacePrevious": return [_d("hl.dsp.focus({ workspace = \"previous\" })")]
    case "FocusColumnLeft": return [_d("hl.dsp.focus({ direction = \"l\" })")]
    case "FocusColumnRight": return [_d("hl.dsp.focus({ direction = \"r\" })")]
    case "FocusWindowUp": return [_d("hl.dsp.focus({ direction = \"u\" })")]
    case "FocusWindowDown": return [_d("hl.dsp.focus({ direction = \"d\" })")]
    case "MoveColumnLeft": return layout("swapcol l")
    case "MoveColumnRight": return layout("swapcol r")
    case "MoveWindowUp": return [_d("hl.dsp.window.move({ direction = \"u\" })")]
    case "MoveWindowDown": return [_d("hl.dsp.window.move({ direction = \"d\" })")]
    case "CenterColumn": return layout("center")
    case "ConsumeWindowIntoColumn": return layout("consume")
    case "ExpelWindowFromColumn": return layout("expel")
    case "ConsumeOrExpelWindowLeft": return layout("consume_or_expel prev")
    case "ConsumeOrExpelWindowRight": return layout("consume_or_expel next")
    case "SwitchPresetColumnWidth": return layout("colresize +conf")
    case "SetColumnWidth": {
        const message = _width(args.change ?? args)
        return message ? layout(message) : []
    }
    case "SwitchLayout": {
        const choice = args.layout ?? "Next"
        if (choice === "Next") return ["switchxkblayout current next"]
        if (choice === "Prev") return ["switchxkblayout current prev"]
        return choice?.Index !== undefined ? ["switchxkblayout current " + Number(choice.Index)] : []
    }
    case "Spawn": return Array.isArray(args.command) && args.command.length > 0
        ? [_d("hl.dsp.exec_cmd(" + _q(args.command.map(p => /^[\w@%+=:,./-]+$/.test(p) ? p : "'" + String(p).replace(/'/g, "'\\''") + "'").join(" ")) + ")")] : []
    }
    return []
}

const _mods = [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Shift"]]
const _keys = { "mouse_down": "WheelScrollDown", "mouse_up": "WheelScrollUp", "mouse_left": "WheelScrollLeft",
    "mouse_right": "WheelScrollRight", "mouse:272": "MouseLeft", "mouse:273": "MouseRight", "mouse:274": "MouseMiddle",
    "space": "Space", "comma": "Comma", "period": "Period", "slash": "Slash", "grave": "Grave", "minus": "Minus",
    "equal": "Equal", "bracketleft": "BracketLeft", "bracketright": "BracketRight", "semicolon": "Semicolon",
    "apostrophe": "Apostrophe", "backslash": "Backslash", "escape": "Escape" }

function _bindLines(list) {
    const result = []
    for (const bind of (Array.isArray(list) ? list : [])) {
        if (String(bind?.submap ?? "").length > 0 || !bind?.key) continue
        const text = String(bind.description ?? "").trim()
        const split = text.indexOf(": ")
        const dispatcher = String(bind.dispatcher ?? "").match(/^HL\.Dispatcher\(([^)]+)\)$/)?.[1] ?? ""
        const what = split > 0 ? text.slice(split + 2) : text.length > 0 ? text
            : dispatcher.length > 0 ? dispatcher.charAt(0).toUpperCase() + dispatcher.slice(1).replace(/_/g, " ") : ""
        if (what.length === 0) continue
        const mask = Number(bind.modmask ?? 0)
        const key = _keys[String(bind.key).toLowerCase()] ?? String(bind.key)
        const mods = _mods.filter(pair => (mask & pair[0]) !== 0).map(pair => pair[1])
        result.push({ heading: split > 0 ? text.slice(0, split) : "Other", what: what, mods: mods, key: key,
            combo: mods.map(mod => mod === "Super" ? "Mod" : mod).concat([key]).join("+"),
            options: [bind.locked ? "allow-when-locked=true" : "", bind.repeat ? "repeat=true" : ""].filter(o => o.length > 0).join(" ") })
    }
    return result
}

function bindsFrom(list) {
    const groups = []
    const index = {}
    for (const bind of _bindLines(list)) {
        if (!(bind.heading in index)) {
            index[bind.heading] = groups.length
            groups.push({ name: bind.heading, children: [{ keybinds: [] }] })
        }
        groups[index[bind.heading]].children[0].keybinds.push({ mods: bind.mods, key: bind.key, comment: bind.what })
    }
    return groups
}

function bindListFrom(list) {
    const binds = []
    const categories = []
    for (const bind of _bindLines(list)) {
        let category = categories.find(entry => entry.name === bind.heading)
        if (!category) {
            category = { name: bind.heading, binds: [] }
            categories.push(category)
        }
        category.binds.push(binds.length)
        binds.push({ key_combo: bind.combo, options: bind.options, action: bind.what, action_raw: bind.what,
            category: bind.heading, description: bind.what, commented: false })
    }
    return { binds: binds, categories: categories }
}
