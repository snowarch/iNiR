pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.modules.common
import qs.services

// Battery health and charge thresholds, read from the pack's sysfs folder (UPower has no cycle count or start
// threshold). Thresholds go through the root helper setup installs, which polkit allows without a password; without it,
// through pkexec and a password, as Battery's charge limit always did.
Singleton {
    id: root

    readonly property string helperPath: "/usr/local/libexec/inir-battery-thresholds"
    readonly property string historyPath: `${Directories.stateUserPath}/battery-history.jsonl`
    readonly property var presets: ({
        lifespan: { start: 50, stop: 60 },
        balanced: { start: 75, stop: 80 },
        full: { start: 95, stop: 100 },
    })

    property string batteryPath: ""
    property string startFile: ""
    property string stopFile: ""
    property bool helperInstalled: false
    readonly property bool thresholdsSupported: root.stopFile.length > 0
    readonly property bool startSupported: root.startFile.length > 0

    property int startThreshold: -1
    property int stopThreshold: -1
    property real energyFull: -1 // Wh
    property real energyFullDesign: -1 // Wh
    property int cycleCount: -1
    readonly property bool healthKnown: root.energyFull > 0 && root.energyFullDesign > 0
    readonly property real health: root.healthKnown ? root.energyFull / root.energyFullDesign : -1
    readonly property string preset: {
        for (const name of Object.keys(root.presets)) {
            const p = root.presets[name]
            if (p.stop === root.stopThreshold && (!root.startSupported || p.start === root.startThreshold)) return name
        }
        return root.stopThreshold >= 100 ? "full" : "custom"
    }

    readonly property bool fullOnceActive: Persistent.states?.battery?.fullOnce ?? false
    readonly property bool historyEnabled: Config.options?.battery?.healthHistory ?? true
    property var history: []
    property bool _historyRead: false

    property bool _writing: false
    property var _queued: null
    property bool _remembering: false

    Component.onCompleted: if (Battery.available) root._detect()
    Connections {
        target: Battery
        function onAvailableChanged(): void { if (Battery.available && root.batteryPath.length === 0) root._detect() }
        function onIsPluggedInChanged(): void {
            root.refresh()
            // Unplugged before it was full: the charge it was for is not happening, so the limits come back.
            if (!Battery.isPluggedIn && root.fullOnceActive) root._finishFullOnce(false)
        }
    }

    // ─── Reading ───
    Process {
        id: detector
        command: ["/bin/sh", "-c",
            "[ -x " + root.helperPath + " ] && echo helper; " +
            "for dir in /sys/class/power_supply/*; do " +
            "[ \"$(cat \"$dir/type\" 2>/dev/null)\" = Battery ] || continue; " +
            "[ \"$(cat \"$dir/present\" 2>/dev/null || echo 1)\" = 1 ] || continue; " +
            "s=; e=; for n in charge_control_start_threshold charge_start_threshold; do [ -f \"$dir/$n\" ] && { s=\"$dir/$n\"; break; }; done; " +
            "for n in charge_control_end_threshold charge_stop_threshold; do [ -f \"$dir/$n\" ] && { e=\"$dir/$n\"; break; }; done; " +
            "printf '%s|%s|%s\\n' \"$dir\" \"$s\" \"$e\"; exit 0; done; " +
            "true"
        ]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line === "helper") { root.helperInstalled = true; return }
                const parts = line.split("|")
                if (parts.length !== 3) return
                root.batteryPath = parts[0]
                root.startFile = parts[1]
                root.stopFile = parts[2]
                root.refresh()
            }
        }
    }
    function _detect(): void {
        root.helperInstalled = false
        if (!detector.running) detector.running = true
    }

    Process {
        id: reader
        stdout: SplitParser {
            onRead: data => {
                const [key, raw] = data.trim().split("=")
                const value = Number(raw)
                if (raw === undefined || raw.length === 0 || isNaN(value)) return
                switch (key) {
                case "energy_full": case "charge_full": root.energyFull = value / 1e6; break
                case "energy_full_design": case "charge_full_design": root.energyFullDesign = value / 1e6; break
                case "cycle_count": root.cycleCount = value; break
                case "start": root.startThreshold = value; break
                case "stop": root.stopThreshold = value; break
                }
            }
        }
        onExited: {
            root._recordHistory()
            if (!root.fullOnceActive || root._writing) return
            // Thresholds changed from elsewhere mean the 100 % charge was given up; the flag is not kept for later.
            if (root.stopThreshold > 0 && root.stopThreshold < 100) Persistent.states.battery.fullOnce = false
            else if (Battery.chargeState == UPowerDeviceState.FullyCharged) root._finishFullOnce(true)
        }
    }
    // Charge (µAh) stands in for energy (µWh) on packs that report only charge; the ratio is the same.
    function refresh(): void {
        if (root.batteryPath.length === 0 || reader.running) return
        const dir = root.batteryPath
        reader.command = ["/bin/sh", "-c",
            "d=$1; for n in energy_full energy_full_design cycle_count; do [ -r \"$d/$n\" ] && echo \"$n=$(cat \"$d/$n\")\"; done; " +
            "[ -r \"$d/energy_full\" ] || for n in charge_full charge_full_design; do [ -r \"$d/$n\" ] && echo \"$n=$(cat \"$d/$n\")\"; done; " +
            "[ -n \"$2\" ] && echo \"start=$(cat \"$2\")\"; [ -n \"$3\" ] && echo \"stop=$(cat \"$3\")\"; true",
            "battery-care", dir, root.startFile, root.stopFile]
        reader.running = true
    }
    // Thresholds change only through here or the firmware; health moves over weeks.
    Timer {
        interval: 300000
        repeat: true
        running: root.batteryPath.length > 0
        onTriggered: root.refresh()
    }

    // ─── Writing ───
    function _clamp(start: int, stop: int): var {
        const s = Math.max(0, Math.min(99, Math.round(start)))
        return { start: s, stop: Math.max(s + 1, Math.min(100, Math.round(stop))) }
    }

    // Set both thresholds; a pack without a start threshold takes the stop alone. Returns what it asked for.
    function setThresholds(start: int, stop: int): var {
        if (!root.thresholdsSupported) return null
        const t = root._clamp(start, stop)
        if (root._writing) { root._queued = t; return t }
        if (t.stop === root.stopThreshold && (!root.startSupported || t.start === root.startThreshold)) return t
        root._writing = true
        writer.command = root.helperInstalled
            ? ["pkexec", root.helperPath, String(t.start), String(t.stop)]
            : ["pkexec", "/bin/sh", Quickshell.shellPath("scripts/battery/inir-battery-thresholds"), String(t.start), String(t.stop)]
        writer.running = true
        return t
    }
    Process {
        id: writer
        // The helper prints what the pack holds now ("75 80", or "80" without a start threshold): taken at once, so a
        // call right after compares against the new values and writes nothing twice.
        stdout: SplitParser {
            onRead: data => {
                const values = data.trim().split(/\s+/).map(Number)
                if (values.some(v => isNaN(v))) return
                root.stopThreshold = values[values.length - 1]
                if (values.length === 2) root.startThreshold = values[0]
            }
        }
        onExited: exitCode => {
            root._writing = false
            if (exitCode !== 0) console.warn(`[BatteryCare] Setting the thresholds failed (exit ${exitCode})`)
            root.refresh()
            const next = root._queued
            root._queued = null
            if (next) root.setThresholds(next.start, next.stop)
        }
    }

    function applyPreset(name: string): var {
        const p = root.presets[name]
        if (!p) return null
        if (root.fullOnceActive) Persistent.states.battery.fullOnce = false
        return root._remember(root.setThresholds(p.start, p.stop))
    }

    // Battery's charge limit setting names the stop; kept in step so the shell does not put the old one back. Each
    // key notifies Battery as it is set, so its handlers would write a half-updated pair: they wait until all are in.
    function _remember(t: var): var {
        if (!t) return t
        root._remembering = true
        Config.setNestedValue("battery.chargeLimit.startThreshold", t.start)
        Config.setNestedValue("battery.chargeLimit.threshold", t.stop)
        Config.setNestedValue("battery.chargeLimit.enable", t.stop < 100)
        root._remembering = false
        return t
    }
    function setAndRemember(start: int, stop: int): var {
        if (root.fullOnceActive) Persistent.states.battery.fullOnce = false
        return root._remember(root.setThresholds(start, stop))
    }

    // Battery's charge limit switch, for packs this service drives: the stop from settings, the start kept when it
    // is still below it.
    function applyChargeLimit(enable: bool, stop: int): void {
        if (root.fullOnceActive || root._remembering) return
        const s = enable ? stop : 100
        const configured = Config.options?.battery?.chargeLimit?.startThreshold ?? 0
        const start = configured > 0 && configured < s ? configured
            : root.startThreshold >= 0 && root.startThreshold < s ? root.startThreshold
            : Math.max(0, s - 5)
        root.setThresholds(start, s)
    }

    // ─── Charge to 100 % once ───
    function startFullOnce(): string {
        if (!root.thresholdsSupported) return "no charge threshold on this battery"
        if (!Battery.isPluggedIn) return "plug the charger in first"
        if (root.fullOnceActive) return "already charging to 100 % once"
        Persistent.states.battery.restoreStart = root.startThreshold
        Persistent.states.battery.restoreStop = root.stopThreshold
        Persistent.states.battery.fullOnce = true
        root.setThresholds(95, 100)
        return `charging to 100 %, then back to ${root.startThreshold}–${root.stopThreshold} %`
    }
    function cancelFullOnce(): string {
        if (!root.fullOnceActive) return "not charging to 100 % once"
        root._finishFullOnce(false)
        return "back to the saved thresholds"
    }
    function _finishFullOnce(reachedFull: bool): void {
        const start = Persistent.states.battery.restoreStart
        const stop = Persistent.states.battery.restoreStop
        Persistent.states.battery.fullOnce = false
        if (stop > 0) root.setThresholds(Math.max(0, start), stop)
        if (reachedFull) Quickshell.execDetached(["notify-send", Translation.tr("Battery charged to 100%"),
            Translation.tr("The charge limit is back to %1%").arg(stop), "-a", "Shell", "--hint=int:transient:1"])
    }
    Connections {
        target: Battery
        function onChargeStateChanged(): void {
            if (root.fullOnceActive && Battery.chargeState == UPowerDeviceState.FullyCharged) root._finishFullOnce(true)
        }
    }

    // ─── Health history: one line a day ───
    FileView {
        id: historyFile
        path: root.historyPath
        blockLoading: false
        printErrors: false
        onLoaded: {
            root.history = String(historyFile.text() ?? "").split("\n").filter(l => l.trim().length > 0)
                .map(l => { try { return JSON.parse(l) } catch (e) { return null } }).filter(e => e !== null)
            root._historyRead = true
            root._recordHistory()
        }
        // No file yet: the first line starts it.
        onLoadFailed: { root._historyRead = true; root._recordHistory() }
    }
    function _today(): string { return Qt.formatDate(new Date(), "yyyy-MM-dd") }
    function _recordHistory(): void {
        if (!root.historyEnabled || !root.healthKnown || !root._historyRead || appender.running) return
        const last = root.history.length > 0 ? root.history[root.history.length - 1] : null
        if (last && last.date === root._today()) return
        const entry = { date: root._today(), energyFull: Number(root.energyFull.toFixed(2)),
            energyFullDesign: Number(root.energyFullDesign.toFixed(2)), health: Number((root.health * 100).toFixed(1)),
            cycles: root.cycleCount }
        root.history = root.history.concat([entry])
        appender.command = ["/bin/sh", "-c", "mkdir -p \"$(dirname \"$2\")\" && printf '%s\\n' \"$1\" >> \"$2\"",
            "battery-care", JSON.stringify(entry), root.historyPath]
        appender.running = true
    }
    Process { id: appender }

    // ─── Text for `inir battery` ───
    function healthText(): string {
        if (!root.healthKnown) return "battery health unknown"
        return `${Math.round(root.health * 100)}% health: ${root.energyFull.toFixed(1)} of ${root.energyFullDesign.toFixed(1)} Wh`
            + ` design${root.cycleCount >= 0 ? `, ${root.cycleCount} cycles` : ""}`
    }
    function thresholdsText(): string {
        if (!root.thresholdsSupported) return "no charge threshold on this battery"
        const range = root.startSupported ? `${root.startThreshold}–${root.stopThreshold}%` : `stops at ${root.stopThreshold}%`
        return `${range} (${root.preset})${root.fullOnceActive ? ", charging to 100% once" : ""}`
            + (root.helperInstalled ? "" : ", changes ask for a password")
    }
    function historyText(): string {
        if (root.history.length === 0) return "no history yet"
        return root.history.map(e => `${e.date}  ${e.health}%  ${e.energyFull} Wh  ${e.cycles} cycles`).join("\n")
    }
}
