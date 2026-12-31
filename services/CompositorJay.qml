pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "JayKeymap.js" as JayKeymap

Scope {
    id: root
    required property var config
    property string path: ""
    property bool ready: false
    property var settings: ({})
    property var factorySettings: null
    property bool factoryAsked: false
    property var queue: []
    property var writing: null
    property var geometryChange: null
    property bool outputRefreshPending: false
    readonly property bool busy: writing !== null || queue.length > 0 || geometryChange !== null

    readonly property var keys: ({
        "spacing": "theme.border-width",
        "border-style": "theme.container-borders",
        "border-color": "theme.border-color",
        "focused-border-color": "theme.focused-border-color",
        "titles": "show-titles",
        "title-size": "theme.title-height",
        "title-font": "theme.title-font",
        "title-icons": "theme.show-window-icons",
        "grayscale-icons": "theme.window-icons-grayscale",
        "focused-title-color": "theme.focused-title-bg-color",
        "unfocused-title-color": "theme.unfocused-title-bg-color",
        "reuse-split": "split-reuses-container",
        "drag-tiles": "ui-drag.enabled",
        "drag-threshold": "ui-drag.threshold",
        "pin-icon": "float.show-pin-icon",
        "workspace-order": "workspace-display-order",
        "same-workspace": "focus-history.same-workspace",
        "visible-history": "focus-history.only-visible",
        "focus-pointer": "focus-follows-mouse",
        "pointer-focus": "unstable-mouse-follows-focus",
        "output-focus": "fallback-output-mode",
        "cursor-size": "cursor-size",
        "hardware-cursor": "use-hardware-cursor",
        "middle-paste": "middle-click-paste",
        "simple-im": "simple-im.enabled",
        "keyboard-layout": "keymap.rmlvo.layout",
        "keyboard-variant": "keymap.rmlvo.variants",
        "keyboard-options": "keymap.rmlvo.options",
        "repeat-rate": "repeat-rate.rate",
        "repeat-delay": "repeat-rate.delay",
        "transaction-timeout": "transactions.transaction-timeout.millis",
        "configure-timeout": "transactions.configure-timeout.millis",
        "transaction-common": "transactions.timeout.millis",
        "session-management": "session-management.enabled",
        "direct-scanout": "direct-scanout",
        "graphics-api": "gfx-api",
        "explicit-sync": "explicit-sync",
        "tearing": "tearing.mode",
        "vrr": "vrr.mode",
        "color-management": "color-management.enabled",
        "xwayland-scaling": "xwayland.scaling-mode",
        "auto-reload": "auto-reload"
    })

    function readKey(key: string): var {
        return root.lookup(root.settings, key)
    }
    function lookup(data: var, key: string): var {
        let value = data
        for (const part of key.split(".")) value = value?.[part]
        return value
    }
    function factory(spec: var): var {
        if (!root.factorySettings || !root.keys[spec.key]) return undefined
        return root.lookup(root.factorySettings, root.keys[spec.key])
    }
    function has(key: string): bool {
        if (key === "output-tearing" || key === "output-vrr") {
            const out = root.config.output
            return Boolean(out?.enabled && (key === "output-tearing" ? out.tearing_mode : out.vrr_supported && out.jay_vrr_mode))
        }
        if (!root.ready || !(key in root.keys)) return false
        if (key === "repeat-rate" || key === "repeat-delay")
            return root.readKey("repeat-rate.rate") !== undefined && root.readKey("repeat-rate.delay") !== undefined
        if (key === "transaction-common")
            return root.readKey("transactions.timeout") !== undefined && !root.readKey("transactions.timeout.micros")
        if (key === "transaction-timeout" || key === "configure-timeout")
            return root.readKey("transactions.timeout") === undefined && !root.readKey(`transactions.${key}.micros`)
        return true
    }
    function value(spec: var): var {
        if (spec.key === "output-tearing" || spec.key === "output-vrr") {
            const out = root.config.output
            const queued = root.queue.find(item => item.output === out?.name && item.key === spec.key)
            if (queued) return queued.value
            if (root.writing?.output === out?.name && root.writing?.key === spec.key) return root.writing.value
            return spec.key === "output-tearing" ? out?.tearing_mode ?? "never" : out?.jay_vrr_mode ?? "never"
        }
        const key = root.keys[spec.key]
        const queued = root.queue.find(item => item.key === key)
        if (queued) return queued.value
        if (root.writing?.key === key) return root.writing.value
        const found = root.readKey(key ?? "")
        if (found !== undefined) return found
        // A keymap written as XKB text still says which layouts it holds.
        if (typeof root.settings.keymap === "string" && spec.key.startsWith("keyboard-")) {
            const written = JayKeymap.read(root.settings.keymap, () => "").layouts
            const parts = spec.key === "keyboard-layout" ? written.map(l => l.layout) : spec.key === "keyboard-variant" ? written.map(l => l.variant) : []
            return parts.some(Boolean) ? parts.join(",") : ""
        }
        if (spec.key === "title-font") return root.readKey("theme.font") ?? spec.fallback
        if (spec.key === "focused-border-color") return root.readKey("theme.border-color") ?? spec.fallback
        return spec.fallback
    }
    function set(spec: var, next: var): void {
        if (!root.has(spec.key)) return
        if (spec.key === "output-tearing" || spec.key === "output-vrr") {
            if (!spec.choices?.some(pick => pick.value === next) || root.value(spec) === next) return
            const out = root.config.output
            root.queue = root.queue.filter(item => item.key !== spec.key || item.output !== out.name).concat([{ key: spec.key, value: next, output: out.name, serial: out.serial ?? "", policy: spec.key.slice(7) }])
            root.config.revision++
            root.next()
            return
        }
        const key = root.keys[spec.key]
        if (spec.kind === "range") {
            next = Number(next)
            if (!Number.isFinite(next) || next < spec.min || next > spec.max) return
            next = Math.round(next)
        } else if (spec.kind === "choice" && !spec.choices?.some(pick => pick.value === next)) return
        else if (spec.kind === "switch") next = next === true
        else if (spec.kind === "text") {
            next = String(next).trim()
            if (spec.key === "keyboard-layout") {
                next = next.split(/[\s,]+/).filter(Boolean).join(",") || "us"
                const known = CompositorService.jayKeyboard?.names ?? {}
                const unknown = Object.keys(known).length ? next.split(",").find(name => !known[name]) : undefined
                if (unknown) { root.fail(Translation.tr("There is no keyboard layout called %1. Try us, es, latam or de.").arg(unknown)); return }
            } else if (!spec.key.startsWith("keyboard-") && (!next.length || (spec.key.endsWith("color") && !/^#(?:[0-9a-f]{3}|[0-9a-f]{4}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(next)))) {
                root.config.error = Translation.tr("Enter a valid Jay colour or font name.")
                root.config.errorFile = root.path
                root.config.revision++
                return
            }
        }
        if (root.value(spec) === next) return
        root.queue = root.queue.filter(item => item.key !== key).concat([{ key: key, value: next }])
        root.config.revision++
        root.next()
    }
    function next(): void {
        if (writer.running || outputWriter.running || root.writing || root.geometryChange || root.config.pending || root.queue.length === 0) return
        root.writing = root.queue[0]
        root.queue = root.queue.slice(1)
        if (root.writing.output) {
            if (root.writing.persistOnly) {
                if (!root.ready) {
                    root.writing = null
                    root.fail(Translation.tr("Applied for this session. Updating the iNiR accelerator is required to save monitor settings."))
                    root.next()
                    return
                }
                writer.command = [root.config.accelRun, "jay-config", "set-output", root.path, root.writing.output, root.writing.serial, root.writing.policy, root.writing.value]
                writer.running = true
                return
            }
            outputWriter.command = ["jay", "randr", "output", root.writing.output, root.writing.policy, "set-mode", root.writing.value]
            outputWriter.running = true
            return
        }
        writer.command = [root.config.accelRun, "jay-config", "set", root.path, root.writing.key, JSON.stringify(root.writing.value)]
        writer.running = true
    }
    function nativeTransform(value: string): string {
        return value === "normal" ? "none" : value === "flipped" ? "flip" : value.startsWith("flipped-") ? "flip-rotate-" + value.slice(8) : "rotate-" + value
    }
    function randrFailed(code: int, stderr: string): bool {
        return code !== 0 || /\bERROR jay::/.test(stderr)
    }
    function geometry(out: var, key: string, wanted: string, previous: string): void {
        if (root.busy || !out?.enabled || root.config.pending || !["mode", "scale", "transform"].includes(key)) return
        if (key === "mode" && !out.resolutions.some(res => res.rates.some(rate => `${res.width}x${res.height}@${rate.rate_string}` === wanted))) return
        if (key === "scale" && (!Number.isFinite(Number(wanted)) || Number(wanted) <= 0)) return
        if (key === "transform" && !["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"].includes(wanted)) return
        const value = key === "transform" ? root.nativeTransform(wanted) : wanted
        const back = key === "transform" ? root.nativeTransform(previous) : previous
        root.runGeometry({ output: out.name, serial: out.serial ?? "", key: key, value: value, previous: back }, false)
    }
    function runGeometry(change: var, reverting: bool): void {
        const value = reverting ? change.previous : change.value
        const args = change.key === "mode" ? value.split(/[x@]/) : [value]
        root.geometryChange = { change: change, reverting: reverting }
        geometryWriter.command = ["jay", "randr", "output", change.output, change.key].concat(args)
        geometryWriter.running = true
    }
    function geometryMatches(data: var, change: var, reverting: bool): bool {
        const expected = reverting ? change.previous : change.value
        for (const group of root.connectorGroups(data)) for (const connector of group.connectors ?? []) {
            const out = connector.output
            if (connector.name !== change.output || !out || connector.enabled === false) continue
            if (change.serial && out.serial_number !== change.serial) continue
            if (change.key === "mode") return `${out.mode?.width}x${out.mode?.height}@${(Number(out.mode?.refresh_rate_millihz) / 1000).toFixed(3)}` === expected
            if (change.key === "scale") return Math.abs(Number(out.scale) - Number(expected)) < 0.0001
            if (change.key === "transform") return out.transform === expected
        }
        return false
    }
    function keepGeometry(change: var): void {
        root.queue = [{ output: change.output, serial: change.serial, key: change.key, policy: change.key, value: change.value, persistOnly: true }].concat(root.queue)
        root.next()
    }
    function load(): void {
        if (!root.factoryAsked) { root.factoryAsked = true; factoryReader.running = true }
        if (root.writing || root.queue.length > 0 || reader.running || pathReader.running) return
        pathReader.running = true
    }
    function take(text: string): bool {
        try {
            const parsed = JSON.parse(text)
            if (!parsed || Array.isArray(parsed) || typeof parsed !== "object") throw new Error("Unexpected reply")
            root.settings = parsed
            root.ready = true
            root.config.error = ""
            root.config.errorFile = ""
        } catch (e) {
            root.ready = false
            root.fail(String(text).trim().startsWith("inir-accel") ? Translation.tr("Jay configuration needs a newer iNiR accelerator. Monitor settings still work for this session.") : Translation.tr("The iNiR accelerator did not return valid Jay configuration data."))
            return false
        }
        root.config.revision++
        return true
    }
    function fail(message: string): void {
        root.config.error = message.length ? message : Translation.tr("Jay's configuration could not be read or saved.")
        root.config.errorFile = root.path
        root.config.revision++
    }
    function readOutputs(): void {
        if (outputsReader.running) root.outputRefreshPending = true
        else outputsReader.running = true
    }
    // Jay reports outputs that do not belong to a DRM device separately,
    // including its native virtual outputs. Use the same enumeration for
    // display settings and confirmation of a live geometry change.
    function connectorGroups(data: var): var {
        return (data.drm_devices ?? []).concat([{ connectors: data.unbound_connectors ?? [] }])
    }
    function outputList(data: var): var {
        const result = []
        for (const card of root.connectorGroups(data)) for (const connector of card.connectors ?? []) {
            const out = connector.output
            if (!out) continue
            const resolutions = []
            for (const mode of out.modes ?? []) {
                let res = resolutions.find(r => r.width === mode.width && r.height === mode.height)
                if (!res) resolutions.push(res = { width: mode.width, height: mode.height, rates: [] })
                const rate = mode.refresh_rate_millihz / 1000
                res.rates.push({ rate: rate, rate_string: rate.toFixed(3) })
            }
            const rate = Number(out.mode?.refresh_rate_millihz ?? 0) / 1000
            result.push({ name: connector.name, configName: connector.name, make: out.manufacturer ?? "", model: out.product ?? "", serial: out.serial_number ?? "",
                enabled: connector.enabled !== false, powered: connector.enabled !== false,
                physical_size: [out.width_mm ?? 0, out.height_mm ?? 0], position: { x: out.x ?? 0, y: out.y ?? 0 },
                current_resolution: `${out.mode?.width ?? 0}x${out.mode?.height ?? 0}`, current_rate: rate, current_rate_string: rate.toFixed(3),
                resolutions: resolutions, scale: out.scale ?? 1, transform: String(out.transform ?? "none").replace("flip-rotate-", "flipped-").replace(/^flip$/, "flipped").replace(/^rotate-/, "").replace("none", "normal"),
                vrr_supported: out.vrr_capable === true, vrr_enabled: out.vrr_enabled === true,
                vrr_mode: out.vrr_mode === "never" ? "off" : out.vrr_mode === "always" ? "on" : "on-demand",
                jay_vrr_mode: out.vrr_mode ?? "", tearing_mode: out.tearing_mode ?? "", flip_margin_ms: Number(out.flip_margin_ns ?? 0) / 1000000,
                renderer: card.gfx_api ?? "", hdr_supported: (out.supported_eotfs ?? []).length > 0 })
        }
        return result
    }

    Process {
        id: factoryReader
        command: [root.config.accelRun, "jay-config", "read", Quickshell.shellPath("defaults/jay/config.toml")]
        stdout: StdioCollector { id: factoryOutput }
        onExited: code => {
            if (code !== 0) return
            try { root.factorySettings = JSON.parse(factoryOutput.text); root.config.revision++ } catch (e) {}
        }
    }
    Process {
        id: pathReader
        command: ["jay", "config", "path"]
        stdout: StdioCollector { id: pathOutput }
        stderr: StdioCollector { id: pathError }
        onExited: code => {
            if (code !== 0 || !pathOutput.text.trim().startsWith("/")) { root.fail(pathError.text.trim()); return }
            root.path = pathOutput.text.trim()
            reader.running = true
        }
    }
    Process {
        id: reader
        command: [root.config.accelRun, "jay-config", "read", root.path]
        stdout: StdioCollector { id: readOutput }
        stderr: StdioCollector { id: readError }
        onExited: code => {
            if (code === 0) root.take(readOutput.text)
            else { root.ready = false; root.fail(readError.text.trim()) }
        }
    }
    Process {
        id: writer
        stdout: StdioCollector { id: writeOutput }
        stderr: StdioCollector { id: writeError }
        onExited: code => {
            const output = root.writing?.output
            root.writing = null
            if (code === 0) {
                const wasAutoReload = root.settings["auto-reload"] === true
                if (root.take(writeOutput.text) && !output && (!wasAutoReload || root.settings["auto-reload"] !== true)) root.fail(Translation.tr("Saved. Reload the configuration in Jay's Control Center to apply it."))
            } else root.fail(output ? Translation.tr("Applied for this session, but could not save the monitor setting: %1").arg(writeError.text.trim()) : writeError.text.trim())
            if (output) root.readOutputs()
            root.next()
        }
    }
    Process {
        id: outputWriter
        stderr: StdioCollector { id: outputError }
        onExited: code => {
            const change = root.writing
            const failed = root.randrFailed(code, outputError.text)
            if (!failed && root.ready) {
                writer.command = [root.config.accelRun, "jay-config", "set-output", root.path, change.output, change.serial, change.policy, change.value]
                writer.running = true
                return
            }
            root.writing = null
            if (failed) root.fail(outputError.text.trim())
            else root.fail(Translation.tr("Applied for this session. Updating the iNiR accelerator is required to save monitor settings."))
            root.readOutputs()
            root.config.revision++
            root.next()
        }
    }
    Process {
        id: geometryWriter
        stderr: StdioCollector { id: geometryError }
        onExited: code => {
            if (!root.randrFailed(code, geometryError.text)) {
                geometryVerifier.running = true
                return
            }
            root.geometryChange = null
            root.fail(geometryError.text.trim())
            root.readOutputs()
            root.next()
        }
    }
    Process {
        id: geometryVerifier
        command: ["jay", "--all-json-fields", "--json", "randr", "show"]
        stdout: StdioCollector { id: geometryState }
        onExited: code => {
            const task = root.geometryChange
            let matches = false
            if (code === 0) {
                try { matches = root.geometryMatches(JSON.parse(geometryState.text), task.change, task.reverting) } catch (e) {}
            }
            root.geometryChange = null
            if (matches && !task.reverting) root.config.confirmJayDisplay(task.change)
            else if (!matches) {
                root.fail(task.reverting ? Translation.tr("Jay did not restore the previous display setting.") : Translation.tr("Jay did not report the requested display setting. Restoring the previous value."))
                if (!task.reverting) { root.runGeometry(task.change, true); return }
            }
            root.readOutputs()
            root.next()
        }
    }
    Process {
        id: outputsReader
        command: ["jay", "--all-json-fields", "--json", "randr", "show", "--modes"]
        stdout: StdioCollector { id: outputsText }
        onExited: code => {
            if (code !== 0) root.fail(Translation.tr("Could not read Jay monitor information."))
            else try {
                const parsed = JSON.parse(outputsText.text)
                if (!Array.isArray(parsed.drm_devices)) throw new Error("Unexpected reply")
                root.config.takeOutputs(root.outputList(parsed))
            } catch (e) { root.fail(Translation.tr("Jay did not return valid monitor information.")) }
            if (root.outputRefreshPending) {
                root.outputRefreshPending = false
                outputsReader.running = true
            }
        }
    }
}
