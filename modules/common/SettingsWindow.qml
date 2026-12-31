import QtQuick
import QtQuick.Controls
import Quickshell
import qs
import qs.services
import qs.modules.common.functions

// Settings as a window: what every family's window does (its plugin.json part `settingsWindow`), the look and the pages
// being the family's. The shell keeps it while `GlobalStates.settingsWindowOpen`; settings.qml when no shell runs.
ApplicationWindow {
    id: root

    // A page asked for, by its name or its number (-1: the one shown), and a part of it. Taken once.
    signal asked(var page, string section)
    // The window is going: what the family remembers for the next opening.
    signal leaving()

    function toOverlay(page: int): void {
        ShellExec.ipc("settings", "openOverlayAt", [String(page)])
        root.close()
    }
    function _take(): void {
        if (!GlobalStates.settingsWindowOpen) return
        const key = GlobalStates.settingsOverlayRequestedKey
        const page = GlobalStates.settingsOverlayRequestedPage
        const section = GlobalStates.settingsOverlayRequestedSection
        if (key.length === 0 && page < 0 && section.length === 0) return
        GlobalStates.settingsOverlayRequestedKey = ""
        GlobalStates.settingsOverlayRequestedPage = -1
        GlobalStates.settingsOverlayRequestedSection = ""
        root.asked(key.length > 0 ? key : page, section)
    }
    function _raise(): void {
        if (root.placed) {
            if (MinimizedWindows.isMinimized(root.placed.id)) MinimizedWindows.restore(root.placed.id)
            NiriService.focusWindow(root.placed.id)
        } else {
            root.raise()
            root.requestActivate()
        }
    }

    visible: true
    onClosing: {
        root.leaving()
        GlobalStates.settingsWindowOpen = false
    }
    Component.onCompleted: Qt.callLater(root._take)
    Component.onDestruction: GlobalStates.settingsWindowBehind = false

    // The compositor's window for it. Opened over IPC it carries no activation token, so it is focused once it maps.
    readonly property var placed: (NiriService.windows ?? []).find(w => w.pid === Quickshell.processId && w.title === root.title) ?? null
    property bool _met: false
    onPlacedChanged: if (root.placed && !root._met) {
        root._met = true
        NiriService.focusWindow(root.placed.id)
    }
    Binding { target: GlobalStates; property: "settingsWindowBehind"; value: root.placed !== null && !root.placed.is_focused }
    Connections {
        target: GlobalStates
        function onSettingsRaiseRequestChanged(): void { root._raise() }
        function onSettingsOverlayRequestedKeyChanged(): void { Qt.callLater(root._take) }
        function onSettingsOverlayRequestedPageChanged(): void { Qt.callLater(root._take) }
    }
    Connections {
        target: Hub
        ignoreUnknownSignals: true
        function onNavigationRequested(): void { root.asked("hub", "") }
    }
}
