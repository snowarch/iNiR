pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Scope {
    id: root

    required property var config

    readonly property bool active: CompositorService.isHyprland
    readonly property string dir: `${Directories.configPath}/hypr`
    readonly property string main: `${root.dir}/hyprland.lua`
    readonly property string ownPath: `${root.dir}/config.d/95-settings.lua`
    readonly property string linkLine: 'pcall(require, "./config.d/95-settings")'
    readonly property var turns: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"]

    property var options: ({})
    property var own: ({})
    property var below: ({})
    property var monitors: ({})
    property bool read: false
    property bool linked: true

    readonly property var keys: ({
        "layout:mode": "general:layout",
        "layout:gaps": { opt: "general:gaps_in", read: root.gap },
        "layout:gap-outer": { opt: "general:gaps_out", read: root.gap },
        "layout:master.position": "master:orientation",
        "layout:master.share": "master:mfact",
        "layout:master.new-is-master": { opt: "master:new_status", read: value => value === "master", write: on => on ? "master" : "slave" },
        "layout:dwindle.toward-pointer": { opt: "dwindle:force_split", read: value => Number(value) === 0, write: on => on ? 0 : 2 },
        "layout:dwindle.keep-split": "dwindle:preserve_split",
        "layout:new-width": "scrolling:column_width",
        "layout:center-focused-column": { opt: "scrolling:focus_fit_method", read: value => Number(value) === 0 ? "always" : "never", write: value => value === "always" ? 0 : 1 },
        "layout:border.enabled": { opt: "general:border_size", read: value => Number(value) > 0, write: on => on ? 2 : 0 },
        "layout:border.width": "general:border_size",
        "layout:shadow.enabled": "decoration:shadow:enabled",
        "layout:shadow.softness": "decoration:shadow:range",
        "window-rules:corner-radius": "decoration:rounding",
        "window-rules:active-opacity": "decoration:active_opacity",
        "window-rules:inactive-opacity": "decoration:inactive_opacity",
        "glass:enabled": "decoration:blur:enabled",
        "glass:radius": "decoration:blur:size",
        "glass:passes": "decoration:blur:passes",
        "glass:noise": "decoration:blur:noise",
        "glass:brightness": "decoration:blur:brightness",
        "glass:contrast": "decoration:blur:contrast",
        "animations:enabled": "animations:enabled",
        "input:keyboard.layout": "input:kb_layout",
        "input:keyboard.variant": "input:kb_variant",
        "input:keyboard.options": "input:kb_options",
        "input:keyboard.repeat-delay": "input:repeat_delay",
        "input:keyboard.repeat-rate": "input:repeat_rate",
        "input:keyboard.numlock": "input:numlock_by_default",
        "input:workspace-auto-back-and-forth": { opt: "binds:workspace_back_and_forth", read: value => Number(value) > 0, write: on => on ? 1 : 0 },
        "input:mouse.accel-speed": "input:sensitivity",
        "input:mouse.accel-profile": { opt: "input:accel_profile", read: value => value === "flat" ? "flat" : "adaptive" },
        "input:mouse.natural-scroll": "input:natural_scroll",
        "input:mouse.left-handed": "input:left_handed",
        "input:touchpad.tap": "input:touchpad:tap-to-click",
        "input:touchpad.natural-scroll": "input:touchpad:natural_scroll",
        "input:touchpad.dwt": "input:touchpad:disable_while_typing",
        "input:touchpad.click-method": { opt: "input:touchpad:clickfinger_behavior", read: on => on === true ? "clickfinger" : "button-areas", write: value => value === "clickfinger" },
        "input:cursor.hide-when-typing": "cursor:hide_on_key_press",
        "input:cursor.hide-after": { opt: "cursor:inactive_timeout", read: seconds => Math.round(Number(seconds) * 1000), write: ms => Math.round(Number(ms) / 1000) },
        "input:focus-follows-mouse": { opt: "input:follow_mouse", read: value => Number(value) === 1, write: on => on ? 1 : 2 },
        "input:warp-mouse-to-focus": { opt: "cursor:no_warps", read: off => off !== true, write: on => !on },
        "input:focus-on-activate": "misc:focus_on_activate",
        "input:middle-click-paste": "misc:middle_click_paste",
        "apps:x11-native": "xwayland:force_zero_scaling",
        "windows:resize-on-border": "general:resize_on_border",
        "windows:tearing": "general:allow_tearing",
        "input:tablet.output": { opt: "input:tablet:output", wants: "tablet", screens: true },
        "input:tablet.left-handed": { opt: "input:tablet:left_handed", wants: "tablet" },
        "input:touch.output": { opt: "input:touchdevice:output", wants: "touch", screens: true }
    })

    function gap(value: var): var {
        const first = Number(String(value).trim().split(/\s+/)[0])
        return isNaN(first) ? value : first
    }
    function plain(value: var): var {
        return value === "[[EMPTY]]" || value === "[[Auto]]" ? "" : value
    }
    function entry(section: string, key: string): var {
        const found = root.keys[section + ":" + key]
        return typeof found === "string" ? { opt: found } : found ?? null
    }
    function has(section: string, key: string): bool {
        const found = root.entry(section, key)
        if (!found || !(found.opt in root.options)) return false
        return !found.wants || root.config.hardware(found.wants)
    }
    function shown(found: var, raw: var, spec: var): var {
        if (raw === undefined || raw === null) return spec.fallback
        const value = root.plain(raw)
        return found.read ? found.read(value) : value
    }
    function current(opt: string): var {
        return opt in root.own ? root.own[opt] : root.options[opt]?.current
    }
    function under(opt: string): var {
        const told = root.options[opt]
        if (!(opt in root.own)) return told?.current
        return opt in root.below ? root.below[opt] : told?.default
    }
    function value(spec: var): var {
        const found = root.entry(spec.comp, spec.key)
        return found ? root.shown(found, root.current(found.opt), spec) : spec.fallback
    }
    function factory(spec: var): var {
        const found = root.entry(spec.comp, spec.key)
        if (!root.read || !found || ["input:tablet:output", "input:touchdevice:output", "input:kb_layout", "input:kb_variant", "input:kb_options"].includes(found.opt)) return undefined
        return root.shown(found, root.under(found.opt), spec)
    }
    function limits(spec: var): var {
        const found = root.entry(spec.comp, spec.key)
        const told = found && !found.read ? root.options[found.opt] : null
        return typeof told?.min === "number" && typeof told?.max === "number" ? { min: told.min, max: told.max } : null
    }
    function set(spec: var, next: var): void {
        const found = root.entry(spec.comp, spec.key)
        if (!found || !root.read) return
        const told = root.options[found.opt] ?? {}
        let written = found.write ? found.write(next) : next
        if (typeof told.current === "number" || typeof told.default === "number") written = Number(written)
        if (typeof written === "number" && typeof told.min === "number" && typeof told.max === "number") written = Math.max(told.min, Math.min(told.max, written))
        const ownNow = Object.assign({}, root.own), belowNow = Object.assign({}, root.below)
        const before = root.under(found.opt)
        if (root.config.same(root.plain(before), written) || root.config.same(root.shown(found, before, spec), next)) {
            delete ownNow[found.opt]
            delete belowNow[found.opt]
        } else {
            if (!(found.opt in ownNow)) belowNow[found.opt] = told.current
            ownNow[found.opt] = written
        }
        root.own = ownNow
        root.below = belowNow
        root.write()
    }

    function luaKey(name: string): string {
        return /^[A-Za-z_][A-Za-z0-9_]*$/.test(name) ? name : `[${JSON.stringify(name)}]`
    }
    function luaValue(value: var): string {
        if (typeof value === "boolean") return value ? "true" : "false"
        if (typeof value === "number") return String(value)
        return JSON.stringify(String(value))
    }
    function luaTable(tree: var, depth: int): string {
        const pad = "    ".repeat(depth + 1)
        const lines = Object.keys(tree).sort().map(name => {
            const item = tree[name]
            const text = typeof item === "object" && item !== null ? root.luaTable(item, depth + 1) : root.luaValue(item)
            return `${pad}${root.luaKey(name)} = ${text},`
        })
        return `{\n${lines.join("\n")}\n${"    ".repeat(depth)}}`
    }
    function text(): string {
        const tree = {}
        for (const opt of Object.keys(root.own)) {
            const path = opt.split(/[:.]/).map(part => part.replace(/-/g, "_"))
            let at = tree
            for (const part of path.slice(0, -1)) at = at[part] = typeof at[part] === "object" ? at[part] : {}
            at[path[path.length - 1]] = root.own[opt]
        }
        const lines = [
            "-- iNiR Settings writes this file: what you change in Settings lands here and loads last.",
            "-- Your own additions go in 90-user-extra.lua; a key set in both follows Settings.",
            "-- inir: " + JSON.stringify({ own: root.own, below: root.below, monitors: root.monitors }),
            ""
        ]
        if (Object.keys(tree).length > 0) lines.push(`hl.config(${root.luaTable(tree, 0)})`, "")
        for (const name of Object.keys(root.monitors).sort()) {
            const rule = root.monitors[name]
            const fields = [`output = ${root.luaValue(name)}`].concat(Object.keys(rule).sort().map(field => `${field} = ${root.luaValue(rule[field])}`))
            lines.push(`hl.monitor({ ${fields.join(", ")} })`)
        }
        return lines.join("\n") + "\n"
    }
    function write(): void {
        root.config.revision++
        if (!root.linked) {
            root.config.error = Translation.tr("hyprland.lua does not load Settings' file: add %1 at its end.").arg(root.linkLine)
            root.config.errorFile = root.main
        }
        if (writer.running) { writer.again = true; return }
        writer.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1.tmp" && mv -f "$1.tmp" "$1" && hyprctl reload >/dev/null', "sh", root.ownPath, root.text()]
        writer.running = true
    }
    function load(): void {
        if (reader.running) reader.again = true
        else reader.running = true
    }
    function link(): void {
        if (root.linked || linker.running) return
        linker.command = ["sh", "-c", 'f="$1"; [ -f "$f" ] || exit 3; printf "\\n%s\\n" "$2" >> "$f" && hyprctl reload >/dev/null', "sh", root.main, root.linkLine]
        linker.running = true
    }
    function take(textRead: string): void {
        const parts = textRead.split("\n@@\n")
        const header = /^-- inir: (.*)$/m.exec(parts[0] ?? "")
        let saved = {}
        try { saved = header ? JSON.parse(header[1]) : {} } catch (e) { saved = {} }
        const options = {}
        try { for (const option of JSON.parse(parts[2] ?? "[]")) options[option.name] = option } catch (e) {}
        const mainText = parts[1] ?? ""
        root.own = saved.own ?? {}
        root.below = saved.below ?? {}
        root.monitors = saved.monitors ?? {}
        root.options = options
        root.linked = mainText.length === 0 || mainText.split("\n").some(line => !line.trim().startsWith("--") && line.includes("95-settings"))
        root.config.linked = root.linked
        let errors = []
        try { errors = JSON.parse(parts[3] ?? "[]").filter(line => String(line).trim().length > 0) } catch (e) {}
        root.config.error = errors.length > 0 ? String(errors[0]) : root.linked ? "" : Translation.tr("hyprland.lua does not load Settings' file: add %1 at its end.").arg(root.linkLine)
        root.config.errorFile = errors.length > 0 ? (String(errors[0]).includes("95-settings") ? root.ownPath : root.main) : root.linked ? "" : root.main
        root.read = true
        root.config.forget("")
        root.config.revision++
    }

    Process {
        id: reader
        property bool again: false
        command: ["sh", "-c", 'cat "$1" 2>/dev/null; printf "\\n@@\\n"; cat "$2" 2>/dev/null; printf "\\n@@\\n"; hyprctl -j descriptions; printf "\\n@@\\n"; hyprctl -j configerrors', "sh", root.ownPath, root.main]
        stdout: StdioCollector { onStreamFinished: root.take(text) }
        onExited: if (reader.again) { reader.again = false; reader.running = true }
    }
    Process {
        id: writer
        property bool again: false
        onExited: {
            if (writer.again) { writer.again = false; root.write(); return }
            settle.restart()
        }
    }
    Process {
        id: linker
        onExited: (code) => {
            if (code !== 0) {
                root.config.error = Translation.tr("hyprland.lua does not load Settings' file: add %1 at its end.").arg(root.linkLine)
                root.config.errorFile = root.main
            }
            root.load()
        }
    }
    Timer {
        id: settle
        interval: 300
        onTriggered: {
            root.load()
            root.config.reload(["outputs"])
        }
    }

    function outputs(list: var): var {
        return (Array.isArray(list) ? list : []).map(out => root.fromHyprland(out))
    }
    function fromHyprland(out: var): var {
        const modes = (out.availableModes ?? []).map(mode => /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(String(mode))).filter(found => found !== null)
            .map(found => ({ width: Number(found[1]), height: Number(found[2]), rate: Number(found[3]), text: found[3] }))
        const resolutions = []
        for (const mode of modes) {
            let res = resolutions.find(entry => entry.width === mode.width && entry.height === mode.height)
            if (!res) resolutions.push(res = { width: mode.width, height: mode.height, rates: [], preferred: resolutions.length === 0 })
            if (!res.rates.some(rate => rate.rate_string === mode.text)) res.rates.push({ rate: mode.rate, rate_string: mode.text, preferred: res.preferred && res.rates.length === 0 })
        }
        const width = Number(out.width ?? 0), height = Number(out.height ?? 0), hz = Number(out.refreshRate ?? 0)
        const near = modes.filter(mode => mode.width === width && mode.height === height).sort((a, b) => Math.abs(a.rate - hz) - Math.abs(b.rate - hz))[0]
        const rule = root.monitors[out.name] ?? {}
        const vrr = rule.vrr !== undefined ? Number(rule.vrr) : out.vrr === true ? 1 : 0
        return {
            name: out.name, make: out.make ?? "", model: out.model ?? "", serial: out.serial ?? "", description: out.description ?? "",
            configName: out.name, enabled: out.disabled !== true, powered: out.dpmsStatus !== false,
            physical_size: [Number(out.physicalWidth ?? 0), Number(out.physicalHeight ?? 0)],
            current_resolution: `${width}x${height}`, current_rate: hz, current_rate_string: near?.text ?? hz.toFixed(2),
            scale: Number(out.scale ?? 1), transform: root.turns[Number(out.transform ?? 0)] ?? "normal",
            position: { x: Number(out.x ?? 0), y: Number(out.y ?? 0) },
            vrr_supported: out.hardwareDetails?.vrrCapable === true, vrr_enabled: out.vrr === true,
            vrr_mode: vrr === 1 ? "on" : vrr >= 2 ? "on-demand" : "off",
            resolutions: resolutions, hdr_supported: false
        }
    }
    function pin(out: var): var {
        const running = out.enabled !== false && out.current_resolution !== "0x0"
        return Object.assign(running ? {
            mode: `${out.current_resolution}@${out.current_rate_string}`,
            position: `${Math.round(out.position.x)}x${Math.round(out.position.y)}`,
            scale: String(out.scale),
            transform: Math.max(0, root.turns.indexOf(root.config.transformOf(out)))
        } : { mode: "preferred", position: "auto", scale: "auto" }, root.monitors[out.name] ?? {})
    }
    function display(out: var, setting: string, wanted: string): var {
        const before = root.monitors[out.name] === undefined ? undefined : Object.assign({}, root.monitors[out.name])
        const rule = root.pin(out)
        if (setting === "mode") rule.mode = wanted
        else if (setting === "scale") rule.scale = String(Number(wanted))
        else if (setting === "transform") rule.transform = Math.max(0, root.turns.indexOf(wanted))
        else if (setting === "on") rule.disabled = !(wanted === "true")
        else if (setting === "vrr") rule.vrr = ({ on: 1, "on-demand": 2 })[wanted] ?? 0
        else return null
        if (rule.disabled === false) delete rule.disabled
        root.monitors = Object.assign({}, root.monitors, { [out.name]: rule })
        root.write()
        return before
    }
    function restore(name: string, before: var): void {
        const next = Object.assign({}, root.monitors)
        if (before === undefined) delete next[name]
        else next[name] = before
        root.monitors = next
        root.write()
    }
    function arrange(layout: var, list: var): void {
        const next = Object.assign({}, root.monitors)
        for (const out of list) if (layout[out.name]) {
            const rule = root.pin(out)
            rule.position = `${Math.round(layout[out.name].x)}x${Math.round(layout[out.name].y)}`
            next[out.name] = rule
        }
        root.monitors = next
        root.write()
    }
}
