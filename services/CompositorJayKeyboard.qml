pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "JayKeymap.js" as JayKeymap

// Jay reports neither its layouts nor the one in use, so they are read from its config and switched by handing the seat
// the same list with the wanted one first. NiriService carries the result, as for every other compositor.
Scope {
    id: root
    property var layouts: []   // [{ layout, variant }] in the config's order
    property string options: ""
    property var names: ({})
    property string path: ""

    function publish(index: int): void {
        NiriService.applyKeyboardLayouts({ names: root.layouts.map(l => root.names[l.variant ? `${l.layout}(${l.variant})` : l.layout] ?? l.layout), current_idx: index })
    }
    function step(by: int): bool {
        const count = root.layouts.length
        if (count < 2) return false
        const index = (NiriService.currentKeyboardLayoutIndex + by + count) % count
        const order = root.layouts.slice(index).concat(root.layouts.slice(0, index))
        Quickshell.execDetached(["jay", "input", "seat", "default", "set-keymap-from-names",
            "-l", order.map(l => l.layout).join(","), "-v", order.map(l => l.variant).join(",")].concat(root.options ? ["-o", root.options] : []))
        root.publish(index)
        return true
    }

    FileView {
        path: (Quickshell.env("XKB_CONFIG_ROOT") || "/usr/share/X11/xkb") + "/rules/base.lst"
        onLoaded: { root.names = JayKeymap.names(text()); root.publish(NiriService.currentKeyboardLayoutIndex) }
    }
    FileView {
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: settle.restart()
    }
    // Jay reloads the file at the same time and goes back to its first layout.
    Timer { id: settle; interval: 150; onTriggered: reader.running = true }
    Process {
        running: true
        command: ["jay", "config", "path"]
        stdout: StdioCollector { id: pathOutput }
        onExited: code => {
            if (code !== 0 || !pathOutput.text.trim().startsWith("/")) return
            root.path = pathOutput.text.trim()
            reader.running = true
        }
    }
    Process {
        id: reader
        command: [Quickshell.shellPath("scripts/lib/accel-run"), "jay-config", "read", root.path]
        stdout: StdioCollector { id: readOutput }
        onExited: code => {
            if (code !== 0) return
            try {
                const map = JayKeymap.read(JSON.parse(readOutput.text).keymap, name => Quickshell.env(name) ?? "")
                root.layouts = map.layouts
                root.options = map.options
                root.publish(0)
            } catch (e) {}
        }
    }
}
