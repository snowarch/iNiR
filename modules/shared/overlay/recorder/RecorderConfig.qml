pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "config.js" as ConfigModel

// Transactional editor for gsr-ui's config_ui. Reads are synchronous on demand so every write is
// computed from the bytes currently on disk; writes go through a temp file in the same directory,
// preserve the target's mode, are fsynced, and are renamed into place before `committed` fires.
Scope {
    id: root

    readonly property string defaultFilePath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config"))
        + "/gpu-screen-recorder/config_ui"
    property string filePath: defaultFilePath

    readonly property var config: root._config
    readonly property var schema: root._schema
    readonly property string error: root._error
    readonly property bool busy: root._writeActive || root._initActive || root._queue.length > 0
    readonly property bool missing: root._missing

    signal committed(var paths)

    property var _config: ({})
    property var _snapshot: ({})
    property bool _hasSnapshot: false
    property bool _missing: false
    property var _schema: ({})
    property bool _schemaLoaded: false
    property string _error: ""
    property var _queue: []
    property bool _writeActive: false
    property bool _initActive: false
    property var _inFlight: null
    property bool _pumping: false
    property bool _refreshAfter: false
    property bool _completed: false
    property int _probeStatus: -1
    property int _schemaStatus: -1
    property string _writeTarget: ""
    property int _writeOldLen: 0
    property string _writeOldText: ""
    property string _writeNewText: ""

    // Writes the old bytes and new bytes through stdin (never argv): the first oldlen bytes are a
    // compare-and-swap baseline, the rest is the new document. Temp files are 0600 and inherit the
    // target's mode before rename; no write happens if the on-disk file no longer matches baseline.
    readonly property string _writeScript: [
        "set -eu",
        "target=$1",
        "oldlen=$2",
        "dir=$(dirname -- \"$target\")",
        "oldtmp=$(mktemp \"$dir/.gsr-config-old.XXXXXX\")",
        "newtmp=$(mktemp \"$dir/.gsr-config-new.XXXXXX\")",
        "trap 'rm -f -- \"$oldtmp\" \"$newtmp\"' EXIT HUP INT TERM",
        "if [ \"$oldlen\" -gt 0 ]; then",
        "  dd iflag=fullblock bs=\"$oldlen\" count=1 of=\"$oldtmp\" status=none",
        "fi",
        "cat > \"$newtmp\"",
        "exec 9<\"$target\"",
        "flock 9",
        "if ! cmp -s -- \"$oldtmp\" \"$target\"; then exit 75; fi",
        "chmod --reference=\"$target\" \"$newtmp\"",
        "sync -- \"$newtmp\" 2>/dev/null || true",
        "mv -f -- \"$newtmp\" \"$target\"",
        "sync -- \"$dir\" 2>/dev/null || true",
    ].join("\n")

    // First-run setup only: an empty JSON object makes GSR-UI's Config(capture_options) use its own
    // hardware-aware defaults (Config.cpp:745-795; config_file_version default 3 in Config.hpp:9,90).
    // The temp file is 0600; `ln` publishes it only if no file appeared at the target, so a
    // concurrently created file is left untouched and an existing malformed file is never replaced.
    readonly property string _initScript: [
        "set -eu",
        "target=$1",
        "dir=$(dirname -- \"$target\")",
        "mkdir -p -- \"$dir\"",
        "tmp=$(mktemp \"$dir/.gsr-config-init.XXXXXX\")",
        "trap 'rm -f -- \"$tmp\"' EXIT HUP INT TERM",
        "printf '%s' '{}' > \"$tmp\"",
        "chmod 600 \"$tmp\"",
        "sync -- \"$tmp\" 2>/dev/null || true",
        "if ln -- \"$tmp\" \"$target\" 2>/dev/null; then",
        "  rm -f -- \"$tmp\"",
        "  trap - EXIT HUP INT TERM",
        "  sync -- \"$dir\" 2>/dev/null || true",
        "  exit 0",
        "fi",
        "if [ -e \"$target\" ] || [ -L \"$target\" ]; then exit 75; fi",
        "exit 1",
    ].join("\n")

    FileView {
        id: schemaFile
        preload: false
        blockAllReads: true
        blockWrites: true
        printErrors: false
        onLoaded: root._schemaStatus = 0
        onLoadFailed: error => root._schemaStatus = error
    }

    FileView {
        id: diskProbe
        preload: false
        blockAllReads: true
        blockWrites: true
        printErrors: false
        onLoaded: root._probeStatus = 0
        onLoadFailed: error => root._probeStatus = error
    }

    Process {
        id: initializer
        onExited: (exitCode, exitStatus) => root._initExited(exitCode, exitStatus)
    }

    Process {
        id: writer
        stdinEnabled: false
        onStarted: {
            if (root._writeOldText.length > 0) writer.write(root._writeOldText)
            if (root._writeNewText.length > 0) writer.write(root._writeNewText)
            writer.stdinEnabled = false
        }
        onExited: (exitCode, exitStatus) => root._writeExited(exitCode, exitStatus)
    }

    Component.onCompleted: {
        root._completed = true
        root._loadSchema()
        root.refresh()
    }

    onFilePathChanged: {
        if (!root._completed) return
        if (root.busy) {
            root._refreshAfter = true
            return
        }
        root._config = ({})
        root._snapshot = ({})
        root._hasSnapshot = false
        root._missing = false
        root._error = ""
        root._loadSchema()
        root.refresh()
    }

    function _loadSchema(): bool {
        if (root._schemaLoaded) return Array.isArray(root._schema.entries)
        root._schemaStatus = -1
        const schemaPath = String(Qt.resolvedUrl("schema.json")).replace(/^file:\/\//, "")
        schemaFile.path = schemaPath
        schemaFile.reload()
        const raw = schemaFile.text()
        const status = root._schemaStatus
        schemaFile.path = ""
        if (status !== 0) {
            root._schema = ({})
            root._schemaLoaded = true
            root._error = "could not load GSR settings schema"
            return false
        }
        try {
            const parsed = JSON.parse(raw)
            if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)
                || !Array.isArray(parsed.entries)) {
                root._schema = ({})
                root._schemaLoaded = true
                root._error = "GSR settings schema is invalid"
                return false
            }
            root._schema = parsed
            root._schemaLoaded = true
            return true
        } catch (e) {
            root._schema = ({})
            root._schemaLoaded = true
            root._error = "GSR settings schema is invalid"
            return false
        }
    }

    function _readFresh(): var {
        root._probeStatus = -1
        diskProbe.path = root.filePath
        diskProbe.reload()
        const raw = diskProbe.text()
        const status = root._probeStatus
        if (status !== 0) {
            root._missing = status === FileViewError.FileNotFound
            if (root._missing)
                return { ok: false, error: "config_ui not found", missing: true, status: status }
            if (status === FileViewError.PermissionDenied)
                return { ok: false, error: "config_ui permission denied", missing: false, status: status }
            if (status === FileViewError.NotAFile)
                return { ok: false, error: "config_ui is not a file", missing: false, status: status }
            return { ok: false, error: "could not read config_ui", missing: false, status: status }
        }
        root._missing = false
        const parsed = ConfigModel.parseConfig(raw)
        if (parsed === null)
            return { ok: false, error: "config_ui is not a valid JSON object", missing: false, status: status }
        return { ok: true, text: raw, value: parsed }
    }

    function refresh(): bool {
        if (root.busy) {
            root._refreshAfter = true
            return false
        }
        root._refreshAfter = false
        const fresh = root._readFresh()
        if (!fresh.ok) {
            root._config = ({})
            root._error = fresh.error
            return false
        }
        root._config = ConfigModel.clone(fresh.value)
        root._snapshot = ConfigModel.clone(fresh.value)
        root._hasSnapshot = true
        root._error = ""
        return true
    }

    // Host calls this only from an explicit setup action. Re-probes disk so existing (even malformed
    // or unreadable) files are adopted/reported untouched; only a genuine NotFound gets a new file.
    function initialize(): bool {
        if (root.busy) {
            root._error = "configuration operation in progress"
            return false
        }
        const fresh = root._readFresh()
        if (fresh.ok) {
            root._adoptDisk(fresh.value)
            root._error = ""
            return false
        }
        if (!fresh.missing) {
            root._config = ({})
            root._error = fresh.error
            return false
        }
        root._writeTarget = ""
        root._error = ""
        root._initActive = true
        initializer.command = ["bash", "-c", root._initScript, "gsr-config-init", root.filePath]
        initializer.running = true
        return true
    }

    // QML signals pass JS arrays/objects across as V4Sequence/V4ReferenceObject, for which
    // Array.isArray is false and nested arrays fail strict schema validation. Rebuild plain JS
    // values at the QML ingress only; validation still rejects every wrong shape and value.
    function _plainValue(value: var): var {
        if (value === null || value === undefined || typeof value !== "object")
            return value
        const tag = Object.prototype.toString.call(value)
        if (tag === "[object V4Sequence]" || tag === "[object Array]") {
            const out = []
            const length = Number(value.length) || 0
            for (let i = 0; i < length; ++i)
                out.push(root._plainValue(value[i]))
            return out
        }
        if (tag === "[object V4ReferenceObject]" || tag === "[object Object]") {
            const out = {}
            const keys = Object.keys(value)
            for (let k = 0; k < keys.length; ++k)
                out[keys[k]] = root._plainValue(value[keys[k]])
            return out
        }
        return value
    }

    function edit(entry: var, value: var, runtimeChoices: var): bool {
        return root._enqueue([{
            entry: root._plainValue(entry),
            value: root._plainValue(value),
            runtimeChoices: root._plainValue(runtimeChoices),
        }])
    }

    function batchEdit(edits: var, runtimeChoices: var): bool {
        const plainEdits = root._plainValue(edits)
        const plainChoices = root._plainValue(runtimeChoices)
        if (!Array.isArray(plainEdits) || plainChoices === undefined)
            return root._enqueue(plainEdits)
        const wrapped = []
        for (let i = 0; i < plainEdits.length; ++i) {
            const item = plainEdits[i]
            if (item === null || typeof item !== "object" || Array.isArray(item)) {
                wrapped.push(item)
                continue
            }
            const copy = { entry: item.entry, value: item.value }
            copy.runtimeChoices = Object.prototype.hasOwnProperty.call(item, "runtimeChoices")
                ? item.runtimeChoices : plainChoices
            wrapped.push(copy)
        }
        return root._enqueue(wrapped)
    }

    function _enqueue(rawEdits: var): bool {
        if (!Array.isArray(rawEdits)) {
            root._error = "batchEdit expects an array of edits"
            return false
        }
        if (rawEdits.length === 0) {
            root._error = ""
            return true
        }
        const checked = root._validateEdits(rawEdits)
        if (!checked.ok) {
            root._error = checked.error
            return false
        }
        root._error = ""
        root._queue.push({ edits: checked.edits })
        root._pump()
        if (root._writeActive || root._initActive || root._queue.length > 0)
            return true
        return root._error.length === 0
    }

    function _validateEdits(rawEdits: var): var {
        if (!root._loadSchema())
            return { ok: false, error: root._error.length > 0 ? root._error : "GSR settings schema unavailable" }
        const entries = root._schema.entries
        const out = []
        for (let i = 0; i < rawEdits.length; ++i) {
            const raw = rawEdits[i]
            if (raw === null || typeof raw !== "object" || Array.isArray(raw))
                return { ok: false, error: "invalid edit at index " + i }
            if (!Object.prototype.hasOwnProperty.call(raw, "entry")
                || !Object.prototype.hasOwnProperty.call(raw, "value"))
                return { ok: false, error: "edit at index " + i + " needs entry and value" }
            const requestedPath = typeof raw.entry === "string"
                ? raw.entry
                : (raw.entry && typeof raw.entry === "object" ? raw.entry.path : "")
            if (typeof requestedPath !== "string" || requestedPath.length === 0)
                return { ok: false, error: "edit at index " + i + " has an invalid entry" }
            let schemaEntry = null
            for (let j = 0; j < entries.length; ++j) {
                if (entries[j] && entries[j].path === requestedPath) {
                    schemaEntry = entries[j]
                    break
                }
            }
            if (schemaEntry === null)
                return { ok: false, error: "unknown configuration entry" }
            const requestedRuntime = Object.prototype.hasOwnProperty.call(raw, "runtimeChoices")
                ? raw.runtimeChoices : undefined
            let validationEntry = schemaEntry
            let validated = ConfigModel.validateValue(schemaEntry, raw.value)
            if (!validated.ok && schemaEntry.type === "enum" && schemaEntry.dynamic === true
                && Array.isArray(schemaEntry.choices) && Array.isArray(requestedRuntime)
                && requestedRuntime.length > 0) {
                let runtimeAccepted = false
                const extras = []
                for (let r = 0; r < requestedRuntime.length; ++r) {
                    const option = requestedRuntime[r]
                    if (option === null || option === undefined) continue
                    let candidate = option
                    if (typeof option === "object") {
                        if (Array.isArray(option)
                            || !Object.prototype.hasOwnProperty.call(option, "value"))
                            continue
                        if (option.unavailable === true) continue
                        candidate = option.value
                    }
                    if (typeof candidate !== "string" || candidate.length === 0) continue
                    if (candidate === raw.value) runtimeAccepted = true
                    let canonical = false
                    for (let c = 0; c < schemaEntry.choices.length; ++c) {
                        const choice = schemaEntry.choices[c]
                        if (choice !== null && typeof choice === "object"
                            && choice.value === candidate) {
                            canonical = true
                            break
                        }
                    }
                    if (canonical) continue
                    let duplicate = false
                    for (let e = 0; e < extras.length; ++e) {
                        if (extras[e] === candidate) {
                            duplicate = true
                            break
                        }
                    }
                    if (!duplicate) extras.push(candidate)
                }
                if (runtimeAccepted) {
                    const derivedChoices = []
                    for (let c2 = 0; c2 < schemaEntry.choices.length; ++c2)
                        derivedChoices.push(schemaEntry.choices[c2])
                    for (let e2 = 0; e2 < extras.length; ++e2)
                        derivedChoices.push({ value: extras[e2] })
                    const derived = {}
                    for (const key in schemaEntry) {
                        if (Object.prototype.hasOwnProperty.call(schemaEntry, key))
                            derived[key] = schemaEntry[key]
                    }
                    derived.choices = derivedChoices
                    validationEntry = derived
                    validated = ConfigModel.validateValue(validationEntry, raw.value)
                }
            }
            if (!validated.ok)
                return { ok: false, error: requestedPath + ": " + validated.error }
            out.push({ entry: validationEntry, value: validated.value, path: requestedPath })
        }
        return { ok: true, edits: out }
    }

    function _adoptDisk(disk: var): void {
        root._config = ConfigModel.clone(disk)
        root._snapshot = ConfigModel.clone(disk)
        root._hasSnapshot = true
    }

    function _lookupValue(obj: var, path: string): var {
        const parts = path.split(".")
        let current = obj
        for (let i = 0; i < parts.length; ++i) {
            const part = parts[i]
            if (current === null || current === undefined || typeof current !== "object"
                || Array.isArray(current)
                || !Object.prototype.hasOwnProperty.call(current, part))
                return { found: false, value: undefined }
            current = current[part]
        }
        return { found: true, value: current }
    }

    function _deepEqual(a: var, b: var): bool {
        if (a === b) return true
        if (a === null || b === null || typeof a !== "object" || typeof b !== "object")
            return false
        const aIsArray = Array.isArray(a)
        const bIsArray = Array.isArray(b)
        if (aIsArray || bIsArray) {
            if (!aIsArray || !bIsArray || a.length !== b.length) return false
            for (let i = 0; i < a.length; ++i)
                if (!root._deepEqual(a[i], b[i])) return false
            return true
        }
        const aKeys = Object.keys(a)
        const bKeys = Object.keys(b)
        if (aKeys.length !== bKeys.length) return false
        for (let j = 0; j < aKeys.length; ++j) {
            const key = aKeys[j]
            if (!Object.prototype.hasOwnProperty.call(b, key)) return false
            if (!root._deepEqual(a[key], b[key])) return false
        }
        return true
    }

    function _sameLookup(a: var, b: var): bool {
        if (a.found !== b.found) return false
        if (!a.found) return true
        return root._deepEqual(a.value, b.value)
    }

    function _utf8Length(text: string): int {
        let length = 0
        for (let i = 0; i < text.length; ++i) {
            const c = text.charCodeAt(i)
            if (c < 0x80) {
                length += 1
            } else if (c < 0x800) {
                length += 2
            } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
                const d = text.charCodeAt(i + 1)
                if (d >= 0xDC00 && d <= 0xDFFF) {
                    length += 4
                    i += 1
                } else {
                    length += 3
                }
            } else {
                length += 3
            }
        }
        return length
    }

    function _pump(): void {
        if (root._pumping || root._writeActive || root._initActive) return
        root._pumping = true
        while (!root._writeActive && root._queue.length > 0) {
            const tx = root._queue.shift()
            root._startTransaction(tx)
        }
        root._pumping = false
        if (root._refreshAfter && !root.busy) {
            root._refreshAfter = false
            root.refresh()
        }
    }

    function _startTransaction(tx: var): void {
        const fresh = root._readFresh()
        if (!fresh.ok) {
            root._error = fresh.error
            return
        }
        const disk = fresh.value
        let next = ConfigModel.clone(disk)
        const desired = []
        for (let i = 0; i < tx.edits.length; ++i) {
            const edit = tx.edits[i]
            const step = ConfigModel.setTyped(next, edit.entry, edit.value)
            if (!step.ok) {
                root._error = edit.path + ": " + step.error
                return
            }
            next = step.config
            desired.push({ path: edit.path, value: ConfigModel.getPath(next, edit.path, undefined) })
        }

        if (root._hasSnapshot) {
            for (let j = 0; j < desired.length; ++j) {
                const item = desired[j]
                const current = root._lookupValue(disk, item.path)
                const baseline = root._lookupValue(root._snapshot, item.path)
                if (!root._sameLookup(current, baseline)) {
                    if (!current.found || !root._deepEqual(current.value, item.value)) {
                        root._adoptDisk(disk)
                        root._error = item.path + " changed on disk; reload and retry"
                        return
                    }
                }
            }
        }

        const changed = ConfigModel.diffPaths(disk, next)
        if (changed.length === 0) {
            root._adoptDisk(disk)
            root._error = ""
            return
        }

        const nextText = ConfigModel.serializeConfig(next)
        root._inFlight = {
            next: next,
            changed: changed,
            target: root.filePath,
            oldText: fresh.text,
            oldLen: root._utf8Length(fresh.text),
        }
        root._writeTarget = root.filePath
        root._writeOldLen = root._inFlight.oldLen
        root._writeOldText = fresh.text
        root._writeNewText = nextText
        root._writeActive = true
        writer.command = [
            "bash", "-c", root._writeScript, "gsr-config-write",
            root._writeTarget, String(root._writeOldLen),
        ]
        writer.stdinEnabled = true
        writer.running = true
    }

    function _initExited(exitCode: int, exitStatus: int): void {
        if (!root._initActive) return
        root._initActive = false
        if (exitCode === 0 && exitStatus === 0) {
            root._missing = false
            root.refresh()
        } else if (exitCode === 75) {
            root.refresh()
        } else {
            root._error = "could not create config_ui (exit " + exitCode + ")"
        }
        root._pump()
    }

    function _writeExited(exitCode: int, exitStatus: int): void {
        if (!root._writeActive) return
        const flight = root._inFlight
        root._writeActive = false
        root._inFlight = null
        root._writeTarget = ""
        root._writeOldLen = 0
        root._writeOldText = ""
        root._writeNewText = ""
        if (exitCode === 0 && exitStatus === 0) {
            root._config = ConfigModel.clone(flight.next)
            root._snapshot = ConfigModel.clone(flight.next)
            root._hasSnapshot = true
            root._error = ""
            root.committed(flight.changed.slice())
        } else if (exitCode === 75) {
            const fresh = root._readFresh()
            if (fresh.ok) root._adoptDisk(fresh.value)
            root._error = "config_ui changed on disk; not overwritten"
        } else {
            root._error = "could not save config_ui (exit " + exitCode + ")"
        }
        root._pump()
    }
}
