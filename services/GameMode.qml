pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.services

/**
 * GameMode service - detects fullscreen windows and disables effects for performance.
 * 
 * Two activation modes:
 * - Manual: user toggle via toggle()/activate()/deactivate(). Persists to file.
 * - Auto-detect: activates when focused window is fullscreen, deactivates
 *   immediately when leaving fullscreen. Applies the same performance
 *   optimizations as manual mode (no panel/background hiding).
 */
Singleton {
    id: root

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    // Public API
    // Visible fullscreen state is already maintained reactively by NiriService.
    // Keep one automatic source of truth here; the old debounced _autoActive
    // cache could remain true after Niri had already reported fullscreen exit.
    readonly property bool _reactiveAutoActive: autoDetect && hasVisibleFullscreenWindow
    readonly property bool active: _manualActive || _reactiveAutoActive
    readonly property bool autoDetect: Config.options?.gameMode?.autoDetect ?? true
    property bool manuallyActivated: _manualActive
    readonly property bool autoActivated: !_manualActive && _reactiveAutoActive

    // Awake follows game mode. Remember the user's previous toggle, and drop
    // ownership if they change it while a game is running.
    property bool _awakeBeforeGame: false
    property bool _awakeOwnedByGame: false
    property bool _awakeSettingByGame: false

    onActiveChanged: {
        if (root.active) {
            if (!Idle.inhibit) {
                _awakeBeforeGame = false
                _awakeOwnedByGame = true
                _awakeSettingByGame = true
                Idle.toggleInhibit(true)
                _awakeSettingByGame = false
            } else {
                _awakeOwnedByGame = false
            }
        } else if (_awakeOwnedByGame) {
            _awakeSettingByGame = true
            Idle.toggleInhibit(_awakeBeforeGame)
            _awakeSettingByGame = false
            _awakeOwnedByGame = false
        }
    }

    Connections {
        target: Idle
        function onInhibitChanged() {
            if (!root._awakeSettingByGame && root._awakeOwnedByGame)
                root._awakeOwnedByGame = false
        }
    }
    
    // Surface mapping caused native crash loops; GameMode only suppresses work.
    
    // True if ANY window in ANY workspace is fullscreen (for toast suppression)
    readonly property bool hasAnyFullscreenWindow: checkAnyFullscreenWindow()

    // True only when a fullscreen window actually owns an active viewport.
    // `window.is_focused` is global and therefore insufficient on multi-output
    // sessions: a fullscreen tile can remain the active tile on an unfocused
    // monitor. NiriService tracks `active_window_id` per workspace, which is the
    // correct per-output owner signal.
    readonly property bool hasVisibleFullscreenWindow: {
        if (CompositorService.isJay) return hasFullscreenOnOutput("")
        if (!CompositorService.isNiri) return hasAnyFullscreenWindow
        return hasFullscreenOnOutput("")
    }
    
    // Outputs whose desktop rests under a fullscreen window: its surface stays mapped with its last frame and draws
    // nothing. It rests the moment the window covers it, so nothing Game mode turns off shows while the window grows,
    // and draws again a beat after it leaves, once what Game mode turned off is back: the first picture seen on the
    // way out is the last one seen on the way in.
    readonly property string _coveredNow: {
        if (CompositorService.isJay) return Quickshell.screens.map(screen => screen.name).filter(name => root.hasFullscreenOnOutput(name)).sort().join("\n")
        if (!CompositorService.isNiri) return ""
        return Object.keys(NiriService.outputs ?? {}).filter(name => root.hasFullscreenOnOutput(name)).sort().join("\n")
    }
    property var _resting: ({})
    property bool _desktopDrawn: false
    function _restCovered(): void {
        const next = {}
        for (const name of (root._coveredNow.length > 0 && root._desktopDrawn ? root._coveredNow.split("\n") : [])) next[name] = true
        root._resting = next
    }
    on_CoveredNowChanged: {
        const now = root._coveredNow.length > 0 ? root._coveredNow.split("\n") : []
        if (Object.keys(root._resting).some(name => !now.includes(name))) wakeTimer.restart()
        if (root._desktopDrawn && now.some(name => !root._resting[name])) {
            const next = Object.assign({}, root._resting)
            now.forEach(name => next[name] = true)
            root._resting = next
        }
    }
    Timer {
        id: wakeTimer
        interval: 300
        onTriggered: root._restCovered()
    }
    Timer {
        interval: 4000
        running: true
        onTriggered: {
            root._desktopDrawn = true
            root._restCovered()
        }
    }
    function desktopRestsOn(outputName: string): bool {
        return Boolean(root._resting[outputName])
    }

    // Suppress niri reload toast briefly after GameMode changes
    property bool suppressNiriToast: false

    // Internal state
    property bool _manualActive: false
    property bool _initialized: false

    // Config-driven behavior (reactive bindings - re-evaluated when Config changes)
    readonly property bool disableAnimations: Config.options?.gameMode?.disableAnimations ?? true
    readonly property bool disableEffects: Config.options?.gameMode?.disableEffects ?? true
    readonly property bool disableVisualizers: Config.options?.gameMode?.disableVisualizers ?? true
    readonly property bool disableReloadToasts: Config.options?.gameMode?.disableReloadToasts ?? true
    readonly property bool minimalMode: Config.options?.gameMode?.minimalMode ?? true
    readonly property bool visualizersSuppressed: active && disableVisualizers
    readonly property bool controlNiriAnimations: Config.options?.gameMode?.disableNiriAnimations ?? true

    onControlNiriAnimationsChanged: if (CompositorService.niriNative) niriAnimDebounce.restart()

    readonly property bool suppressNotifications: Config.options?.gameMode?.suppressNotifications ?? true

    // discover-overlay (a Discord overlay) closes while you play and comes back after, wherever it is
    // installed: as a systemd user unit or a plain process. Where it is absent (Void ships no package) the
    // option hides and nothing runs.
    readonly property bool disableDiscoverOverlay: Config.options?.gameMode?.disableDiscoverOverlay ?? true
    property bool discoverOverlayInstalled: false
    property string _discoverOverlayStoppedAs: ""   // "unit", "process", or "" when we stopped nothing

    Process {
        id: discoverOverlayProbe
        running: true
        command: ["/bin/sh", "-c", "command -v discover-overlay >/dev/null"]
        onExited: (exitCode, exitStatus) => root.discoverOverlayInstalled = exitCode === 0
    }

    // The pattern is anchored to the program itself (`discover-overlay …` or `python3 …/discover-overlay`), so it
    // never matches a shell, editor or grep whose command line merely mentions the name, this script included.
    Process {
        id: discoverOverlayStopProc
        command: ["/bin/sh", "-c",
            "p='^([^ ]*/)?(python[0-9.]* +)?([^ ]*/)?discover-overlay( |$)'; pgrep -f \"$p\" >/dev/null || exit 1; " +
            "u=discover-overlay.service; " +
            "if [ -d /run/systemd/system ] && systemctl --user is-active --quiet \"$u\"; then " +
            "systemctl --user stop \"$u\" && echo unit; exit; fi; " +
            "pkill -f \"$p\" && echo process"]
        stdout: StdioCollector {
            id: discoverOverlayStopOut
            onStreamFinished: root._discoverOverlayStoppedAs = (discoverOverlayStopOut.text ?? "").trim()
        }
    }

    Timer {
        id: discoverOverlayDebounce
        interval: 800
        onTriggered: {
            const shouldStop = root.active && root.disableDiscoverOverlay && root.discoverOverlayInstalled
            if (shouldStop && root._discoverOverlayStoppedAs === "") {
                discoverOverlayStopProc.running = true
            } else if (!shouldStop && root._discoverOverlayStoppedAs === "unit") {
                Quickshell.execDetached(["systemctl", "--user", "start", "discover-overlay.service"])
                root._discoverOverlayStoppedAs = ""
            } else if (!shouldStop && root._discoverOverlayStoppedAs === "process") {
                ShellExec.execDetachedArgs(["discover-overlay"], "Discover overlay")
                root._discoverOverlayStoppedAs = ""
            }
        }
    }

    onDisableDiscoverOverlayChanged: discoverOverlayDebounce.restart()

    // State file path
    readonly property string _stateFile: Quickshell.env("HOME") + "/.local/state/quickshell/user/gamemode_active"

    // IPC handler for external control
    /// Performance mode for gaming. Auto-detects fullscreen apps and disables animations/effects. Can also be toggled
    /// manually for those stubborn games that don't go fullscreen properly.
    ///
    /// ```kdl
    /// Super+F12 { spawn "inir" "gamemode" "toggle"; }
    /// ```
    IpcHandler {
        target: "gamemode"
        /// Toggle gamemode on/off
        function toggle(): void { root.toggle() }
        /// Force enable gamemode
        function activate(): void { root.activate() }
        /// Force disable gamemode
        function deactivate(): void { root.deactivate() }
        /// Print current gamemode state (e.g. `active (manual)`, `inactive (off)`)
        function status(): string {
            const state = root.active ? "active" : "inactive";
            const detail = root._manualActive ? "manual" : root.autoActivated ? "auto" : "off";
            return state + " (" + detail + ")";
        }
    }

    function toggle() {
        _manualActive = !_manualActive
        _saveState()
        root._log("[GameMode] Toggled manually:", _manualActive)
    }

    function activate() {
        _manualActive = true
        _saveState()
        root._log("[GameMode] Activated manually")
    }

    function deactivate() {
        _manualActive = false
        _saveState()
        root._log("[GameMode] Deactivated manually")
    }

    function _saveState() {
        saveProcess.running = true
    }

    function _loadState() {
        stateReader.reload()
    }

    // Check if a window is fullscreen. Current Niri snapshots do not expose a
    // dependable is_fullscreen field, so derive it from Niri's own window layout.
    // Do not use foreign-toplevel fullscreen here: those handles can outlive a
    // Niri fullscreen transition and report stale state after the window exited.
    function isWindowFullscreen(window) {
        if (!window) return false
        if (!CompositorService.isNiri) return false

        // Umbriel, Rin and Hyprland supply an authoritative fullscreen flag.
        // A maximized or borderless window can have the same dimensions as
        // its output without entering fullscreen. Only Niri needs the
        // geometry fallback.
        if (CompositorService.toplevelIds) return window.is_fullscreen === true
        if (window.is_fullscreen === true) return true

        // Fallback: compare window size to output logical size
        const winSize = window.layout?.window_size
        if (!winSize || winSize.length < 2) return false

        const ws = NiriService.workspaces[window.workspace_id]
        let output = ws ? NiriService.outputs[ws.output] : null
        // Niri can deliver WindowLayoutsChanged before the matching workspace
        // snapshot reaches the service. On a single-output session the target
        // is unambiguous, so do not miss that fullscreen transition.
        if (!output) {
            const availableOutputs = Object.values(NiriService.outputs ?? {})
            if (availableOutputs.length === 1) output = availableOutputs[0]
        }
        if (!output?.logical) return false

        const tolerance = 2
        return Math.abs(winSize[0] - output.logical.width) <= tolerance
            && Math.abs(winSize[1] - output.logical.height) <= tolerance
    }
    
    // True when a fullscreen window covers the given output (empty name = any
    // output). Callers gating a per-monitor surface MUST pass their output
    // name: a game on one monitor must not unmap the wallpaper on the other.
    // Goes through isWindowFullscreen because reading `window.is_fullscreen`
    // directly never fires on current niri (see above) — it silently reports
    // "no fullscreen" forever.
    function hasFullscreenOnOutput(outputName: string): bool {
        if (CompositorService.isJay) return CompositorService.jayTreeReady && CompositorService.jayWindows.some(w => w.visible && w.fullscreen && (!outputName || w.output === outputName))
        if (!CompositorService.isNiri || !NiriService.modelReady) return false
        const windows = NiriService.liveWindows
        if (!Array.isArray(windows)) return false

        for (let i = 0; i < windows.length; i++) {
            const w = windows[i]
            const ws = NiriService.workspaces?.[w.workspace_id]
            if (!(ws?.is_active ?? false)) continue
            if (outputName.length > 0 && ws.output !== outputName) continue
            // Prefer the workspace-local active tile. Fall back to global focus
            // only while NiriService has not received an active-window event
            // for this workspace yet.
            const activeWindowId = ws.active_window_id
            if (activeWindowId !== undefined && activeWindowId !== null) {
                if (activeWindowId !== w.id) continue
            } else if (!w.is_focused) {
                continue
            }
            if (isWindowFullscreen(w)) return true
        }
        return false
    }

    // Check if ANY window across all workspaces is fullscreen
    function checkAnyFullscreenWindow(): bool {
        if (CompositorService.isJay) return CompositorService.jayTreeReady && CompositorService.jayWindows.some(w => w.visible && w.fullscreen)
        if (!CompositorService.isNiri || !NiriService.modelReady) return false
        const windows = NiriService.liveWindows
        if (!windows || !Array.isArray(windows)) return false
        
        for (let i = 0; i < windows.length; i++) {
            if (isWindowFullscreen(windows[i])) return true
        }
        return false
    }

    // State persistence - read
    FileView {
        id: stateReader
        path: root._stateFile
        // No file yet is the usual case, handled in onLoadFailed.
        printErrors: false

        onLoaded: {
            const content = stateReader.text()
            root._manualActive = (content.trim() === "1")
            root._initialized = true
            root._log("[GameMode] Initialized, manual:", root._manualActive)
        }

        onLoadFailed: (error) => {
            // File doesn't exist yet, that's fine
            root._manualActive = false
            root._initialized = true
            root._log("[GameMode] Initialized (no saved state)")
        }
    }

    // State persistence - write via process
    Process {
        id: saveProcess
        command: [
            "bash",
            "-c",
            "mkdir -p ~/.local/state/quickshell/user\n" +
            "echo " + (root._manualActive ? "1" : "0") + " > " + root._stateFile
        ]
        onExited: root._log("[GameMode] State saved:", root._manualActive)
    }

    // Initial setup
    Component.onCompleted: {
        root._log("[GameMode] Service starting...")
        Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/quickshell/user"])
        initTimer.restart()
    }

    Timer {
        id: initTimer
        interval: 200
        onTriggered: {
            root._loadState()
            if (CompositorService.niriNative)
                niriAnimDebounce.restart()
        }
    }

    readonly property string niriConfigPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/niri/config.kdl"
    readonly property string niriAnimationsPath: niriConfigPath.slice(0, -"config.kdl".length) + "config.d/60-animations.kdl"

    function syncNiriAnimations(file: FileView): void {
        const before = file.text()
        let after = before.replace(/^[ \t]+off; \/\/ inir:game-mode\r?\n/m, "")
        if (active && controlNiriAnimations) {
            const block = /^(animations[ \t]*\{[ \t]*\r?\n(?:[ \t]*(?:\/\/[^\r\n]*)?\r?\n)*?)([ \t]+)(\/\/[ \t]*off[ \t]*)(\r?\n)([\s\S]*?)(?=^\})/m
            after = after.replace(block, (body, start, indent, placeholder, newline, rest) => {
                const userOff = rest.split("\n").some(line => line.startsWith(indent)
                    && /^off[ \t]*(?:;|\/\/|\r?$)/.test(line.slice(indent.length)))
                return userOff ? body : `${start}${indent}off; // inir:game-mode${newline}${indent}${placeholder}${newline}${rest}`
            })
        }
        if (after === before) return
        root.suppressNiriToast = true
        suppressClearTimer.restart()
        file.setText(after)
    }

    FileView {
        id: niriAnimationFile
        printErrors: false
        atomicWrites: true
        blockWrites: true
        watchChanges: root.active && root.controlNiriAnimations
        onFileChanged: reload()
        onLoaded: root.syncNiriAnimations(niriAnimationFile)
        onSaveFailed: error => console.warn("[GameMode] Could not update Niri animations:", error)
    }

    Process {
        id: niriAnimationPathProbe
        command: ["realpath", "-e", "--", root.niriAnimationsPath, root.niriConfigPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.split("\n", 1)[0]
                if (!path) return
                if (niriAnimationFile.path === path) niriAnimationFile.reload()
                else niriAnimationFile.path = path
            }
        }
    }

    Timer {
        id: suppressClearTimer
        interval: 2000
        onTriggered: {
            root._log("[GameMode] Clearing suppressNiriToast")
            root.suppressNiriToast = false
        }
    }

    Timer {
        id: niriAnimDebounce
        interval: 500
        onTriggered: if (CompositorService.niriNative) niriAnimationPathProbe.running = true
    }

    onActiveChanged: {
        root._log("[GameMode] Active:", active, "(manual:", _manualActive, "auto:", _reactiveAutoActive, ")")
        if (CompositorService.niriNative && controlNiriAnimations)
            niriAnimDebounce.restart()
        if (root.discoverOverlayInstalled)
            discoverOverlayDebounce.restart()
    }
}
