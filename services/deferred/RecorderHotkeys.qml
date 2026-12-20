pragma Singleton
pragma ComponentBehavior: Bound

// Recorder keyboard shortcuts on niri, backed by `inir-accel niri-config`.
// Writes only through NiriKeybinds (which serializes helper calls) and verifies every
// readback. Binds owned by this feature are exact `inir ipc recorder action` commands;
// unmanaged chords are never replaced or removed.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services
import "../../modules/shared/overlay/recorder/recorderHotkeys.js" as RH

Singleton {
    id: root

    readonly property bool available: CompositorService.niriNative
    readonly property string limitation: root.available
        ? ""
        : "Recorder keyboard shortcuts can be changed on niri only. Other compositors and controller/joystick shortcuts are not changed here."
    readonly property bool joystickSupported: false

    property bool busy: false
    property string error: ""
    property var catalog: RH.CATALOG
    property var bindings: ({})
    property var collisions: []
    // True once niri includes were read and every bind was checked.
    property bool writable: false

    signal completed(string path, bool ok, string message, var conflict)
    signal changed()

    property var _tree: ({ ok: false })
    property var _getBinds: ({ binds: [] })
    property var _config: ({})
    property var _afterGet: null
    property bool _loading: false
    property string _pendingPath: ""
    property int _readStatus: -1

    // ---------------------------------------------------------------- loading
    Component.onCompleted: {
        if (root.available) root.reload()
        else root.error = root.limitation
    }

    onAvailableChanged: {
        if (root.available) {
            root.reload()
        } else {
            root.writable = false
            root.error = root.limitation
            root.bindings = ({})
            root.collisions = []
            root.changed()
        }
    }

    function reload(): void {
        if (!root.available) {
            root.writable = false
            root.error = root.limitation
            return
        }
        if (root._loading) return
        if (root.busy) return
        root._loading = true
        root.error = ""
        root._afterGet = null
        getBindsProcess.command = [Directories.accelPath, "niri-config", "get-binds"]
        getBindsProcess.running = true
    }

    // Refresh live binds, then bindings; callers only trust the callback after both succeeded.
    function _refresh(after): void {
        if (!root.available) {
            if (typeof after === "function") after({ ok: false, error: root.limitation })
            return
        }
        if (root._loading) {
            if (typeof after === "function")
                after({ ok: false, error: "Shortcut state is still loading" })
            return
        }
        root._loading = true
        root._afterGet = typeof after === "function" ? after : null
        getBindsProcess.command = [Directories.accelPath, "niri-config", "get-binds"]
        getBindsProcess.running = true
    }

    function _readFile(path: string): var {
        root._readStatus = -1
        fileReader.path = path
        fileReader.reload()
        const text = fileReader.text()
        const status = root._readStatus
        fileReader.path = ""
        if (status !== 0)
            return { ok: false, error: "Could not read " + path }
        return { ok: true, text: text }
    }

    function _readConfig(): var {
        const path = Directories.configPath + "/gpu-screen-recorder/config_ui"
        const read = root._readFile(path)
        if (!read.ok) return ({})
        try {
            const parsed = JSON.parse(read.text)
            return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
        } catch (e) {
            return ({})
        }
    }

    function _onGetBinds(exitCode: int, output: string): void {
        root._loading = false
        const callback = root._afterGet
        root._afterGet = null
        if (exitCode !== 0) {
            const message = output.trim().length > 0 ? output.trim() : "niri-config get-binds exited " + exitCode
            root.writable = false
            root.error = message
            if (typeof callback === "function") callback({ ok: false, error: message })
            return
        }
        let parsed = null
        try { parsed = JSON.parse(output) } catch (e) { parsed = null }
        if (!parsed || !Array.isArray(parsed.binds)) {
            root.writable = false
            root.error = "niri-config get-binds returned no usable bindings"
            if (typeof callback === "function") callback({ ok: false, error: root.error })
            return
        }
        const tree = RH.readConfigTree({
            readFile: path => root._readFile(path)
        }, Quickshell.env("HOME") || Directories.homePath, Directories.configPath)
        if (!tree.ok) {
            root.writable = false
            root.error = "Niri configuration could not be verified: " + tree.error
            root.bindings = ({})
            root.collisions = []
            root.changed()
            if (typeof callback === "function") callback({ ok: false, error: root.error })
            return
        }
        root._tree = tree
        root._getBinds = parsed
        root._config = root._readConfig()
        root.writable = true
        root.error = ""
        root._recompute()
        root.changed()
        if (typeof callback === "function") callback({ ok: true })
    }

    function _recompute(): void {
        root.bindings = RH.mapBindings(root._config, root._getBinds, root._tree, root._tree.modKey || "Super")
        const list = []
        for (const path in root.bindings) {
            const item = root.bindings[path]
            if (item && item.conflict) list.push({ path: path, id: item.id, label: item.label, chord: item.chord, conflict: item.conflict })
        }
        root.collisions = list
    }

    function _modKey(): string {
        return root._tree && root._tree.modKey ? root._tree.modKey : "Super"
    }

    function _finish(path: string, ok: bool, message: string, conflict: var): void {
        root.busy = false
        root._pendingPath = ""
        root.error = ok ? "" : message
        root.completed(path, ok, message, conflict ?? null)
        if (!ok) console.warn("[RecorderHotkeys]", message)
    }

    function _reject(path: string, message: string, conflict: var): bool {
        root._finish(path, false, message, conflict ?? null)
        return false
    }

    function _ready(path: string): bool {
        if (!root.available) return root._reject(path, root.limitation, null)
        if (root.busy) return root._reject(path, "Another shortcut change is in progress", null)
        if (root._loading) return root._reject(path, "Shortcut state is still loading", null)
        if (!root.writable || !root._tree || !root._tree.ok)
            return root._reject(path, root.error || "Niri configuration could not be verified", null)
        return true
    }

    function _owned(): var {
        return RH.liveBindsFromGetBinds(root._getBinds, root._modKey())
    }

    function _conflictText(entry, hit): string {
        const where = hit && hit.file ? " (" + String(hit.file).split("/").pop() + ":" + hit.line + ")" : ""
        return String(entry.label) + ": " + hit.chord + " is already used in niri" + where
    }

    // ---------------------------------------------------------------- public writes
    // value null clears the managed bind; any other value must be a GSR hotkey object.
    function setHotkey(path: string, value): bool {
        if (!root._ready(path)) return false
        const entry = RH.catalogEntry(path)
        if (!entry) return root._reject(path, "Unknown recorder shortcut", null)

        if (value === null || value === undefined || !RH.valueIsSet(value))
            return root.clearHotkey(path)

        const converted = RH.chordFromHotkey(value)
        if (!converted.ok) return root._reject(path, String(converted.error || "Shortcut is invalid"), null)
        const parsed = RH.parseChord(converted.chord, root._modKey())
        if (!parsed.ok) return root._reject(path, parsed.error, null)

        const live = root._owned()
        const current = live[entry.id] ?? null
        const hits = root._tree.binds.filter(bind => bind.matchKey === parsed.matchKey)
        // The managed bind itself is already in the tree; any extra bind is an unmanaged collision.
        if (hits.length > (current ? 1 : 0))
            return root._reject(path, root._conflictText(entry, hits[0]), hits[0])
        if (current && current.matchKey === parsed.matchKey) {
            root._finish(path, true, "", null)
            return true
        }
        if (hits.length > 0)
            return root._reject(path, root._conflictText(entry, hits[0]), hits[0])

        const action = RH.actionCommand(entry.id)
        if (!action) return root._reject(path, "Unknown recorder action", null)

        root.busy = true
        root._pendingPath = path
        root.error = ""
        const oldChord = current ? String(current.rawChord || current.chord) : ""
        const newChord = converted.chord

        NiriKeybinds.setBind(newChord, action, "", result => {
            if (!result.ok) {
                root._finish(path, false, String(result.error || "Could not save shortcut"), null)
                return
            }
            if (!current) {
                root._verifyOwned(path, entry, parsed.matchKey, failure => {
                    NiriKeybinds.removeBindQuietly(newChord, rollback => {
                        const suffix = rollback.ok
                            ? " New shortcut was removed."
                            : " Cleanup also failed: " + rollback.error
                        root._refresh(() => root._finish(path, false, failure + suffix, null))
                    })
                })
                return
            }
            NiriKeybinds.removeBindQuietly(oldChord, removed => {
                if (!removed.ok) {
                    // The old bind was preserved; drop the new one so the state stays as it was.
                    NiriKeybinds.removeBindQuietly(newChord, rollback => {
                        const suffix = rollback.ok ? "" : " (rollback also failed: " + rollback.error + ")"
                        root._refresh(() => root._finish(path, false,
                            "Could not remove the previous shortcut" + suffix, null))
                    })
                    return
                }
                root._verifyOwned(path, entry, parsed.matchKey, failure => {
                    // Restore the previous chord, then remove the new one.
                    NiriKeybinds.setBind(oldChord, action, "", restore => {
                        NiriKeybinds.removeBindQuietly(newChord, rollback => {
                            const suffix = restore.ok
                                ? (rollback.ok ? " Previous shortcut restored." : " Previous shortcut restored, but cleanup failed.")
                                : " Could not restore the previous shortcut."
                            root._refresh(() => root._finish(path, false, failure + suffix, null))
                        })
                    })
                })
            })
        })
        return true
    }

    function clearHotkey(path: string): bool {
        if (!root._ready(path)) return false
        const entry = RH.catalogEntry(path)
        if (!entry) return root._reject(path, "Unknown recorder shortcut", null)
        const current = root._owned()[entry.id] ?? null
        if (!current) {
            root._finish(path, true, "", null)
            return true
        }
        root.busy = true
        root._pendingPath = path
        root.error = ""
        const chord = String(current.rawChord || current.chord)
        NiriKeybinds.removeBindQuietly(chord, result => {
            if (!result.ok) {
                root._finish(path, false, String(result.error || "Could not clear shortcut"), null)
                return
            }
            root._verifyOwned(path, entry, "", failure => {
                // Removal succeeded but could not be confirmed: put the owned bind back.
                const action = RH.actionCommand(entry.id)
                NiriKeybinds.setBind(chord, action, "", restore => {
                    const suffix = restore.ok ? " Shortcut was restored." : " Restoring the shortcut also failed."
                    root._refresh(() => root._finish(path, false, failure + suffix, null))
                })
            })
        })
        return true
    }

    // expectedMatchKey "" means the action must have no bind at all.
    function _verifyOwned(path: string, entry, expectedMatchKey: string, onFailure): void {
        root._refresh(result => {
            if (!result.ok) {
                onFailure(String(result.error || "Could not verify the shortcut"), null)
                return
            }
            const got = root._owned()[entry.id] ?? null
            if (expectedMatchKey === "") {
                if (!got) root._finish(path, true, "", null)
                else onFailure("Niri still reports a shortcut for " + entry.label, null)
                return
            }
            if (got && got.matchKey === expectedMatchKey) {
                root._finish(path, true, "", null)
                return
            }
            onFailure("Niri did not keep " + entry.label + " on " + expectedMatchKey, null)
        })
    }

    // ---------------------------------------------------------------- file reads
    FileView {
        id: fileReader
        preload: false
        blockAllReads: true
        blockWrites: true
        printErrors: false
        onLoaded: root._readStatus = 0
        onLoadFailed: error => root._readStatus = error
    }

    Process {
        id: getBindsProcess
        running: false
        command: []
        stdout: StdioCollector {
            id: getBindsStdout
        }
        onExited: (exitCode, exitStatus) => root._onGetBinds(exitCode, getBindsStdout.text ?? "")
    }

}
