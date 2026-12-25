pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * What goes in and out of the machine, in bytes per second. It reads the kernel's counters once a second and only
 * while someone holds it with `want(holder)`.
 */
Singleton {
    id: root

    property real down: 0
    property real up: 0
    readonly property int historyLength: 120
    property list<real> downHistory: []
    property list<real> upHistory: []
    property var _holders: []
    property var _last: null
    readonly property bool running: root._holders.length > 0

    function want(holder: var): void { if (!root._holders.includes(holder)) root._holders = root._holders.concat([holder]) }
    function release(holder: var): void { root._holders = root._holders.filter(other => other && other !== holder) }
    onRunningChanged: if (!root.running) root._last = null

    // Bridges, containers and tunnels carry again what a real interface already counted.
    readonly property var _virtual: /^(lo|docker|veth|br-|virbr|vnet|tun|tap|wg|tailscale|zt|podman|cni|flannel)/
    function _read(text: string): void {
        let down = 0
        let up = 0
        for (const line of text.split("\n")) {
            const at = line.indexOf(":")
            if (at < 0) continue
            const name = line.slice(0, at).trim()
            if (root._virtual.test(name)) continue
            const fields = line.slice(at + 1).trim().split(/\s+/).map(Number)
            down += fields[0] || 0
            up += fields[8] || 0
        }
        const now = Date.now()
        const last = root._last
        root._last = { down, up, now }
        if (!last || now <= last.now) return
        const seconds = (now - last.now) / 1000
        // A counter that went back is an interface that left.
        root.down = Math.max(0, (down - last.down) / seconds)
        root.up = Math.max(0, (up - last.up) / seconds)
        root.downHistory = [...root.downHistory, root.down].slice(-root.historyLength)
        root.upHistory = [...root.upHistory, root.up].slice(-root.historyLength)
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.running
        triggeredOnStart: true
        onTriggered: { counters.reload(); counters.text() }
    }
    FileView {
        id: counters
        path: root.running ? "/proc/net/dev" : ""
        preload: false
        onLoaded: if (root.running) root._read(text())
    }
}
