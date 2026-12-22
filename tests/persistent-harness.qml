import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root
    property var persistent: null
    property var fileView: null
    property string dir: Quickshell.env("PP_DIR") || "/tmp"
    property string scenario: Quickshell.env("PP_SCENARIO") || ""

    function after(ms, cb) {
        const timer = Qt.createQmlObject('import QtQuick 2.15; Timer { repeat: false }', root, "waitTimer")
        timer.interval = ms
        timer.triggered.connect(function() {
            timer.destroy()
            cb()
        })
        timer.start()
    }
    function finish(obj) {
        console.log("PPRESULT " + JSON.stringify(obj))
        Qt.exit(0)
    }
    function fatal(message) {
        console.log("PPRESULT " + JSON.stringify({ fatal: String(message) }))
        Qt.exit(1)
    }
    function emitAdapterUpdated() {
        root.fileView.adapterUpdated()
    }
    function setRecorderPinned(value) {
        root.persistent.states.overlay.recorder.pinned = value
    }

    Component.onCompleted: {
        const component = Qt.createComponent("file://" + root.dir + "/PersistentTest.qml")
        if (component.status !== Component.Ready) return root.fatal(component.errorString())
        root.persistent = component.createObject(root)
        if (!root.persistent) return root.fatal("Persistent createObject failed")
        for (let i = 0; i < root.persistent.children.length; ++i) {
            const child = root.persistent.children[i]
            if (child && child.objectName === "testFileView") root.fileView = child
        }
        if (!root.fileView) return root.fatal("test file view not found")
        root.fileView.loaded()
        root.run()
    }

    function run() {
        if (root.scenario === "save_in_flight") {
            root.setRecorderPinned(true)
            root.emitAdapterUpdated()
            root.after(160, function() {
                if (root.fileView.writeAdapterCalls !== 1)
                    return root.fatal("writeAdapter calls: " + root.fileView.writeAdapterCalls)
                const first = root.persistent._snapshotJson()
                root.setRecorderPinned(false)
                root.persistent.states.lastPlayed.title = "edited during save"
                root.emitAdapterUpdated()
                if (root.persistent._pendingWriteJson.length === 0)
                    return root.fatal("pending write not captured")
                root.fileView.completeSave(first)
                root.after(80, function() {
                    if (root.persistent._writeInFlight) return root.fatal("write still in flight")
                    if (root.fileView.setTextCalls !== 1)
                        return root.fatal("pending write not flushed: " + root.fileView.setTextCalls)
                    const out = JSON.parse(root.fileView.setTextHistory[0])
                    if (out.overlay.recorder.pinned !== false)
                        return root.fatal("stale pending snapshot: " + root.fileView.setTextHistory[0])
                    if (out.lastPlayed.title !== "edited during save")
                        return root.fatal("edit lost: " + root.fileView.setTextHistory[0])
                    if (root.persistent._pendingWriteJson.length !== 0)
                        return root.fatal("pending write not cleared")
                    root.finish({
                        scenario: root.scenario,
                        pin_via_adapter: root.persistent.states.overlay.recorder.pinned,
                        title: root.persistent.states.lastPlayed.title,
                        writeAdapterCalls: root.fileView.writeAdapterCalls,
                        setTextCalls: root.fileView.setTextCalls,
                        reloadCalls: root.fileView.reloadCalls,
                    })
                })
            })
            return
        }
        if (root.scenario === "failed_save_reload") {
            root.setRecorderPinned(true)
            root.emitAdapterUpdated()
            root.after(160, function() {
                if (root.fileView.writeAdapterCalls !== 1)
                    return root.fatal("writeAdapter calls: " + root.fileView.writeAdapterCalls)
                root.setRecorderPinned(false)
                root.emitAdapterUpdated()
                root.fileView.fileChanged()
                root.after(140, function() {
                    if (root.persistent._pendingReload !== true)
                        return root.fatal("pending reload not set")
                    root.fileView.failSave(3)
                    root.after(260, function() {
                        if (root.persistent._writeInFlight) return root.fatal("write still in flight after failed save")
                        if (root.persistent._pendingReload) return root.fatal("pending reload stuck")
                        if (root.fileView.setTextCalls !== 1)
                            return root.fatal("pending write not flushed: " + root.fileView.setTextCalls)
                        if (root.fileView.reloadCalls !== 1)
                            return root.fatal("reload calls: " + root.fileView.reloadCalls)
                        const out = JSON.parse(root.fileView.setTextHistory[0])
                        if (out.overlay.recorder.pinned !== false)
                            return root.fatal("stale pending snapshot: " + root.fileView.setTextHistory[0])
                        root.finish({
                            scenario: root.scenario,
                            writeAdapterCalls: root.fileView.writeAdapterCalls,
                            setTextCalls: root.fileView.setTextCalls,
                            reloadCalls: root.fileView.reloadCalls,
                        })
                    })
                })
            })
            return
        }
        if (root.scenario === "failed_save_only") {
            root.setRecorderPinned(true)
            root.emitAdapterUpdated()
            root.after(160, function() {
                root.fileView.fileChanged()
                root.after(140, function() {
                    root.fileView.failSave(3)
                    root.after(260, function() {
                        if (root.persistent._writeInFlight) return root.fatal("write still in flight")
                        if (root.persistent._pendingReload) return root.fatal("pending reload stuck")
                        if (root.fileView.reloadCalls !== 1)
                            return root.fatal("reload calls: " + root.fileView.reloadCalls)
                        if (root.fileView.setTextCalls !== 0) return root.fatal("unexpected setText")
                        root.finish({
                            scenario: root.scenario,
                            writeAdapterCalls: root.fileView.writeAdapterCalls,
                            setTextCalls: root.fileView.setTextCalls,
                            reloadCalls: root.fileView.reloadCalls,
                        })
                    })
                })
            })
            return
        }
        root.fatal("unknown scenario")
    }
}
