pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.shared.overlay
import qs.services
import qs.services.deferred
import "config.js" as ConfigModel
import "recorderView.js" as View

// Native built-in wrapper for the opt-in Replay & advanced face. The host Recorder.qml
// loads this Item in place of the stock face; it owns no window, provider registry or IPC.
Item {
    id: root

    required property bool benchOpen

    readonly property real d: OverlayLook.d
    readonly property real minimumHeight: Math.max(1, Math.round(160 * root.d))
    readonly property real maximumHeight: Math.max(root.minimumHeight, Math.round(620 * root.d))

    implicitWidth: Math.max(1, Math.round(340 * root.d))
    implicitHeight: {
        var candidate = root._page === "settings"
            ? (settingsItem ? Number(settingsItem.implicitHeight) : NaN)
            : (homeItem ? Number(homeItem.implicitHeight) : NaN)
        if (!isFinite(candidate) || candidate <= 0)
            candidate = root._page === "settings" ? Math.round(460 * root.d) : Math.round(360 * root.d)
        return Math.max(root.minimumHeight, Math.min(root.maximumHeight, Math.round(candidate)))
    }

    anchors.fill: parent
    clip: true

    // ------------------------------------------------------------------ composition state
    property string _page: "home"
    property string _settingsGroup: ""
    property var _captureEntry: null
    property string _notice: ""
    property string _hotkeyError: ""
    // Pending hotkey transaction: niri bind is written before config_ui.
    property string _hotkeyPath: ""
    property var _hotkeyEntry: null
    property var _hotkeyPersistValue: undefined
    property var _hotkeyChoices: undefined
    property bool _hotkeyPrevOwned: false
    property var _hotkeyPrevValue: null
    property bool _hotkeyPersistActive: false
    property bool _hotkeyRollbackActive: false
    property string _hotkeyRollbackMessage: ""
    readonly property bool _hotkeyBusy: root._hotkeyPath.length > 0

    // Visibility in the real scene, not just our own `visible`: the host hides its
    // contentItem while tuning and the Loader can hide the face independently.
    readonly property bool activeInScene: {
        if (!root.benchOpen) return false
        var node = root
        while (node) {
            if (node.visible !== undefined && !node.visible) return false
            node = node.parent
        }
        return true
    }

    // ------------------------------------------------------------------ backends
    RecorderConfig {
        id: recorderConfig
    }

    RecorderCapabilities {
        id: capabilities
        // Read-only probes run only while Settings is actually being shown.
        active: root.activeInScene && root._page === "settings"
        config: recorderConfig.config
    }

    // Raw GSR config tokens per dynamic schema path; capabilities map raw values
    // to GSR-UI labels and keep a configured-but-absent value visible as unavailable.
    readonly property var dynamicChoices: {
        var out = {}
        var catalog = capabilities.catalog
        if (!capabilities.loaded || !catalog) return out
        var schema = recorderConfig.schema
        if (!schema || !Array.isArray(schema.entries)) return out
        var cfg = recorderConfig.config || ({})
        for (var i = 0; i < schema.entries.length; i++) {
            var entry = schema.entries[i]
            if (!entry || entry.dynamic !== true || entry.type !== "enum"
                    || typeof entry.path !== "string" || entry.path.length === 0)
                continue
            var current = ConfigModel.getPath(cfg, entry.path, undefined)
            if (current === undefined || current === null) current = entry.default
            var cameraPath = undefined
            if (/(?:^|\.)webcam_video_format$/.test(entry.path)) {
                var mode = entry.path.split(".")[0]
                var options = cfg && cfg[mode] && cfg[mode].record_options ? cfg[mode].record_options : null
                var source = options ? options.webcam_source : undefined
                cameraPath = typeof source === "string" ? source : ""
            }
            out[entry.path] = capabilities.choicesFor(entry, current, cameraPath)
        }
        return out
    }

    readonly property var audioCatalog: {
        var catalog = capabilities.catalog
        return capabilities.loaded && catalog && catalog.audio ? catalog.audio : ({})
    }

    readonly property string _settingsError: {
        var err = String(recorderConfig.error ?? "")
        if (recorderConfig.missing === true && err === "config_ui not found") return ""
        if (err === "config_ui changed on disk; not overwritten")
            return Translation.tr("Config changed on disk; nothing written")
        return err
    }

    readonly property var settingsBanners: {
        var out = []
        var err = root._settingsError
        if (err.length > 0) {
            out.push({ id: "error", text: err, kind: "error", actionLabel: "", dismissLabel: "" })
        }
        if (root._hotkeyError.length > 0 && root._hotkeyError !== err) {
            out.push({ id: "hotkey-error", text: root._hotkeyError, kind: "error", actionLabel: "", dismissLabel: "" })
        }
        if (recorderConfig.missing === true && !recorderConfig.busy) {
            out.push({
                id: "setup",
                text: Translation.tr("GPU Screen Recorder settings were not found."),
                kind: "info",
                actionLabel: Translation.tr("Set up settings"),
                dismissLabel: ""
            })
        }
        if (root._notice.length > 0 && err.length === 0) {
            out.push({ id: "notice", text: root._notice, kind: "info", actionLabel: "", dismissLabel: "" })
        }
        return out
    }

    // ------------------------------------------------------------------ lifecycle
    function _resetToHome(): void {
        if (root._captureEntry !== null) {
            var chord = captureLoader.item
            root._captureEntry = null
            if (chord && typeof chord.cancel === "function") chord.cancel()
        }
        root._captureEntry = null
        root._page = "home"
        root._settingsGroup = ""
        root._notice = ""
    }

    function _openSettings(group: string): void {
        root._captureEntry = null
        root._settingsGroup = typeof group === "string" ? group : ""
        root._page = "settings"
        root._notice = ""
        root._hotkeyError = ""
        // Pick up first-run defaults or external edits. Read-only.
        recorderConfig.refresh()
    }

    function _goHome(): void {
        root._resetToHome()
    }

    function _beginCapture(entry: var): void {
        if (!entry) return
        if (root._hotkeyBusy || RecorderHotkeys.busy || recorderConfig.busy) {
            root._hotkeyError = Translation.tr("Another shortcut change is in progress.")
            return
        }
        if (!RecorderHotkeys.available) {
            root._hotkeyError = RecorderHotkeys.limitation
            return
        }
        root._captureEntry = entry
        if (!captureLoader.active) {
            captureLoader.active = true
        } else if (captureLoader.item && typeof captureLoader.item.restart === "function") {
            captureLoader.item.restart()
        }
    }

    function _cancelCapture(): void {
        root._captureEntry = null
    }

    function _captureAccepted(chord: var): void {
        var entry = root._captureEntry
        root._captureEntry = null
        if (!entry) return
        root._edit(entry, chord, undefined)
    }

    function _edit(entry: var, value: var, runtimeChoices: var): bool {
        if (!entry) return false
        root._notice = ""
        if (entry.type === "hotkey") return root._editHotkey(entry, value, runtimeChoices)
        if (entry.path === "main.hotkeys_enable_option") {
            root._hotkeyError = RecorderHotkeys.available
                ? Translation.tr("Keyboard shortcuts on niri are managed as niri key bindings; this GSR-UI enable option is not used.")
                : RecorderHotkeys.limitation
            return false
        }
        if (entry.type === "joystick" || String(entry.path || "").indexOf("main.joystick") === 0) {
            root._hotkeyError = Translation.tr("Controller hotkeys are not available in this recorder. Saved controller bindings are preserved.")
            return false
        }
        root._hotkeyError = ""
        var plan = View.webcamTransitionEdits(recorderConfig.schema, recorderConfig.config,
            capabilities.catalog, entry, value, runtimeChoices)
        if (plan !== null) return recorderConfig.batchEdit(plan, undefined)
        return recorderConfig.edit(entry, value, runtimeChoices)
    }

    function _editHotkey(entry: var, value: var, runtimeChoices: var): bool {
        if (root._hotkeyBusy || RecorderHotkeys.busy || recorderConfig.busy) {
            root._hotkeyError = Translation.tr("Another shortcut change is in progress.")
            return false
        }
        if (!RecorderHotkeys.available) {
            root._hotkeyError = RecorderHotkeys.limitation
            return false
        }
        if (!RecorderHotkeys.writable) {
            root._hotkeyError = RecorderHotkeys.error || Translation.tr("Niri configuration could not be verified.")
            return false
        }
        var path = String(entry.path || "")
        var isClear = value === null || value === undefined
        var persistValue = isClear ? { key: 0, modifiers: 0, keycode: -1 } : value
        var live = RecorderHotkeys.bindings ? RecorderHotkeys.bindings[path] : null
        root._hotkeyPath = path
        root._hotkeyEntry = entry
        root._hotkeyPersistValue = persistValue
        root._hotkeyChoices = runtimeChoices
        root._hotkeyPrevOwned = !!(live && live.owned)
        root._hotkeyPrevValue = root._hotkeyPrevOwned && live ? live.value : null
        root._hotkeyPersistActive = false
        root._hotkeyRollbackActive = false
        root._hotkeyError = ""
        var accepted = RecorderHotkeys.setHotkey(path, isClear ? null : value)
        if (!accepted && root._hotkeyPath === path && !root._hotkeyRollbackActive) {
            // Rejections normally arrive through completed(); never leave the edit stuck, busy.
            root._hotkeyPath = ""
            root._hotkeyEntry = null
            root._hotkeyPersistValue = undefined
            root._hotkeyChoices = undefined
            if (root._hotkeyError.length === 0)
                root._hotkeyError = RecorderHotkeys.error || Translation.tr("Could not save shortcut.")
        }
        return accepted
    }

    function _onHotkeyCompleted(path: string, ok: bool, message: string, conflict: var): void {
        if (path !== root._hotkeyPath) return
        if (root._hotkeyRollbackActive) {
            const base = root._hotkeyRollbackMessage
            const suffix = ok
                ? Translation.tr(" The shortcut was restored.")
                : Translation.tr(" The shortcut could not be restored: %1").arg(message || Translation.tr("unknown error"))
            root._hotkeyPath = ""
            root._hotkeyEntry = null
            root._hotkeyPersistValue = undefined
            root._hotkeyChoices = undefined
            root._hotkeyPersistActive = false
            root._hotkeyRollbackActive = false
            root._hotkeyRollbackMessage = ""
            root._hotkeyError = base + suffix
            return
        }
        if (!ok) {
            root._hotkeyPath = ""
            root._hotkeyEntry = null
            root._hotkeyPersistValue = undefined
            root._hotkeyChoices = undefined
            root._hotkeyPersistActive = false
            root._hotkeyError = String(message || Translation.tr("Could not save shortcut."))
            return
        }
        var current = ConfigModel.getPath(recorderConfig.config, root._hotkeyEntry.path, undefined)
        if (current !== undefined && current !== null
                && root._sameHotkey(current, root._hotkeyPersistValue)) {
            root._finishHotkeyPersist(Translation.tr("Shortcut saved"))
            return
        }
        root._hotkeyPersistActive = true
        const accepted = recorderConfig.edit(root._hotkeyEntry, root._hotkeyPersistValue, root._hotkeyChoices)
        if (!accepted && root._hotkeyPath.length > 0 && !root._hotkeyRollbackActive)
            root._rollbackHotkey(String(recorderConfig.error || Translation.tr("Could not save recorder settings.")))
        else if (accepted && root._hotkeyPersistActive && !root._hotkeyRollbackActive && !recorderConfig.busy) {
            // RecorderConfig returns without committed() for unchanged edits and some validation errors.
            if (String(recorderConfig.error).length > 0)
                root._rollbackHotkey(String(recorderConfig.error))
            else
                root._finishHotkeyPersist(Translation.tr("Shortcut saved"))
        }
    }

    function _sameHotkey(a: var, b: var): bool {
        if (!a || !b || typeof a !== "object" || typeof b !== "object") return false
        return (Number(a.key) || 0) === (Number(b.key) || 0)
            && (Number(a.modifiers) || 0) === (Number(b.modifiers) || 0)
            && (Number(a.keycode ?? -1)) === (Number(b.keycode ?? -1))
    }

    function _finishHotkeyPersist(message: string): void {
        root._hotkeyPath = ""
        root._hotkeyEntry = null
        root._hotkeyPersistValue = undefined
        root._hotkeyChoices = undefined
        root._hotkeyPersistActive = false
        root._hotkeyRollbackActive = false
        root._hotkeyRollbackMessage = ""
        root._hotkeyError = ""
        root._notice = message
    }

    function _rollbackHotkey(message: string): void {
        if (root._hotkeyRollbackActive || root._hotkeyPath.length === 0) return
        root._hotkeyRollbackMessage = message
        root._hotkeyRollbackActive = true
        root._hotkeyPersistActive = false
        const path = root._hotkeyPath
        const restoreValue = root._hotkeyPrevOwned ? root._hotkeyPrevValue : null
        const accepted = RecorderHotkeys.setHotkey(path, restoreValue)
        if (!accepted && root._hotkeyRollbackActive && root._hotkeyPath === path) {
            root._hotkeyPath = ""
            root._hotkeyEntry = null
            root._hotkeyPersistValue = undefined
            root._hotkeyChoices = undefined
            root._hotkeyRollbackActive = false
            root._hotkeyError = message + Translation.tr(" The shortcut could not be restored.")
        }
    }

    function _batchEdit(edits: var, runtimeChoices: var): bool {
        if (!edits || typeof edits.length !== "number" || edits.length === 0) return false
        var list = []
        for (var i = 0; i < edits.length; ++i) list.push(edits[i])
        root._notice = ""
        return recorderConfig.batchEdit(list, runtimeChoices === null ? undefined : runtimeChoices)
    }

    function _onCommitted(paths: var): void {
        if (root._hotkeyPersistActive) root._finishHotkeyPersist("")
        root._notice = Translation.tr("Saved; applies next time capture starts")
    }

    function _bannerAction(id: string): void {
        if (id !== "setup") return
        // initialize() re-probes disk itself and only creates a file for genuine NotFound;
        // a corrupt or unreadable file is reported untouched.
        if (recorderConfig.missing === true) {
            root._notice = ""
            recorderConfig.initialize()
        }
    }

    function _runLogical(logicalName: string): void {
        const name = String(logicalName ?? "")
        if (name.length === 0) return
        if (name === "reloadConfig") {
            RecorderEngine.reloadConfig()
            root._notice = Translation.tr("Saved; applies next time capture starts")
            return
        }
        OverlayContext.routeRecorderAction(name, RecorderEngine, recorderConfig.config || ({}))
    }

    function _openFolder(path: string): void {
        var target = String(path ?? "").trim()
        if (target.length === 0) return
        GlobalStates.overlayOpen = false
        ShellExec.openDirectory(target, Translation.tr("Open recorder folder"))
    }

    onBenchOpenChanged: if (!root.benchOpen) root._resetToHome()

    Component.onCompleted: {
        if (!root.benchOpen) root._resetToHome()
    }

    Connections {
        target: recorderConfig
        function onCommitted(paths) {
            root._onCommitted(paths)
        }
        function onErrorChanged() {
            if (root._hotkeyPersistActive && String(recorderConfig.error).length > 0)
                root._rollbackHotkey(String(recorderConfig.error))
        }
    }

    Connections {
        target: RecorderHotkeys
        function onCompleted(path, ok, message, conflict) {
            root._onHotkeyCompleted(path, ok, message, conflict)
        }
    }

    // ------------------------------------------------------------------ face
    RecorderHome {
        id: homeItem
        anchors.fill: parent
        visible: root._page === "home"
        enabled: visible
        state: RecorderEngine.state
        statusText: RecorderEngine.statusText
        config: recorderConfig.config
        runningBufferSeconds: RecorderEngine.runningBufferSeconds
        onAction: function(logicalName) { root._runLogical(logicalName) }
        onSettingsRequested: function(group) { root._openSettings(group) }
        onOpenFolder: function(path) { root._openFolder(path) }
    }

    RecorderSettings {
        id: settingsItem
        anchors.fill: parent
        visible: root._page === "settings"
        enabled: visible && root._captureEntry === null
        schema: recorderConfig.schema
        config: recorderConfig.config
        group: root._settingsGroup
        state: RecorderEngine.state
        runningBufferSeconds: RecorderEngine.runningBufferSeconds
        dynamicChoices: root.dynamicChoices
        audioCatalog: root.audioCatalog
        catalog: capabilities.catalog
        errorText: root._settingsError
        noticeText: root._notice
        busy: recorderConfig.busy || RecorderHotkeys.busy || root._hotkeyBusy
        banners: root.settingsBanners
        captureActive: root._captureEntry !== null
        onEdit: function(entry, value, runtimeChoices) { root._edit(entry, value, runtimeChoices) }
        onBatchEdit: function(edits, runtimeChoices) { root._batchEdit(edits, runtimeChoices) }
        onCaptureRequested: function(entry) { root._beginCapture(entry) }
        onAction: function(logicalName) { root._runLogical(logicalName) }
        onOpenFolder: function(path) { root._openFolder(path) }
        onBack: root._goHome()
        onBannerAction: function(id) { root._bannerAction(id) }
    }

    // Outside-click shield while chord capture owns the keyboard. Settings stays
    // loaded and visible underneath so its current group and scroll position survive.
    Item {
        id: captureShield
        anchors.fill: parent
        visible: root._captureEntry !== null
        z: 10
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function(mouse) {
                mouse.accepted = true
                if (captureLoader.item && typeof captureLoader.item.cancel === "function")
                    captureLoader.item.cancel()
            }
            onWheel: function(wheel) { wheel.accepted = true }
        }
    }

    Loader {
        id: captureLoader
        anchors.fill: parent
        visible: root._captureEntry !== null
        z: 20
        active: false
        sourceComponent: Component {
            Item {
                id: captureHost
                anchors.fill: parent
                readonly property alias active: chordItem.active
                readonly property alias issue: chordItem.issue
                function restart(): void {
                    if (typeof chordItem.restart === "function") chordItem.restart()
                }
                function cancel(): void {
                    if (typeof chordItem.cancel === "function") chordItem.cancel()
                }
                RecorderChordCapture {
                    id: chordItem
                    anchors.centerIn: parent
                    actionLabel: root._captureEntry ? String(root._captureEntry.label ?? "") : ""
                    onAccepted: function(chord) { root._captureAccepted(chord) }
                    onCancelled: root._cancelCapture()
                }
            }
        }
        onLoaded: if (item && typeof item.restart === "function") item.restart()
    }
}
