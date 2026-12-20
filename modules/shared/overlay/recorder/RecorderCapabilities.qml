pragma ComponentBehavior: Bound

// Lazily probed GPU Screen Recorder capabilities. Runs read-only probes only while
// active (Settings open) and on explicit refresh(); never polls, captures or edits config.

import QtQuick
import Quickshell
import Quickshell.Io
import "capabilities.js" as Cap

Scope {
    id: root

    property bool active: false
    property int timeoutMs: 3000
    property string gsrProgram: "gpu-screen-recorder"
    property var config: ({})

    readonly property bool loading: root._probing
    readonly property bool loaded: root._loaded
    readonly property var catalog: root._catalog
    readonly property bool available: root._loaded && root._catalog && root._catalog.errors
        ? root._catalog.errors.info === null && root._catalog.errors.captureOptions === null
        : false
    readonly property var limits: root._catalog && root._catalog.limits ? root._catalog.limits : []
    readonly property string error: {
        if (!root.limits || root.limits.length === 0) return ""
        var messages = []
        for (var i = 0; i < root.limits.length; ++i) messages.push(root.limits[i].message)
        return messages.join("; ")
    }

    // Entry/current/camera-aware choice list. Raw values match stored GSR config
    // tokens; a configured value missing from live probes stays visible as
    // { value, label: "<value> (unavailable)", unavailable: true, disabled: true }.
    function choicesFor(entry, current, cameraPath): var {
        return Cap.choicesFor(root._catalog, entry, current, cameraPath, root.config)
    }

    function webcamFormatsFor(cameraPath, current): var {
        return Cap.webcamFormatsFor(root._catalog, cameraPath, current)
    }

    function webcamSetupsFor(cameraPath, format, current): var {
        return Cap.webcamSetupsFor(root._catalog, cameraPath, format, current)
    }

    function refresh(): void {
        if (root._probing) return
        root._beginProbe()
    }

    property bool _completed: false
    property bool _probing: false
    property bool _loaded: false
    property var _catalog: ({})
    property var _results: ({})
    property var _sysfsNames: ({})
    property var _camerasToName: []
    property int _cameraNameIndex: 0
    property bool _infoDone: false
    property bool _captureDone: false
    property bool _audioDone: false
    property bool _appDone: false

    function _timeoutArgv(argv): var {
        var seconds = Math.max(0.1, root.timeoutMs / 1000)
        var out = ["timeout", "-k", "1", String(seconds) + "s"]
        for (var i = 0; i < argv.length; ++i) out.push(argv[i])
        return out
    }

    function _exitError(label, code): string {
        if (code === 124 || code === 137)
            return label + " timed out after " + root.timeoutMs + "ms"
        return label + " exited with code " + code
    }

    function _beginProbe(): void {
        if (root._probing || !root._completed) return
        root._probing = true
        root._loaded = false
        root._catalog = ({})
        root._results = {
            info: { ok: false, text: "", error: null },
            capture: { ok: false, text: "", error: null },
            audio: { ok: false, text: "", error: null },
            applicationAudio: { ok: false, text: "", error: null }
        }
        root._sysfsNames = ({})
        root._camerasToName = []
        root._cameraNameIndex = 0
        root._infoDone = false
        root._captureDone = false
        root._audioDone = false
        root._appDone = false

        infoProc.command = root._timeoutArgv([root.gsrProgram, "--info"])
        infoProc.running = true
        audioProc.command = root._timeoutArgv([root.gsrProgram, "--list-audio-devices"])
        audioProc.running = true
        appProc.command = root._timeoutArgv([root.gsrProgram, "--list-application-audio"])
        appProc.running = true
    }


    function _onInfoExited(code): void {
        var cardPath = ""
        var vendor = "unknown"
        if (code === 0) {
            var text = String(infoOut.text || "")
            root._results.info = { ok: true, text: text, error: null }
            var info = Cap.parseInfo(text)
            if (info.cardPath.length > 0) cardPath = info.cardPath
            if (info.vendor.length > 0) vendor = info.vendor
        } else {
            root._results.info = { ok: false, text: "", error: root._exitError(root.gsrProgram + " --info", code) }
        }
        root._infoDone = true
        captureProc.command = root._timeoutArgv([root.gsrProgram, "--list-capture-options", cardPath, vendor])
        captureProc.running = true
        root._checkDone()
    }

    function _onCaptureExited(code): void {
        if (code !== 0) {
            root._results.capture = {
                ok: false, text: "",
                error: root._exitError(root.gsrProgram + " --list-capture-options", code)
            }
            root._captureDone = true
            root._checkDone()
            return
        }
        var text = String(captureOut.text || "")
        root._results.capture = { ok: true, text: text, error: null }
        var capture = Cap.parseCaptureOptions(text)
        var paths = []
        for (var i = 0; i < capture.cameras.length; ++i) {
            var path = capture.cameras[i].path
            if (path.indexOf("/dev/video") === 0 && paths.indexOf(path) < 0) paths.push(path)
        }
        root._camerasToName = paths
        root._cameraNameIndex = 0
        root._probeNextCameraName()
    }

    function _probeNextCameraName(): void {
        if (root._cameraNameIndex >= root._camerasToName.length) {
            root._captureDone = true
            root._checkDone()
            return
        }
        var path = root._camerasToName[root._cameraNameIndex]
        cameraNameProc.command = root._timeoutArgv(["head", "-c", "256",
            "/sys/class/video4linux/" + path.slice(5) + "/name"])
        cameraNameProc.running = true
    }

    function _onCameraNameExited(code): void {
        if (code === 0) {
            var text = String(cameraNameOut.text || "")
            if (text.length > 0)
                root._sysfsNames[root._camerasToName[root._cameraNameIndex]] = text
        }
        root._cameraNameIndex += 1
        root._probeNextCameraName()
    }

    function _onAudioExited(code): void {
        if (code === 0) {
            root._results.audio = { ok: true, text: String(audioOut.text || ""), error: null }
        } else {
            root._results.audio = {
                ok: false, text: "",
                error: root._exitError(root.gsrProgram + " --list-audio-devices", code)
            }
        }
        root._audioDone = true
        root._checkDone()
    }

    function _onAppExited(code): void {
        if (code === 0) {
            root._results.applicationAudio = { ok: true, text: String(appOut.text || ""), error: null }
        } else {
            root._results.applicationAudio = {
                ok: false, text: "",
                error: root._exitError(root.gsrProgram + " --list-application-audio", code)
            }
        }
        root._appDone = true
        root._checkDone()
    }

    function _checkDone(): void {
        if (!root._probing || !root._infoDone || !root._captureDone
                || !root._audioDone || !root._appDone) return
        root._catalog = Cap.buildCatalog({
            info: root._results.info,
            capture: root._results.capture,
            audio: root._results.audio,
            applicationAudio: root._results.applicationAudio,
            sysfsNames: root._sysfsNames
        })
        root._probing = false
        root._loaded = true
    }

    onActiveChanged: {
        if (root.active) root._beginProbe()
    }

    Component.onCompleted: {
        root._completed = true
        if (root.active) root._beginProbe()
    }

    Process {
        id: infoProc
        stdinEnabled: false
        stdout: StdioCollector { id: infoOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => root._onInfoExited(exitCode)
    }

    Process {
        id: captureProc
        stdinEnabled: false
        stdout: StdioCollector { id: captureOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => root._onCaptureExited(exitCode)
    }

    Process {
        id: audioProc
        stdinEnabled: false
        stdout: StdioCollector { id: audioOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => root._onAudioExited(exitCode)
    }

    Process {
        id: appProc
        stdinEnabled: false
        stdout: StdioCollector { id: appOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => root._onAppExited(exitCode)
    }

    Process {
        id: cameraNameProc
        stdinEnabled: false
        stdout: StdioCollector { id: cameraNameOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => root._onCameraNameExited(exitCode)
    }
}
