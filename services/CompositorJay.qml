pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property var config
    property string path: ""
    property bool ready: false
    property var settings: ({})
    property var queue: []
    property var writing: null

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
        let value = root.settings
        for (const part of key.split(".")) value = value?.[part]
        return value
    }
    function has(key: string): bool {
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
        const key = root.keys[spec.key]
        const queued = root.queue.find(item => item.key === key)
        if (queued) return queued.value
        if (root.writing?.key === key) return root.writing.value
        const found = root.readKey(key ?? "")
        if (found !== undefined) return found
        if (spec.key === "title-font") return root.readKey("theme.font") ?? spec.fallback
        if (spec.key === "focused-border-color") return root.readKey("theme.border-color") ?? spec.fallback
        return spec.fallback
    }
    function set(spec: var, next: var): void {
        if (!root.has(spec.key)) return
        const key = root.keys[spec.key]
        if (spec.kind === "range") {
            next = Number(next)
            if (!Number.isFinite(next) || next < spec.min || next > spec.max) return
            next = Math.round(next)
        } else if (spec.kind === "choice" && !spec.choices?.some(pick => pick.value === next)) return
        else if (spec.kind === "switch") next = next === true
        else if (spec.kind === "text") {
            next = String(next).trim()
            if (!next.length || (spec.key.endsWith("color") && !/^#(?:[0-9a-f]{3}|[0-9a-f]{4}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(next))) {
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
        if (writer.running || root.writing || root.queue.length === 0) return
        root.writing = root.queue[0]
        root.queue = root.queue.slice(1)
        writer.command = [root.config.accelRun, "jay-config", "set", root.path, root.writing.key, JSON.stringify(root.writing.value)]
        writer.running = true
    }
    function load(): void {
        if (root.writing || root.queue.length > 0 || reader.running || pathReader.running) return
        pathReader.running = true
    }
    function take(text: string): void {
        try {
            root.settings = JSON.parse(text)
            root.ready = true
            root.config.error = ""
            root.config.errorFile = ""
        } catch (e) {
            root.fail(String(e))
        }
        root.config.revision++
    }
    function fail(message: string): void {
        root.config.error = message.length ? message : Translation.tr("Jay's configuration could not be read or saved.")
        root.config.errorFile = root.path
        root.config.revision++
    }
    function readOutputs(): void {
        if (!outputsReader.running) outputsReader.running = true
    }
    function outputList(data: var): var {
        const result = []
        for (const card of data.drm_devices ?? []) for (const connector of card.connectors ?? []) {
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
            result.push({ name: connector.name, configName: connector.name, make: out.manufacturer ?? "", model: out.product ?? "",
                enabled: connector.enabled !== false, powered: connector.enabled !== false,
                physical_size: [out.width_mm ?? 0, out.height_mm ?? 0], position: { x: out.x ?? 0, y: out.y ?? 0 },
                current_resolution: `${out.mode?.width ?? 0}x${out.mode?.height ?? 0}`, current_rate: rate, current_rate_string: rate.toFixed(3),
                resolutions: resolutions, scale: out.scale ?? 1, transform: String(out.transform ?? "none").replace("rotate-", "").replace("none", "normal"),
                vrr_supported: out.vrr_capable === true, vrr_enabled: out.vrr_enabled === true,
                vrr_mode: out.vrr_mode === "never" ? "off" : out.vrr_mode === "always" ? "on" : "on-demand",
                renderer: card.gfx_api ?? "", hdr_supported: (out.supported_eotfs ?? []).length > 0 })
        }
        return result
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
            root.writing = null
            if (code === 0) {
                const wasAutoReload = root.settings["auto-reload"] === true
                root.take(writeOutput.text)
                if (!wasAutoReload || root.settings["auto-reload"] !== true) root.fail(Translation.tr("Saved. Reload the configuration in Jay's Control Center to apply it."))
            } else root.fail(writeError.text.trim())
            root.next()
        }
    }
    Process {
        id: outputsReader
        command: ["jay", "--all-json-fields", "--json", "randr", "show"]
        stdout: StdioCollector { id: outputsText }
        onExited: code => {
            if (code !== 0) return
            try { root.config.takeOutputs(root.outputList(JSON.parse(outputsText.text))) } catch (e) { root.fail(String(e)) }
        }
    }
}
