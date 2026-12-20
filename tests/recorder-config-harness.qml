import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property var cfg: null
    property var commits: []
    property var onCommit: null
    property string configPath: Quickshell.env("RC_CONFIG") || ""
    property string pluginDir: Quickshell.env("RC_PLUGIN_DIR") || ""
    property string scenario: Quickshell.env("RC_SCENARIO") || ""
    property var shellCallback: null
    property string shellStdin: ""
    property var idleCallback: null
    property var onScriptExit: null
    property var forwardedEdit: null
    property var forwardedBatch: null

    signal forwardEdit(var entry, var value)
    signal forwardBatch(var edits, var runtimeChoices)

    function whenIdle(callback) {
        if (!root.cfg || !root.cfg.busy) {
            callback()
            return
        }
        root.idleCallback = callback
        if (!idlePoll.running) idlePoll.start()
    }

    function finish(obj) {
        timeout.stop()
        console.log("RCRESULT " + JSON.stringify(obj))
        Qt.exit(0)
    }

    function fatal(message) {
        console.log("RCRESULT " + JSON.stringify({ fatal: String(message) }))
        Qt.exit(1)
    }

    function entry(path) {
        const entries = root.cfg?.schema?.entries || []
        for (let i = 0; i < entries.length; ++i)
            if (entries[i].path === path) return entries[i]
        return null
    }

    function configValue(path) {
        const parts = path.split(".")
        let current = root.cfg?.config
        for (let i = 0; i < parts.length; ++i) {
            if (current === null || current === undefined || typeof current !== "object") return undefined
            current = current[parts[i]]
        }
        return current
    }

    function writeConfig(text, callback) {
        root.shellCallback = callback
        root.shellStdin = text
        shell.command = ["bash", "-c", "cat > \"$1\"", "bash", root.configPath]
        shell.stdinEnabled = true
        shell.running = true
    }

    function hasCommitted(paths) {
        return root.commits.some(list => JSON.stringify(list) === JSON.stringify(paths))
    }

    Process {
        id: shell
        stdinEnabled: false
        onStarted: {
            if (root.shellStdin.length > 0) shell.write(root.shellStdin)
            shell.stdinEnabled = false
        }
        onExited: (code, status) => {
            const callback = root.shellCallback
            root.shellCallback = null
            root.shellStdin = ""
            if (callback) callback(code)
        }
    }

    Process {
        id: initScriptProbe
        onExited: (code, status) => {
            const callback = root.onScriptExit
            root.onScriptExit = null
            if (callback) callback(code, status)
        }
    }

    Timer {
        id: idlePoll
        interval: 20
        repeat: true
        onTriggered: {
            if (!root.cfg || root.cfg.busy) return
            idlePoll.stop()
            const callback = root.idleCallback
            root.idleCallback = null
            if (callback) callback()
        }
    }

    Connections {
        target: root.cfg
        function onCommitted(paths) {
            root.commits.push(paths)
            if (root.onCommit) root.onCommit(paths)
        }
    }

    Connections {
        target: root
        function onForwardEdit(entry, value) {
            const ok = root.cfg.edit(entry, value)
            root.forwardedEdit = { ok: ok, error: root.cfg.error }
        }
        function onForwardBatch(edits, runtimeChoices) {
            const ok = root.cfg.batchEdit(edits, runtimeChoices)
            root.forwardedBatch = { ok: ok, error: root.cfg.error }
        }
    }

    Timer {
        id: setupTimer
        interval: 40
        onTriggered: root.runScenario()
    }

    Timer {
        id: settleTimer
        interval: 120
        onTriggered: root.afterSettle()
    }

    property var afterSettle: null

    Timer {
        id: timeout
        interval: 5000
        running: true
        onTriggered: {
            console.log("RCRESULT " + JSON.stringify({ timeout: true }))
            Qt.exit(3)
        }
    }

    function runScenario() {
        if (root.scenario === "expose_and_refresh") {
            const initial = {
                entries: root.cfg.schema?.entries?.length || 0,
                hasWidthEntry: root.entry("record.record_options.video_width") !== null,
                width: configValue("record.record_options.video_width"),
                keep: configValue("unknown.keep"),
                error: root.cfg.error,
                busy: root.cfg.busy,
            }
            const external = JSON.stringify({
                record: { record_options: { video_width: 1440 } },
                unknown: { keep: "from-disk", external: 7 },
                streaming: { youtube: { key: "STREAM_SECRET_DO_NOT_LOG_12345" } },
            }, null, 2) + "\n"
            root.writeConfig(external, function(code) {
                root.cfg.refresh()
                root.finish({
                    initial: initial,
                    writeCode: code,
                    width: configValue("record.record_options.video_width"),
                    keep: configValue("unknown.keep"),
                    external: configValue("unknown.external"),
                    hasSecretsPath: root.entry("streaming.youtube.key") !== null,
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                })
            })
            return
        }

        if (root.scenario === "edit_confirm") {
            const target = "record.record_options.video_width"
            const accepted = root.cfg.edit(root.entry(target), 2560)
            const busyAfter = root.cfg.busy
            root.onCommit = function(paths) {
                root.finish({
                    accepted: accepted,
                    busyAfter: busyAfter,
                    paths: paths,
                    busyAtCommit: root.cfg.busy,
                    width: configValue(target),
                    keep: configValue("unknown.keep"),
                    error: root.cfg.error,
                })
            }
            return
        }

        if (root.scenario === "invalid_edits") {
            const results = []
            const boolEntry = root.cfg.schema.entries.find(e => e.type === "bool")
            const intEntry = root.cfg.schema.entries.find(e => e.type === "int" && typeof e.max === "number")
            const enumEntry = root.cfg.schema.entries.find(e => e.type === "enum")
            function attempt(name, editEntry, value) {
                const ok = root.cfg.edit(editEntry, value)
                results.push({ name: name, ok: ok, error: root.cfg.error })
            }
            attempt("bool-type", boolEntry, "yes")
            attempt("int-max", intEntry, intEntry.max + 1)
            attempt("enum-value", enumEntry, "__definitely_not_a_choice__")
            attempt("unknown-path", { path: "nope.nope", type: "bool" }, true)
            const batchOk = root.cfg.batchEdit([
                { entry: intEntry, value: intEntry.min },
                { entry: boolEntry, value: "yes" },
            ])
            results.push({ name: "batch-invalid", ok: batchOk, error: root.cfg.error })
            root.afterSettle = function() {
                root.finish({ results: results, commits: root.commits, busy: root.cfg.busy })
            }
            settleTimer.start()
            return
        }

        if (root.scenario === "corrupt_initial") {
            const initialError = root.cfg.error
            const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
            root.afterSettle = function() {
                root.finish({
                    initialError: initialError,
                    accepted: accepted,
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    commits: root.commits,
                })
            }
            settleTimer.start()
            return
        }

        if (root.scenario === "corrupt_external") {
            const initialError = root.cfg.error
            root.writeConfig("{ not valid json\n", function(code) {
                const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
                root.afterSettle = function() {
                    root.finish({
                        writeCode: code,
                        initialError: initialError,
                        accepted: accepted,
                        error: root.cfg.error,
                        busy: root.cfg.busy,
                        commits: root.commits,
                    })
                }
                settleTimer.start()
            })
            return
        }

        if (root.scenario === "missing_file") {
            const initialError = root.cfg.error
            const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
            root.afterSettle = function() {
                root.finish({
                    initialError: initialError,
                    accepted: accepted,
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    commits: root.commits,
                })
            }
            settleTimer.start()
            return
        }

        if (root.scenario === "batch_atomic") {
            const edits = [
                { entry: root.entry("record.record_options.video_width"), value: 2560 },
                { entry: root.entry("record.record_options.record_cursor"), value: false },
            ]
            const accepted = root.cfg.batchEdit(edits)
            const busyAfter = root.cfg.busy
            root.onCommit = function(paths) {
                root.finish({
                    accepted: accepted,
                    busyAfter: busyAfter,
                    paths: paths,
                    busyAtCommit: root.cfg.busy,
                    width: configValue("record.record_options.video_width"),
                    cursor: configValue("record.record_options.record_cursor"),
                    keep: configValue("unknown.keep"),
                    error: root.cfg.error,
                })
            }
            return
        }

        if (root.scenario === "fresh_merge_unknown") {
            const external = JSON.stringify({
                record: { record_options: { video_width: 1920, record_cursor: true } },
                unknown: { keep: "orig", external: 42 },
                streaming: { youtube: { key: "STREAM_SECRET_DO_NOT_LOG_12345" } },
            }, null, 2) + "\n"
            root.writeConfig(external, function(code) {
                const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
                root.onCommit = function(paths) {
                    root.finish({
                        writeCode: code,
                        accepted: accepted,
                        paths: paths,
                        width: configValue("record.record_options.video_width"),
                        keep: configValue("unknown.keep"),
                        external: configValue("unknown.external"),
                        error: root.cfg.error,
                    })
                }
            })
            return
        }

        if (root.scenario === "conflict") {
            const external = JSON.stringify({
                record: { record_options: { video_width: 1280, record_cursor: true } },
                unknown: { keep: "orig", external: "newer" },
                streaming: { youtube: { key: "STREAM_SECRET_DO_NOT_LOG_12345" } },
            }, null, 2) + "\n"
            root.writeConfig(external, function(code) {
                const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
                root.afterSettle = function() {
                    root.finish({
                        writeCode: code,
                        accepted: accepted,
                        error: root.cfg.error,
                        busy: root.cfg.busy,
                        commits: root.commits,
                        width: configValue("record.record_options.video_width"),
                    })
                }
                settleTimer.start()
            })
            return
        }

        if (root.scenario === "queued") {
            const acceptedA = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
            const acceptedB = root.cfg.edit(root.entry("record.record_options.video_height"), 1440)
            const busyAfter = root.cfg.busy
            root.onCommit = function() {
                if (root.commits.length < 2) return
                root.finish({
                    acceptedA: acceptedA,
                    acceptedB: acceptedB,
                    busyAfter: busyAfter,
                    busyFinal: root.cfg.busy,
                    commits: root.commits,
                    width: configValue("record.record_options.video_width"),
                    height: configValue("record.record_options.video_height"),
                    keep: configValue("unknown.keep"),
                    error: root.cfg.error,
                })
            }
            return
        }

        if (root.scenario === "runtime_monitor") {
            const target = "record.record_options.record_area_option"
            const entry = root.entry(target)
            const before = JSON.stringify(entry)
            const runtimeChoices = [
                { value: "focused_monitor", label: "Focused monitor" },
                { value: "eDP-1", label: "Monitor eDP-1 (1920x1080)" },
                { value: "HDMI-A-1", label: "Monitor HDMI-A-1 (2560x1440)" },
                { value: "eDP-2", label: "Monitor eDP-2 (unavailable)", unavailable: true, disabled: true },
            ]
            const accepted = root.cfg.edit(entry, "eDP-1", runtimeChoices)
            root.onCommit = function(paths) {
                root.cfg.refresh()
                const after = root.entry(target)
                root.finish({
                    accepted: accepted,
                    paths: paths,
                    value: configValue(target),
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    schemaUnchanged: JSON.stringify(after) === before,
                    schemaChoices: after.choices.map(c => c.value),
                    schemaLabel: after.label,
                    schemaDefault: after.default,
                    schemaNote: after.note,
                })
            }
            return
        }

        if (root.scenario === "runtime_rules") {
            const target = "record.record_options.record_area_option"
            const entry = root.entry(target)
            const beforeSchema = JSON.stringify(root.cfg.schema)
            const rejections = []
            function reject(name, editEntry, value, runtimeChoices) {
                const ok = root.cfg.edit(editEntry, value, runtimeChoices)
                rejections.push({ name: name, ok: ok, error: root.cfg.error })
            }
            reject("unavailable", entry, "eDP-2", [
                { value: "eDP-2", label: "Monitor eDP-2", unavailable: true },
                "eDP-1",
            ])
            reject("outside-authoritative-set", entry, "HDMI-A-1", ["eDP-1"])
            reject("non-dynamic-enum", root.entry("record.record_options.audio_codec"), "alac", [
                "alac", "opus", "eDP-1",
            ])
            const acceptedCanonical = root.cfg.edit(entry, "screen", ["eDP-1"])
            root.onCommit = function(paths) {
                root.finish({
                    rejections: rejections,
                    acceptedCanonical: acceptedCanonical,
                    paths: paths,
                    value: configValue(target),
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    schemaUnchanged: JSON.stringify(root.cfg.schema) === beforeSchema,
                })
            }
            return
        }

        if (root.scenario === "runtime_batch") {
            const target = "record.record_options.record_area_option"
            const entry = root.entry(target)
            const widthEntry = root.entry("record.record_options.video_width")
            const beforeSchema = JSON.stringify(root.cfg.schema)
            const accepted = root.cfg.batchEdit([
                {
                    entry: entry,
                    value: "eDP-1",
                    runtimeChoices: [
                        { value: "eDP-1", label: "Monitor eDP-1 (1920x1080)" },
                        "HDMI-A-1",
                        { value: "eDP-2", unavailable: true },
                    ],
                },
                { entry: widthEntry, value: 2560 },
            ])
            root.onCommit = function(paths) {
                root.finish({
                    accepted: accepted,
                    paths: paths,
                    value: configValue(target),
                    width: configValue("record.record_options.video_width"),
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    schemaUnchanged: JSON.stringify(root.cfg.schema) === beforeSchema,
                })
            }
            return
        }

        if (root.scenario === "qml_sequence_ingress") {
            const audioEntry = root.entry("record.record_options.audio_track_item")
            const areaEntry = root.entry("record.record_options.record_area_option")
            const beforeSchema = JSON.stringify(root.cfg.schema)
            root.forwardEdit(audioEntry, {
                length: 1,
                0: { name: "", audio_inputs: ["default_output"], application_audio_invert: false },
            })
            root.forwardBatch([
                {
                    entry: audioEntry,
                    value: [
                        { name: "", audio_inputs: ["device:default_output"], application_audio_invert: false },
                        { name: "", audio_inputs: ["device:aec_mic"], application_audio_invert: false },
                    ],
                },
                {
                    entry: areaEntry,
                    value: "eDP-1",
                    runtimeChoices: [
                        { value: "eDP-1", label: "Monitor eDP-1 (1920x1080)" },
                        "HDMI-A-1",
                        { value: "eDP-2", label: "Monitor eDP-2", unavailable: true },
                    ],
                },
            ], undefined)
            root.onCommit = function(paths) {
                root.finish({
                    forwardedEdit: root.forwardedEdit,
                    forwardedBatch: root.forwardedBatch,
                    paths: paths,
                    audioTracks: configValue("record.record_options.audio_track_item"),
                    area: configValue("record.record_options.record_area_option"),
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    schemaUnchanged: JSON.stringify(root.cfg.schema) === beforeSchema,
                })
            }
            return
        }

        if (root.scenario === "initialize_first_run") {
            const before = {
                missing: root.cfg.missing,
                error: root.cfg.error,
                busy: root.cfg.busy,
                config: JSON.stringify(root.cfg.config),
            }
            const blocked = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
            const blockedError = root.cfg.error
            const blockedBusy = root.cfg.busy
            const started = root.cfg.initialize()
            const busyAfterStart = root.cfg.busy
            const secondStart = root.cfg.initialize()
            root.whenIdle(function() {
                const afterInit = {
                    missing: root.cfg.missing,
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    config: JSON.stringify(root.cfg.config),
                    raw: root.cfg._readFresh().text,
                }
                const accepted = root.cfg.edit(root.entry("record.record_options.video_width"), 2560)
                root.onCommit = function(paths) {
                    root.finish({
                        before: before,
                        blocked: blocked,
                        blockedError: blockedError,
                        blockedBusy: blockedBusy,
                        started: started,
                        busyAfterStart: busyAfterStart,
                        secondStart: secondStart,
                        afterInit: afterInit,
                        accepted: accepted,
                        paths: paths,
                        width: configValue("record.record_options.video_width"),
                        error: root.cfg.error,
                        busy: root.cfg.busy,
                    })
                }
            })
            return
        }

        if (root.scenario === "initialize_existing") {
            const before = {
                missing: root.cfg.missing,
                error: root.cfg.error,
                busy: root.cfg.busy,
                commits: root.commits.length,
            }
            const started = root.cfg.initialize()
            const busyAfterStart = root.cfg.busy
            root.afterSettle = function() {
                root.finish({
                    before: before,
                    started: started,
                    busyAfterStart: busyAfterStart,
                    missing: root.cfg.missing,
                    error: root.cfg.error,
                    busy: root.cfg.busy,
                    commits: root.commits,
                    config: root.cfg.config,
                })
            }
            settleTimer.start()
            return
        }

        if (root.scenario === "init_no_clobber") {
            root.onScriptExit = function(code, status) {
                root.finish({ exitCode: code, exitStatus: status })
            }
            initScriptProbe.command = ["bash", "-c", root.cfg._initScript, "gsr-config-init", root.configPath]
            initScriptProbe.running = true
            return
        }

        root.fatal("unknown scenario: " + root.scenario)
    }

    Component.onCompleted: {
        const component = Qt.createComponent("file://" + root.pluginDir + "/RecorderConfig.qml")
        if (component.status !== Component.Ready) {
            root.fatal("RecorderConfig load: " + component.errorString())
            return
        }
        root.cfg = component.createObject(root, { "filePath": root.configPath })
        if (!root.cfg) {
            root.fatal("RecorderConfig create failed")
            return
        }
        setupTimer.start()
    }
}
