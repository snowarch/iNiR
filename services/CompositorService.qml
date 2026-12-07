pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Singleton {
    id: root

    // Which compositor the session runs: "niri", "umbriel", "rin", "hyprland" or "" (none iNiR drives).
    property string compositor: ""
    property bool isHyprland: false
    // The window, workspace and output model every surface reads (NiriService) is live: Niri itself, Umbriel, Rin or
    // Hyprland, whose IPC NiriService speaks too (services/UmbrielModel.js, services/HyprlandModel.js give Niri's shapes).
    property bool isNiri: false
    property bool isUmbriel: false
    property bool isRin: false
    readonly property bool isJay: compositor === "jay"
    // Niri itself runs: its binary, `niri msg` and its KDL config are there. Gate those on this, never on isNiri.
    readonly property bool niriNative: compositor === "niri"
    // ext-background-effect-v1 blur regions: Niri 26.04, Rin and Hyprland take them; Umbriel blurs by its layer rules.
    readonly property bool blurRegions: niriNative || isRin || isHyprland
    // Live window pictures (qs-rs). A runtime with toplevel-image-copy asks the compositor (its image-copy globals, or
    // niri's ScreenCast); an older one streams niri windows only. Umbriel, Rin and Hyprland use foreign-toplevel ids
    // (NiriService.umbrielWindowKey), which only the newer runtime takes.
    readonly property bool toplevelIds: isUmbriel || isRin || isHyprland
    readonly property bool windowCapture: SystemInfo.runtimeHas(["toplevel-image-copy"])
        ? (niriNative || toplevelIds) && ToplevelManager.canCaptureWindows
        : niriNative && SystemInfo.runtimeHas(["niri-window-capture"])
    // Rin draws windows into the shell's own surfaces (rin-window-view-v1, qs-rs WindowView): live, with no copy.
    readonly property bool windowViews: isRin && SystemInfo.runtimeHas(["rin-window-view"]) && ToplevelManager.canViewWindows
    // A captured window off screen keeps drawing: Umbriel and Rin send it frames while captured.
    readonly property bool capturedWindowsDraw: isUmbriel || isRin

    readonly property string hyprlandSignature: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    readonly property string hyprlandSocketDir: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR")
        return hyprlandSignature && runtime ? `${runtime}/hypr/${hyprlandSignature}` : ""
    }
    readonly property string niriSocket: Quickshell.env("NIRI_SOCKET")
    // Umbriel exports it to everything it starts; its documented fallback covers a shell started some other way.
    readonly property string umbrielSocket: {
        const set = Quickshell.env("UMBRIEL_SOCKET")
        if (set && set.length > 0) return set
        const runtime = Quickshell.env("XDG_RUNTIME_DIR"), display = Quickshell.env("WAYLAND_DISPLAY")
        return root._desktopIs("umbriel") && runtime && display ? `${runtime}/umbriel-${display}.sock` : ""
    }
    readonly property string rinSocket: {
        const set = Quickshell.env("RIN_SOCKET")
        if (set && set.length > 0) return set
        const runtime = Quickshell.env("XDG_RUNTIME_DIR"), display = Quickshell.env("WAYLAND_DISPLAY")
        return root._desktopIs("rin") && runtime && display ? `${runtime}/rin-${display}.sock` : ""
    }

    function _desktopIs(name: string): bool {
        return String(Quickshell.env("XDG_CURRENT_DESKTOP") ?? "").toLowerCase().split(":").includes(name)
    }

    property var sortedToplevels: []

    property var _sortingConsumers: ({})
    property int _sortingConsumersCount: 0
    // Who holds it, not how many: across a reload the old holder's release reached the new instance and dropped the
    // new holder's claim (ResourceUsage froze every reading that way).
    property var _sortingHolders: []
    property int _anonymousSortingHolders: 0
    readonly property int _sortingLeaseCount: root._sortingHolders.length + root._anonymousSortingHolders
    readonly property bool sortingActive:
        root._sortingConsumersCount + root._sortingLeaseCount > 0

    property bool _sortScheduled: false

    Timer {
        id: sortTimer
        interval: 100 // Limit updates to 10 FPS to prevent lag spikes
        repeat: false
        onTriggered: {
            _sortScheduled = false
            sortedToplevels = computeSortedToplevels()
        }
    }

    function scheduleSort() {
        if (!root.sortingActive) return
        if (_sortScheduled) return
        _sortScheduled = true
        sortTimer.restart()
    }

    function setSortingConsumer(name: string, active: bool): void {
        if (!name || name.length === 0)
            return;
        const prev = !!root._sortingConsumers[name]
        if (prev === active)
            return;
        const wasActive = root.sortingActive
        root._sortingConsumers[name] = active

        let count = 0
        for (const k in root._sortingConsumers) {
            if (root._sortingConsumers[k]) count++
        }
        root._sortingConsumersCount = count
        root._handleSortingDemandChanged(wasActive)
    }

    function acquireSortingConsumer(holder: var): void {
        const wasActive = root.sortingActive
        if (!holder) root._anonymousSortingHolders++
        else if (!root._sortingHolders.includes(holder)) root._sortingHolders = root._sortingHolders.concat([holder])
        root._handleSortingDemandChanged(wasActive)
    }

    function releaseSortingConsumer(holder: var): void {
        const wasActive = root.sortingActive
        if (!holder) root._anonymousSortingHolders = Math.max(0, root._anonymousSortingHolders - 1)
        else root._sortingHolders = root._sortingHolders.filter(other => other !== holder)
        root._handleSortingDemandChanged(wasActive)
    }

    function _handleSortingDemandChanged(wasActive: bool): void {
        if (!wasActive && root.sortingActive) {
            root.scheduleSort()
        } else if (wasActive && !root.sortingActive) {
            sortTimer.stop()
            root._sortScheduled = false
            root.sortedToplevels = []
        }
    }

    Connections {
        target: ToplevelManager.toplevels
        enabled: root.sortingActive
        // Only the reordering waits for the timer: a window that closed leaves the list at once, since anything built
        // from the list in those 100 ms (a dock icon) kept a toplevel that was already gone.
        // Niri's list holds enriched copies: each is matched by the handle it came from, or every window that
        // opened emptied the list for those 100 ms and the dock dropped every open app and grew them back.
        function onValuesChanged() {
            const live = Array.from(ToplevelManager.toplevels.values ?? [])
            const alive = toplevel => live.includes(toplevel?._sourceToplevel ?? toplevel)
            if (root.sortedToplevels.some(toplevel => !alive(toplevel)))
                root.sortedToplevels = root.sortedToplevels.filter(alive)
            root.scheduleSort()
        }
    }
    Connections {
        target: NiriService
        enabled: root.isNiri && root.sortingActive
        function onWindowOrderChanged() { root.scheduleSort() }
        function onActiveWindowChanged() { root.scheduleSort() }
    }
    Component.onCompleted: {
        detectCompositor()
    }

    function computeSortedToplevels() {
        if (!ToplevelManager.toplevels || !ToplevelManager.toplevels.values)
            return []

        if (isNiri)
            return NiriService.sortToplevels(ToplevelManager.toplevels.values)

        return Array.from(ToplevelManager.toplevels.values)
    }

    function filterCurrentWorkspace(toplevels, screen) {
        if (isNiri)
            return NiriService.filterCurrentWorkspace(toplevels, screen)
        return toplevels
    }

    function detectCompositor() {
        // A compositor started inside another inherits the outer one's socket too: the desktop it names wins.
        if (root._desktopIs("jay")) {
            compositor = "jay"
            isRin = false
            isUmbriel = false
            isNiri = false
            isHyprland = false
            return
        }
        const rin = root.rinSocket.length > 0
        const umbriel = root.umbrielSocket.length > 0
        const niri = !!niriSocket && niriSocket.length > 0
        if (rin && (!niri || !root._desktopIs("niri")) && (!umbriel || !root._desktopIs("umbriel"))) {
            compositor = "rin"
            isRin = true
            isUmbriel = false
            isNiri = true
            isHyprland = false
            console.info("CompositorService: Detected Rin with socket:", root.rinSocket)
            return
        }

        if (umbriel && (!niri || !root._desktopIs("niri"))) {
            compositor = "umbriel"
            isRin = false
            isUmbriel = true
            isNiri = true
            isHyprland = false
            console.info("CompositorService: Detected Umbriel with socket:", root.umbrielSocket)
            return
        }

        if (root.hyprlandSocketDir.length > 0 && (!niri || !root._desktopIs("niri"))) {
            compositor = "hyprland"
            isRin = false
            isUmbriel = false
            isHyprland = true
            isNiri = true
            console.info("CompositorService: Detected Hyprland with sockets in:", root.hyprlandSocketDir)
            return
        }

        if (niri) {
            compositor = "niri"
            isRin = false
            isUmbriel = false
            isNiri = true
            isHyprland = false
            console.info("CompositorService: Detected Niri with socket:", niriSocket)
            return
        }

        compositor = ""
        isRin = false
        isUmbriel = false
        isHyprland = false
        isNiri = false
    }

    function powerOffMonitors() {
        if (isNiri)
            return NiriService.powerOffMonitors()
        console.warn("CompositorService: Cannot power off monitors, unknown compositor")
    }

    function powerOnMonitors() {
        if (isNiri)
            return NiriService.powerOnMonitors()
        console.warn("CompositorService: Cannot power on monitors, unknown compositor")
    }
}
