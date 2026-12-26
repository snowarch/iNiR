pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.services.deferred
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Stable Alt+Tab IPC router plus lightweight no-visual controller. Visual ii
// commands are delivered internally to AltSwitcher.qml; visual Waffle commands
// stay family-local. No-UI modes preserve MRU cycling without constructing the
// full switcher windows, preview delegates, shaders or icon cache.
Scope {
    id: root

    property bool quickSwitchDone: false
    property var snapshot: []
    property int currentIndex: 0
    // Foreign-toplevel object identity, never an app/title pair: duplicate
    // titles and windows on inactive workspaces remain distinct.
    property var jayRecent: []
    property var jaySnapshot: []
    property var jaySelected: null

    Connections {
        target: ToplevelManager
        enabled: CompositorService.isJay
        function onActiveToplevelChanged() { root.rememberJayFocus() }
    }
    Connections {
        target: ToplevelManager.toplevels
        enabled: CompositorService.isJay
        function onValuesChanged() {
            const live = ToplevelManager.toplevels.values
            root.jayRecent = root.jayRecent.filter(t => t && live.includes(t))
            root.rememberJayFocus()
        }
    }

    function rememberJayFocus(): void {
        const active = ToplevelManager.activeToplevel
        if (active) root.jayRecent = [active, ...root.jayRecent.filter(t => t && t !== active)]
    }

    function stepJay(direction: int): void {
        const live = Array.from(ToplevelManager.toplevels.values).filter(t => t && typeof t.activate === "function")
        if (live.length === 0) { root.resetSession(); return }
        if (!root.quickSwitchDone) {
            const active = ToplevelManager.activeToplevel
            const recent = root.useMostRecentFirst ? root.jayRecent.filter(t => live.includes(t)) : []
            const ordered = recent.concat(live.filter(t => !recent.includes(t)))
            const ring = active && live.includes(active) ? [active, ...ordered.filter(t => t !== active)] : ordered
            root.jaySnapshot = ring.map(t => ({ handle: t }))
            root.jaySelected = root.jaySnapshot.find(entry => entry.handle === active) ?? null
            root.quickSwitchDone = true
        }
        const before = root.jaySnapshot
        const selected = root.jaySelected
        const available = before.filter(entry => entry.handle && live.includes(entry.handle))
        if (available.length === 0) {
            root.resetSession()
            return
        }
        // Preserve the cycle even if the selected window closes. Search the
        // previous ring for the next surviving handle, rather than renumbering.
        const index = before.indexOf(selected)
        let next = available[direction > 0 ? 0 : available.length - 1]
        if (index >= 0) {
            for (let offset = 1; offset <= before.length; ++offset) {
                const candidate = before[(index + direction * offset + before.length) % before.length]
                if (candidate && available.includes(candidate)) { next = candidate; break }
            }
        }
        root.jaySnapshot = available
        root.jaySelected = next
        next.handle.activate()
        resetTimer.restart()
    }

    readonly property bool waffleFamilyActive:
        (Config.options?.panelFamily ?? "ii") === "waffle"
    readonly property bool iiFamilyActive:
        (Config.options?.panelFamily ?? "ii") === "ii"
    readonly property string iiPreset:
        Config.options?.altSwitcher?.preset ?? "default"
    readonly property bool iiNoVisual:
        (Config.options?.altSwitcher?.noVisualUi ?? false)
        && root.iiPreset !== "skew"
    readonly property bool routeToVisualIi:
        !CompositorService.isJay && root.iiFamilyActive && !root.iiNoVisual
    readonly property var waffleOptions:
        Config.options?.waffles?.altSwitcher ?? ({})
    readonly property string wafflePreset: waffleOptions.preset ?? "thumbnails"
    readonly property bool waffleNoVisual:
        wafflePreset === "none"
        || ((waffleOptions.noVisualUi ?? false) && wafflePreset !== "skew")
    readonly property bool routeToVisualWaffle:
        !CompositorService.isJay && waffleFamilyActive && !waffleNoVisual
    readonly property bool useMostRecentFirst: waffleFamilyActive
        ? (waffleOptions.useMostRecentFirst ?? true)
        : (Config.options?.altSwitcher?.useMostRecentFirst ?? true)

    Timer {
        id: resetTimer
        interval: CompositorService.isJay ? 30000 : 800
        repeat: false
        onTriggered: root.resetSession()
    }

    function resetSession(): void {
        quickSwitchDone = false
        snapshot = []
        currentIndex = 0
        jaySnapshot = []
        jaySelected = null
        GlobalStates.altSwitcherOpen = false
    }

    function forwardToVisualIi(functionName: string): void {
        GlobalStates.altSwitcherCommand(functionName)
    }

    function routeToWaffle(functionName: string): void {
        ShellExec.ipc("waffleAltSwitcher", functionName)
    }

    // A family with a switcher of its own answers first (its `altSwitcher` verbs); it asks for the windows, in this
    // order, when it opens.
    function _family(name: string): bool {
        if (CompositorService.isJay) return false
        const verb = GlobalStates.familyVerb("altSwitcher", name)
        return verb ? verb(() => root.buildSnapshot()) === true : false
    }

    function buildSnapshot(): var {
        const windows = NiriService.windows ?? []
        const workspaces = NiriService.workspaces ?? ({})
        const mruIds = NiriService.mruWindowIds ?? []
        if (windows.length === 0)
            return []

        const items = []
        const itemsById = ({})
        for (let i = 0; i < windows.length; ++i) {
            const window = windows[i]
            const appId = AppSearch.resolveWindowIdentity(window)
            const item = {
                id: window.id,
                appId: appId,
                title: window.title ?? "",
                workspaceId: window.workspace_id,
                workspaceIndex: workspaces[window.workspace_id]?.idx ?? 0
            }
            items.push(item)
            itemsById[item.id] = item
        }

        items.sort((left, right) => {
            if (left.workspaceIndex !== right.workspaceIndex)
                return left.workspaceIndex - right.workspaceIndex
            const leftName = left.appId || left.title
            const rightName = right.appId || right.title
            const nameOrder = leftName.localeCompare(rightName)
            return nameOrder !== 0 ? nameOrder : left.id - right.id
        })

        if (!root.useMostRecentFirst || mruIds.length === 0)
            return items

        const ordered = []
        const used = ({})
        for (let i = 0; i < mruIds.length; ++i) {
            const id = mruIds[i]
            if (itemsById[id] !== undefined) {
                ordered.push(itemsById[id])
                used[id] = true
            }
        }
        for (let i = 0; i < items.length; ++i) {
            const item = items[i]
            if (!used[item.id])
                ordered.push(item)
        }
        return ordered
    }

    function focusCurrent(): void {
        const length = snapshot?.length ?? 0
        if (length === 0)
            return
        const index = Math.max(0, Math.min(length - 1, currentIndex))
        const windowId = snapshot[index]?.id
        if (windowId !== undefined)
            MinimizedWindows.reach(windowId)
    }

    function step(direction: int): void {
        GlobalStates.altSwitcherOpen = false
        if (CompositorService.isJay) { root.stepJay(direction); return }

        if (!quickSwitchDone || (snapshot?.length ?? 0) === 0)
            snapshot = buildSnapshot()

        const length = snapshot?.length ?? 0
        if (length === 0) {
            resetSession()
            return
        }

        if (!quickSwitchDone) {
            quickSwitchDone = true
            currentIndex = length > 1
                ? (direction > 0 ? 1 : length - 1)
                : 0
        } else {
            currentIndex = (currentIndex + direction + length) % length
        }

        focusCurrent()
        resetTimer.restart()
    }

    Component.onCompleted: {
        GlobalStates.altSwitcherOpen = false
        if (CompositorService.isJay) root.rememberJayFocus()
    }
    Connections {
        target: CompositorService
        function onIsJayChanged() {
            root.resetSession()
            root.jayRecent = []
            if (CompositorService.isJay) root.rememberJayFocus()
        }
    }
    onRouteToVisualIiChanged: root.resetSession()
    onRouteToVisualWaffleChanged: root.resetSession()

    /// Alt+Tab window switcher. Works across workspaces, unlike some other implementations we won't name.
    ///
    /// Fresh installs give Alt+Tab to Niri's Recent Windows. `inir altSwitcher opens inir` hands it to iNiR's
    /// switcher with a marked block at the end of `~/.config/niri/config.d/90-user-extra.kdl`; `opens niri` removes
    /// that block. Your own binds are left as they are. The same choice is in Settings, next to the switcher's
    /// options.
    ///
    /// ```kdl
    /// Alt+Tab { spawn "inir" "altSwitcher" "next"; }
    /// Alt+Shift+Tab { spawn "inir" "altSwitcher" "previous"; }
    /// ```
    IpcHandler {
        target: "altSwitcher"

        /// Which switcher Alt+Tab opens: `inir`, `niri` (Niri's own Recent Windows) or `status`. Always `inir` on
        /// Umbriel, which has none of its own.
        function opens(which: string): string {
            // Only Niri has a switcher of its own.
            if (!CompositorService.niriNative)
                return "inir"
            if (which === "inir" || which === "niri") {
                NiriKeybinds.setAltTabSource(which)
                return which
            }
            NiriKeybinds.refreshAltTab()
            return NiriKeybinds.altTabSource || "reading, ask again"
        }

        /// Open switcher
        function open(): void {
            if (root.routeToVisualWaffle) {
                root.routeToWaffle("open")
                return
            }
            if (root.routeToVisualIi) {
                root.forwardToVisualIi("open")
                return
            }
            if (!root._family("open")) root.step(1)
        }

        /// Close switcher
        function close(): void {
            if (root.routeToVisualWaffle) {
                root.routeToWaffle("close")
                return
            }
            if (root.routeToVisualIi) {
                root.forwardToVisualIi("close")
                return
            }
            if (!root._family("close")) root.resetSession()
        }

        /// Toggle switcher
        function toggle(): void {
            if (root.routeToVisualWaffle) {
                root.routeToWaffle("toggle")
                return
            }
            if (root.routeToVisualIi) {
                root.forwardToVisualIi("toggle")
                return
            }
            if (!root._family("toggle")) root.step(1)
        }

        /// Focus next window
        function next(): void {
            if (root.routeToVisualWaffle) {
                root.routeToWaffle("next")
                return
            }
            if (root.routeToVisualIi) {
                root.forwardToVisualIi("next")
                return
            }
            if (!root._family("next")) root.step(1)
        }

        /// Focus previous window
        function previous(): void {
            if (root.routeToVisualWaffle) {
                root.routeToWaffle("previous")
                return
            }
            if (root.routeToVisualIi) {
                root.forwardToVisualIi("previous")
                return
            }
            if (!root._family("previous")) root.step(-1)
        }
    }
}
