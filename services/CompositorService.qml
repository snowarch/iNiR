pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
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
    property var jayWindows: []
    property bool jayTreeReady: false
    // ext-workspace-v1 is optional; keep the geometry tree and older runtimes working.
    readonly property var jayWorkspaceManager: root.isJay && SystemInfo.runtimeHas(["workspace-manager"])
        && typeof WorkspaceManager !== "undefined" ? WorkspaceManager : null
    readonly property bool jayWorkspaceReady: !!root.jayWorkspaceManager?.available && !!root.jayWorkspaceManager?.snapshot
    readonly property var jayWorkspaceSnapshot: root.jayWorkspaceReady ? JSON.parse(root.jayWorkspaceManager.snapshot) : ({})
    readonly property var jayWorkspaces: root.jayWorkspaceSnapshot.workspaces ?? []
    readonly property var jayWorkspaceGroups: root.jayWorkspaceSnapshot.groups ?? []

    function createJayWorkspace(outputName: string, name: string): bool {
        if (!root.jayWorkspaceReady || !outputName || !name.trim()) return false
        const matches = root.jayWorkspaceGroups.filter(g => g.canCreate && g.outputs.includes(outputName))
        return matches.length === 1 && root.jayWorkspaceManager.create(matches[0].key, name)
    }

    function jayActiveWorkspaceOnOutput(outputName: string): var {
        if (!root.jayWorkspaceReady || !outputName) return null
        const matches = root.jayWorkspaces.filter(w => w.active && !w.hidden && w.outputs.includes(outputName))
        return matches.length === 1 ? matches[0] : null
    }

    function jayWorkspacesOnOutput(outputName: string): var {
        if (!root.jayWorkspaceReady || !outputName) return []
        return root.jayWorkspaces.filter(w => !w.hidden && w.outputs.includes(outputName))
            .map((w, index) => ({
                id: w.key, idx: index + 1, name: w.name, output: outputName,
                is_active: w.active, is_urgent: w.urgent, canActivate: w.canActivate
            }))
    }

    function jayWorkspaceWindows(outputName: string, key: int): var {
        if (!root.jayTreeReady) return null
        const list = root.jayWorkspacesOnOutput(outputName)
        const workspace = list.find(w => w.id === key)
        if (!workspace?.name || list.filter(w => w.name === workspace.name).length !== 1) return null
        return root.jayWindows.filter(w => w.output === outputName && w.workspace === workspace.name)
    }

    function activateJayWorkspaceOnOutput(outputName: string, key: int): bool {
        return root.jayWorkspacesOnOutput(outputName).some(w => w.id === key && w.canActivate)
            && root.activateJayWorkspace(key)
    }

    function stepJayWorkspace(outputName: string, by: int, wrap: bool): bool {
        const list = root.jayWorkspacesOnOutput(outputName)
        const active = root.jayActiveWorkspaceOnOutput(outputName)
        const index = list.findIndex(w => w.id === active?.key)
        if (index < 0 || Math.abs(by) !== 1 || list.length < 2) return false
        const next = list[wrap ? (index + by + list.length) % list.length : index + by]
        return !!next && root.activateJayWorkspaceOnOutput(outputName, next.id)
    }

    function activateJayWorkspace(key: int): bool {
        if (!root.jayWorkspaceReady) return false
        const workspace = root.jayWorkspaces.find(w => w.key === key)
        return !!workspace && !workspace.hidden && workspace.canActivate && root.jayWorkspaceManager.activate(key)
    }
    readonly property bool fullscreenStateSupported: (isNiri && NiriService.modelReady) || (isJay && jayTreeReady)
    readonly property var jayActiveWindow: root.jayWindowForToplevel(ToplevelManager.activeToplevel)
    readonly property string jayFocusedOutput: {
        if (!root.isJay) return ""
        if (root.jayActiveWindow?.output) return root.jayActiveWindow.output
        const screens = ToplevelManager.activeToplevel?.screens ?? []
        return screens.length === 1 ? String(screens[0]?.name ?? "") : ""
    }

    function jayToplevelOnOutput(toplevel: var, output: string): bool {
        if (!root.isJay || !root.jayTreeReady || !output) return false
        return root.jayWindowForToplevel(toplevel)?.output === output
    }
    property bool jayRefreshPending: false
    property var jayGeometryConsumers: ({})

    function setJayGeometryConsumer(name: string, active: bool): void {
        if (Boolean(root.jayGeometryConsumers[name]) === active) return
        const next = Object.assign({}, root.jayGeometryConsumers)
        if (active) next[name] = true
        else delete next[name]
        root.jayGeometryConsumers = next
        if (active) root.refreshJayTree()
    }

    function jayWindowSnapshot(tree: var): var {
        if (tree?.type !== "display") throw new Error("Invalid Jay tree")
        const windows = []
        function visit(node, output, workArea) {
            const name = node.type === "output" ? String(node.output ?? "") : output
            const area = node.type === "workspace" ? node.position : workArea
            if ((node.type === "xdg-toplevel" || node.type === "x-window") && node.toplevel_id && name) {
                windows.push({ id: String(node.toplevel_id), output: name, workspace: String(node.workspace ?? ""),
                    title: String(node.title ?? ""), app_id: String(node.app_id ?? node.x_class ?? node.x_instance ?? ""),
                    xClass: String(node.x_class ?? ""), xInstance: String(node.x_instance ?? ""), xwayland: node.type === "x-window",
                    pid: Number(node.client?.pid ?? 0), visible: node.visible === true, fullscreen: node.fullscreen === true,
                    workArea: area ?? null, x: Number(node.position?.x1 ?? 0), y: Number(node.position?.y1 ?? 0),
                    width: Number(node.position?.width ?? 0), height: Number(node.position?.height ?? 0) })
            }
            for (const child of node.children ?? []) visit(child, name, area)
        }
        visit(tree, "", null)
        return windows
    }

    function jayWindowForToplevel(toplevel: var): var {
        if (!root.isJay || !root.jayTreeReady || !toplevel) return null
        const app = String(toplevel.appId ?? "").toLowerCase()
        const title = String(toplevel.title ?? "")
        const screens = (toplevel.screens ?? []).map(screen => screen.name)
        const matches = root.jayWindows.filter(w => w.visible && w.title === title
            && app.length > 0 && [w.app_id, w.xClass, w.xInstance].some(id => id.toLowerCase() === app)
            && (screens.length === 0 || screens.includes(w.output)))
        return matches.length === 1 ? matches[0] : null
    }

    // wlr-foreign-toplevel handles and Jay's ext-foreign-toplevel IDs are
    // separate protocols. Only match a uniquely identified visible window;
    // never guess among same-app/title twins (including hidden ones).
    function jayCaptureId(toplevel: var): string {
        if (!root.isJay || !root.jayTreeReady || !toplevel) return ""
        const app = String(toplevel.appId ?? "").toLowerCase()
        const title = String(toplevel.title ?? "")
        if (!app) return ""
        const matches = root.jayWindows.filter(w => w.title === title
            && [w.app_id, w.xClass, w.xInstance].some(id => id.toLowerCase() === app))
        if (matches.length !== 1 || !matches[0].visible) return ""
        const screens = (toplevel.screens ?? []).map(screen => screen.name)
        return screens.length === 0 || screens.includes(matches[0].output) ? matches[0].id : ""
    }

    // Reverse mapping for task view actions. Do not confuse the two protocols'
    // identifiers or guess between windows with identical app/title metadata.
    function jayToplevelForWindow(id: string): var {
        if (!root.isJay || !root.jayTreeReady || !id) return null
        const window = root.jayWindows.find(w => w.id === id)
        if (!window) return null
        const handles = Array.from(ToplevelManager.toplevels.values ?? []).filter(t => {
            const app = String(t.appId ?? "").toLowerCase()
            if (!app || String(t.title ?? "") !== window.title) return false
            const matches = root.jayWindows.filter(w => w.title === window.title
                && [w.app_id, w.xClass, w.xInstance].some(a => a.toLowerCase() === app))
            const screens = (t.screens ?? []).map(screen => screen.name)
            return matches.length === 1 && matches[0].id === id
                && (!screens.length || screens.includes(window.output))
        })
        return handles.length === 1 ? handles[0] : null
    }

    function taskViewWindowAction(id: var, close: bool): bool {
        if (!root.isJay) {
            if (!NiriService.windows.some(w => w.id === id)) return false
            return close ? NiriService.closeWindow(id) : NiriService.focusWindow(id)
        }
        const toplevel = root.jayToplevelForWindow(String(id))
        if (!toplevel) return false
        if (close) toplevel.close()
        else toplevel.activate()
        return true
    }

    function hasWindowsOnOutput(outputName: string): bool {
        if (root.isNiri) return NiriService.hasWindowsOnActiveWorkspace(outputName)
        return root.isJay && root.jayTreeReady && root.jayWindows.some(w => w.visible && (!outputName || w.output === outputName))
    }

    function workspaceEmptyOnOutput(outputName: string): bool {
        if (root.isJay) return root.jayTreeReady && Quickshell.screens.some(screen => screen.name === outputName) && !root.hasWindowsOnOutput(outputName)
        if (!root.isNiri || !NiriService.modelReady) return false
        const active = (NiriService.allWorkspaces ?? []).find(ws => ws.output === outputName && ws.is_active)
        return active !== undefined && !(NiriService.windows ?? []).some(w => w.workspace_id === active.id)
    }

    function activeWorkspaceCovers(outputName: string): bool {
        if (root.isNiri) return NiriService.activeWorkspaceCovers(outputName)
        if (!root.isJay || !root.jayTreeReady) return false
        const windows = root.jayWindows.filter(w => w.output === outputName && w.visible)
        if (windows.some(w => w.fullscreen)) return true
        const bounds = windows.find(w => w.workArea?.width > 0 && w.workArea?.height > 0)?.workArea
        if (!bounds) return false
        const rects = windows.map(w => {
            const x = Math.max(w.x, bounds.x1), y = Math.max(w.y, bounds.y1)
            return { x: x, y: y, width: Math.min(w.x + w.width, bounds.x2) - x, height: Math.min(w.y + w.height, bounds.y2) - y }
        }).filter(w => w.width > 0 && w.height > 0)
        const edges = [...new Set(rects.reduce((all, w) => all.concat([w.x, w.x + w.width]), []))].sort((a, b) => a - b)
        let area = 0
        for (let i = 1; i < edges.length; i++) {
            const left = edges[i - 1], right = edges[i]
            const spans = rects.filter(w => w.x < right && w.x + w.width > left).map(w => [w.y, w.y + w.height]).sort((a, b) => a[0] - b[0])
            let end = -Infinity, height = 0
            for (const span of spans) {
                height += Math.max(0, span[1] - Math.max(span[0], end))
                end = Math.max(end, span[1])
            }
            area += (right - left) * height
        }
        return area >= bounds.width * bounds.height * 0.85
    }

    function activeWindowOnOutput(outputName: string): var {
        if (root.isJay) {
            const active = root.jayActiveWindow
            if (active && active.output === outputName) return active
            const fullscreen = root.jayWindows.filter(w => w.visible && w.fullscreen && w.output === outputName)
            return fullscreen.length === 1 ? fullscreen[0] : null
        }
        if (!root.isNiri || !NiriService.modelReady) return null
        const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === outputName && w.is_active)
        return ws ? (NiriService.windows ?? []).find(w => w.workspace_id === ws.id && w.id === ws.active_window_id) ?? null : null
    }

    function refreshJayTree(): void {
        if (!root.isJay) return
        // Collapse the protocol burst into one read this event loop. A workspace
        // switch or new window must not queue behind a changing media title.
        Qt.callLater(root.readJayTree)
    }

    function readJayTree(): void {
        if (!root.isJay) return
        jayRefresh.stop()
        if (jayTreeReader.running) root.jayRefreshPending = true
        else jayTreeReader.running = true
    }

    onIsJayChanged: {
        if (root.isJay) root.refreshJayTree()
        else { jayRefresh.stop(); root.jayRefreshPending = false; jayTreeReader.running = false; root.jayTreeReady = false; root.jayWindows = [] }
    }

    Timer {
        id: jayRefresh
        interval: 80
        onTriggered: root.refreshJayTree()
    }

    Timer {
        interval: 1500
        repeat: true
        running: root.isJay && ((Quickshell.screens.length > 1 && root.jayWindows.some(w => w.fullscreen))
            || (root.jayGeometryConsumers.performance && root.jayWindows.some(w => w.visible))
            || (Object.keys(root.jayGeometryConsumers).length > 0 && root.jayWindows.some(w => w.visible && !w.fullscreen)))
        onTriggered: root.refreshJayTree()
    }

    Process {
        id: jayTreeReader
        command: ["jay", "--json", "tree", "query", "-r", "--all-clients", "root"]
        stdout: StdioCollector { id: jayTreeOutput }
        onExited: code => {
            if (!root.isJay) return
            try {
                if (code !== 0) throw new Error("Jay tree query failed")
                const next = root.jayWindowSnapshot(JSON.parse(jayTreeOutput.text))
                if (JSON.stringify(next) !== JSON.stringify(root.jayWindows)) root.jayWindows = next
                root.jayTreeReady = true
            } catch (e) { root.jayTreeReady = false; root.jayWindows = [] }
            if (root.jayRefreshPending) { root.jayRefreshPending = false; root.refreshJayTree() }
        }
    }

    Connections {
        target: ToplevelManager
        enabled: root.isJay
        function onActiveToplevelChanged() { root.refreshJayTree() }
    }
    Connections {
        target: ToplevelManager.toplevels
        enabled: root.isJay
        function onValuesChanged() { root.refreshJayTree() }
    }
    Connections {
        target: Quickshell
        enabled: root.isJay
        function onScreensChanged() {
            root.jayWorkspaceManager?.refresh()
            root.refreshJayTree()
        }
    }
    Connections {
        target: root.jayWorkspaceManager
        function onSnapshotChanged() { root.refreshJayTree() }
    }
    Instantiator {
        model: root.isJay ? ToplevelManager.toplevels.values : []
        delegate: Connections {
            required property var modelData
            target: modelData
            function onFullscreenChanged() { root.refreshJayTree() }
            function onScreensChanged() { root.refreshJayTree() }
            function onTitleChanged() { if (!jayRefresh.running) jayRefresh.start() }
            function onAppIdChanged() { root.refreshJayTree() }
            function onMinimizedChanged() { root.refreshJayTree() }
        }
    }
    // Niri itself runs: its binary, `niri msg` and its KDL config are there. Gate those on this, never on isNiri.
    readonly property bool niriNative: compositor === "niri"
    // ext-background-effect-v1 blur regions: Niri 26.04, Rin and Hyprland take them; Umbriel blurs by its layer rules.
    readonly property bool blurRegions: niriNative || isRin || isHyprland
    // Live window pictures (qs-rs). A runtime with toplevel-image-copy asks the compositor (its image-copy globals, or
    // niri's ScreenCast); an older one streams niri windows only. Umbriel, Rin and Hyprland use foreign-toplevel ids
    // (NiriService.umbrielWindowKey), which only the newer runtime takes.
    readonly property bool toplevelIds: isUmbriel || isRin || isHyprland
    // Jay supports exact visible-window capture, but not the Niri-shaped
    // workspace/action model needed by overview and live pins.
    readonly property bool jayWindowCapture: isJay && SystemInfo.runtimeHas(["toplevel-image-copy"]) && ToplevelManager.canCaptureWindows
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
        // Jay already supplies the order. Publish it with the same event so the
        // dock and switcher see additions as promptly as removals.
        if (root.isJay) {
            root.sortedToplevels = root.computeSortedToplevels()
            return
        }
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
            if (root.isJay) {
                root.scheduleSort()
                return
            }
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
        const named = ["niri", "umbriel", "rin", "hyprland"].some(name => root._desktopIs(name))
        const rin = root.rinSocket.length > 0 && (!named || root._desktopIs("rin"))
        const umbriel = root.umbrielSocket.length > 0 && (!named || root._desktopIs("umbriel"))
        const niri = !!niriSocket && niriSocket.length > 0 && (!named || root._desktopIs("niri"))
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

        if (root.hyprlandSocketDir.length > 0 && (!named || root._desktopIs("hyprland")) && (!niri || !root._desktopIs("niri"))) {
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
