pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.modules.common
import qs.services

// What changes while the laptop runs on battery (battery.saver): power profile, the built-in screen's brightness,
// shell effects, the GPU's top clock and CPU turbo. Plugging in puts back only what this changed and nobody touched
// since. The GPU clock and turbo need root: they are set only through the helper setup installs, so unplugging never
// asks for a password.
Singleton {
    id: root

    readonly property string helperPath: "/usr/local/libexec/inir-power-limits"
    property bool helperInstalled: false
    property string limits: "" // what the helper last printed: "gpu=800/1300 turbo=off"

    readonly property var options: Config.options?.battery?.saver
    readonly property bool enabled: options?.enable ?? false
    readonly property bool onBattery: Battery.available && !Battery.isPluggedIn
    readonly property bool active: Persistent.states?.powerSaver?.active ?? false
    readonly property bool lightShell: root.active && (root.options?.lightShell ?? true)

    /// Battery saver: what changes while the laptop runs on battery, set in `battery.saver`.
    IpcHandler {
        target: "powerSaver"

        /// Print whether it is on, whether it is applied now, and the GPU and turbo limits
        function status(): string {
            const on = root.enabled ? (root.active ? "on, applied (on battery)" : "on, waiting for battery") : "off"
            return root.limits.length > 0 ? `${on}; ${root.limits}` : on
        }
        /// Turn it on or off: `on`, `off` or `toggle`
        function set(state: string): string {
            const s = String(state ?? "").trim().toLowerCase()
            const want = s === "toggle" ? !root.enabled : s === "on" ? true : s === "off" ? false : null
            if (want === null) return "use on, off or toggle"
            Config.setNestedValue("battery.saver.enable", want)
            return want ? "on" : "off"
        }
    }

    // UPower and the profile daemon settle a moment after start, and a charger being moved can flicker: a change of
    // power source counts once it has held.
    Timer {
        id: settle
        interval: 2500
        onTriggered: root._sync()
    }
    onOnBatteryChanged: settle.restart()
    onEnabledChanged: settle.restart()
    Connections {
        target: Persistent
        function onReadyChanged(): void { if (Persistent.ready) settle.restart() }
    }
    Component.onCompleted: {
        helperCheck.running = true
        settle.restart()
    }

    Process {
        id: helperCheck
        command: ["/bin/sh", "-c", "[ -x \"$1\" ] && \"$1\" status", "power-saver", root.helperPath]
        stdout: SplitParser { onRead: data => root.limits = data.trim() }
        onExited: code => root.helperInstalled = code === 0
    }

    property bool _started: false
    function _sync(): void {
        if (!Config.ready || !Persistent.ready || !Battery.available) return
        const want = root.enabled && root.onBattery
        if (want && !root.active) root._enter()
        else if (!want && root.active) root._leave()
        // GPU clock and turbo do not survive a reboot; the rest does.
        else if (want && !root._started) root._limits(true)
        root._started = true
    }

    function _builtinMonitor(): var {
        return Brightness.monitors.find(m => !m.isDdc && m.ready) ?? null
    }

    function _enter(): void {
        const st = Persistent.states.powerSaver
        st.active = true

        const profile = PowerProfilePersistence._stringToProfile(root.options?.profile ?? "")
        if (profile >= 0 && PowerProfilePersistence.available && PowerProfiles.profile !== profile) {
            st.profile = PowerProfilePersistence._profileToString(PowerProfiles.profile)
            PowerProfiles.profile = profile
        }

        const dim = (root.options?.brightness ?? 0) / 100
        const m = root._builtinMonitor()
        if (dim > 0 && m && m.brightness > dim + 0.01) {
            st.screen = m.screen?.name ?? ""
            st.brightness = m.brightness
            st.dimmedTo = dim
            m.setBrightness(dim)
        }

        root._limits(true)
    }

    function _leave(): void {
        const st = Persistent.states.powerSaver

        const saverProfile = PowerProfilePersistence._stringToProfile(root.options?.profile ?? "")
        const before = PowerProfilePersistence._stringToProfile(st.profile)
        if (before >= 0 && PowerProfilePersistence.available && PowerProfiles.profile === saverProfile)
            PowerProfiles.profile = before

        // Brightness the user set while unplugged is theirs to keep.
        const m = Brightness.monitors.find(x => (x.screen?.name ?? "") === st.screen) ?? null
        if (st.brightness >= 0 && m && Math.abs(m.brightness - st.dimmedTo) < 0.02) m.setBrightness(st.brightness)

        root._limits(false)

        st.profile = ""
        st.screen = ""
        st.brightness = -1
        st.dimmedTo = -1
        st.active = false
    }

    // ─── GPU clock and turbo, through the helper ───
    property var _queue: []
    function _limits(on: bool): void {
        if (!root.helperInstalled) return
        const st = Persistent.states.powerSaver
        const mhz = root.options?.gpuMaxMhz ?? 0
        const turbo = root.options?.cpuTurbo ?? true
        if (on && mhz > 0) { root._run(["gpu", String(mhz)]); st.gpu = true }
        else if (st.gpu) { root._run(["gpu", "max"]); st.gpu = false }
        if (on && !turbo) { root._run(["turbo", "off"]); st.turbo = true }
        else if (st.turbo) { root._run(["turbo", "on"]); st.turbo = false }
    }
    // Changed while unplugged: the limits follow now, not at the next unplug.
    Connections {
        target: root.active ? root.options : null
        function onGpuMaxMhzChanged(): void { root._limits(true) }
        function onCpuTurboChanged(): void { root._limits(true) }
    }
    function _run(args: var): void {
        root._queue = root._queue.concat([args])
        if (!limiter.running) root._next()
    }
    function _next(): void {
        if (root._queue.length === 0) return
        limiter.command = ["pkexec", root.helperPath].concat(root._queue[0])
        root._queue = root._queue.slice(1)
        limiter.running = true
    }
    Process {
        id: limiter
        stdout: SplitParser { onRead: data => root.limits = data.trim() }
        onExited: code => {
            if (code !== 0) console.warn(`[PowerSaver] ${limiter.command.slice(2).join(" ")} failed (exit ${code})`)
            root._next()
        }
    }
}
