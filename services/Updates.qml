pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * System updates service for pacman/checkupdates, XBPS and moss.
 */
Singleton {
    id: root

    property bool available: false
    property int count: 0
    property string _backend: ""
    property int _probeIndex: 0
    property bool _idleIo: false
    readonly property var _backends: ["pacman", "xbps", "moss"]
    readonly property var _probes: [["checkupdates", "--help"], ["xbps-install", "-V"], ["moss", "--version"]]
    readonly property bool hasVisibleConsumer: {
        const options = Config.options
        const panels = Array.from(options?.enabledPanels ?? [])
        switch (String(options?.panelFamily ?? "")) {
        case "ii": {
            const bar = options?.material?.bar
            if (!panels.includes("iiBar") || bar?.appearanceStyle !== "m3")
                return false
            const layouts = bar?.m3?.layouts ?? {}
            return ["leftLayout", "middleLayout", "rightLayout"].some(zone =>
                Array.from(layouts[zone] ?? []).includes("updatesCount"))
        }
        case "waffle":
            return panels.includes("wBar")
        case "iris": {
            const bar = options?.iris?.bar
            const upright = ["left", "right"].includes(String(bar?.position ?? "top"))
            const zoned = bar?.layout === "full" || (!upright && ["pods", "menubar"].includes(String(bar?.layout)))
            const zonedUpdates = zoned && [bar?.fullStart, bar?.fullCenter, bar?.fullEnd]
                .some(list => Array.from(list ?? []).includes("updates"))
            return panels.includes("irisBar")
                && (zonedUpdates || Array.from(bar?.pieces ?? []).includes("updates")
                    || options?.iris?.bubbles?.extras?.updates?.enable === true)
        }
        case "ansi": {
            const bar = options?.ansi?.bar
            return panels.includes("aBar") && [bar?.top, bar?.bottom].some(line => line?.enable === true
                && [line.start, line.center, line.end].some(zone => Array.from(zone ?? []).includes("updates")))
        }
        default:
            return false
        }
    }
    onHasVisibleConsumerChanged: {
        if (hasVisibleConsumer && available)
            Qt.callLater(() => root.refresh())
    }

    readonly property bool updateAdvised: available && count > (Config.options?.updates?.adviseUpdateThreshold ?? 75)
    readonly property bool updateStronglyAdvised: available && count > (Config.options?.updates?.stronglyAdviseUpdateThreshold ?? 200)

    function load() {}
    function refresh() {
        if (!available) return;
        print("[Updates] Checking for system updates")
        if (checkUpdatesProc.running) return;
        root._checkOutput = null
        root._checkExit = -1
        // checkupdates syncs a copy of the package databases: background work, at nice 19 and idle IO.
        const prefix = ["nice", "-n", "19"].concat(root._idleIo ? ["ionice", "-c", "3"] : [])
        checkUpdatesProc.command = prefix.concat(root._backend === "xbps" ? ["xbps-install", "-nu"]
            : root._backend === "moss" ? ["moss", "pkg", "list", "--sync"] : ["checkupdates"])
        checkUpdatesProc.running = true;
    }

    Timer {
        interval: (Config.options?.updates?.checkInterval ?? 120) * 60 * 1000
        repeat: true
        running: Config.ready && root.available && root.hasVisibleConsumer
        onTriggered: {
            print("[Updates] Periodic update check due")
            root.refresh();
        }
    }

    Timer {
        id: availabilityDefer
        // Nobody reads the count at boot; the first check waits for the desktop to settle.
        interval: 20000
        repeat: false
        running: Config.ready && root.hasVisibleConsumer && !root.available
        onTriggered: {
            if (!root.hasVisibleConsumer) return
            root._probeIndex = 0
            checkAvailabilityProc.running = true
        }
    }

    Process {
        id: checkAvailabilityProc
        running: false
        command: ["env"].concat(root._probes[root._probeIndex])
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: code => {
            if (code !== 126 && code !== 127) {
                root._backend = root._backends[root._probeIndex]
                ioniceProbe.running = true
            } else if (root._probeIndex + 1 < root._probes.length) {
                root._probeIndex++
                Qt.callLater(() => { checkAvailabilityProc.running = true })
            }
        }
    }

    Process {
        id: ioniceProbe
        command: ["env", "ionice", "--version"]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: code => {
            root._idleIo = code === 0
            root.available = true
            if (root.hasVisibleConsumer) root.refresh()
        }
    }

    // The check's output and exit code arrive in either order; the count settles once both are in.
    property var _checkOutput: null
    property int _checkExit: -1
    function _settleCheck(): void {
        if (root._checkOutput === null || root._checkExit < 0) return
        const lines = String(root._checkOutput).trim()
        const listed = lines.length > 0 ? lines.split("\n").length : 0
        const code = root._checkExit
        root._checkOutput = null
        root._checkExit = -1
        // checkupdates: 0 lists updates, 2 means up to date, 1 could not check (offline, database locked, no
        // fakeroot). A check that could not run keeps the last count instead of announcing an up-to-date system.
        if (root._backend === "pacman") {
            if (code === 0 || code === 2) {
                root.count = code === 2 ? 0 : listed
            } else {
                const reason = (checkUpdatesErr.text ?? "").trim().split("\n").pop()
                console.info("[Updates] could not check for updates:", reason || `checkupdates exited ${code}`)
            }
            return
        }
        root.count = listed
        if (code !== 0)
            console.error("[Updates] update check failed for", root._backend, code)
    }

    Process {
        id: checkUpdatesProc
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                root._checkOutput = text ?? ""
                root._settleCheck()
            }
        }
        stderr: StdioCollector {
            id: checkUpdatesErr
        }
        onExited: (exitCode, exitStatus) => {
            root._checkExit = exitCode
            root._settleCheck()
        }
    }
}
