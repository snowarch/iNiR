pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The last cover each track published, so a player created later shows it at once, with the same
// URL, instead of resolving it again behind a placeholder.
Singleton {
    id: root

    property var entries: ({})
    readonly property int limit: 64

    function lookup(key: string): var {
        const entry = root.entries[key] ?? null
        if (!entry || !entry.base.startsWith("file://") || root._onDisk(entry.base)) return entry
        // The cache was emptied under the shell: that URL would show a hole until the next track.
        const next = Object.assign({}, root.entries)
        delete next[key]
        root.entries = next
        return null
    }

    function _onDisk(url: string): bool {
        probe.path = "" // a failed reload keeps the last file's bytes
        probe.path = decodeURIComponent(url.slice(7))
        return probe.data().byteLength > 0
    }

    FileView {
        id: probe
        preload: false
        blockLoading: true
        printErrors: false
    }

    function remember(key: string, base: string, source: string): void {
        if (!key.length || !source.length) return
        const next = Object.assign({}, root.entries)
        delete next[key]
        next[key] = { base: base, source: source }
        const keys = Object.keys(next)
        if (keys.length > root.limit) delete next[keys[0]]
        root.entries = next
    }
}
