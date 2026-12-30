pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root
    readonly property string firstRunFilePath: Directories.stateUserPath + "/first_run.txt"
    property bool _pendingFirstRun: false

    function load(): void {
        if (!checkFirstRunProc.running && !root._pendingFirstRun)
            checkFirstRunProc.running = true
    }

    Process {
        id: checkFirstRunProc
        command: ["test", "-f", root.firstRunFilePath]
        onExited: code => { root._pendingFirstRun = code === 1 }
    }

    // Setup may already have installed a picture and generated its palette. Only
    // a blank profile needs a fallback, before the wizard reads the desktop.
    readonly property bool _needsSetup: root._pendingFirstRun && Config.ready
        && !Config.options.welcomeWizard.completed && !Config.options.welcomeWizard.skipped
    on_NeedsSetupChanged: {
        if (!root._needsSetup) return
        prepareState.running = true
        if (!Config.options.background.wallpaperPath && !Config.options.background.wallpapersByMonitor.length
                && !WebWallpaper.requested && !Wallpapers.effectiveWallpaperPath)
            Wallpapers.apply(Wallpapers.factoryPicture)
    }
    // A new desktop starts with Super as its launcher key, where niri can tell a tap from a shortcut.
    readonly property bool _tapDue: root._needsSetup && CompositorConfig.has("input", "super-tap")
    on_TapDueChanged: if (root._tapDue) CompositorConfig.set({ comp: "input", key: "super-tap" }, true)
    Process {
        id: prepareState
        command: ["mkdir", "-p", Directories.stateUserPath]
        onExited: code => {
            if (code !== 0) console.warn("[Welcome] Cannot create the first-run directory")
        }
    }

    // Never compete with the greeting for the exclusive keyboard. The shell's
    // desktopReady also covers a disabled greeting and slow panel creation.
    readonly property bool _canOpen: root._needsSetup && GlobalStates.desktopReady
        && !GlobalStates.bootGreetingOpen && !GlobalStates.screenLocked
    on_CanOpenChanged: if (root._canOpen) Qt.callLater(root._launch)
    function _launch(): void {
        // Defer clearing the pending flag until the ready binding has settled.
        if (!root._canOpen) return
        root._pendingFirstRun = false
        ShellExec.inir(["welcome"])
    }

    // Keep the legacy marker, but a failed launch must not consume first run.
    function disableNextTime(): void {
        Quickshell.execDetached(["touch", root.firstRunFilePath])
    }
}
