pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.modules.common

// Arranging widgets as a place of its own: the desktop recedes into a card between what a family puts above and below
// it, and the windows of that workspace wait on an empty one until Done. A family that wants the card writes each
// output's stage (its own spring and the room its head and shelf take); with nobody writing, the desktop stays full
// size and arranging happens in place, as before.
Singleton {
    id: root

    // output -> { progress, top, bottom }: progress 0 is the desktop, 1 the card; top/bottom are screen px.
    property var stages: ({})
    // Settings › Widgets: off, the desktop stays full size and widgets are arranged in place
    readonly property bool card: Config.options?.background?.widgets?.editCard ?? true
    readonly property real gap: 22

    function progressFor(output: string): real {
        return root.stages[output]?.progress ?? 0
    }

    // Room a family keeps beside the card (an inspector at its side): the card moves over and, when it must, shrinks.
    property var asides: ({})
    function setAside(output: string, left: real, right: real): void {
        const now = root.asides[output]
        if ((now?.left ?? 0) === left && (now?.right ?? 0) === right)
            return
        const next = Object.assign({}, root.asides)
        if (left <= 0 && right <= 0)
            delete next[output]
        else
            next[output] = { left: Math.max(0, left), right: Math.max(0, right) }
        root.asides = next
    }

    function setStage(output: string, progress: real, top: real, bottom: real): void {
        const now = root.stages[output]
        if (now && now.progress === progress && now.top === top && now.bottom === bottom)
            return
        const next = Object.assign({}, root.stages)
        if (progress <= 0)
            delete next[output]
        else
            next[output] = { progress: progress, top: top, bottom: bottom }
        root.stages = next
    }

    // Outputs whose desktop is still making what the card needs after arranging was asked (the family's stage, the
    // stills, its picture; the desktop writes it, never longer than 600 ms). A family starts its zoom once its output
    // is prepared, so the first frame of the motion is drawn with everything in it. A family's own part on that output
    // (its glass) holds it under `<output>/<what>`.
    property var preparing: ({})
    function setPreparing(output: string, on: bool): void {
        if (Boolean(root.preparing[output]) === on)
            return
        const next = Object.assign({}, root.preparing)
        if (on) next[output] = true
        else delete next[output]
        root.preparing = next
    }
    function prepared(output: string): bool {
        for (const key in root.preparing)
            if (key === output || key.startsWith(output + "/")) return false
        return true
    }

    // Where the desktop of a w x h output sits right now: offset and scale about its top-left corner. The card keeps
    // the screen's proportions and is the biggest copy that fits between the reserves.
    function cardFor(output: string, w: real, h: real): var {
        const stage = root.stages[output]
        if (!stage || w <= 0 || h <= 0 || !root.card)
            return { x: 0, y: 0, s: 1, p: 0, rest: 1 }
        const top = stage.top + root.gap
        const bottom = h - stage.bottom - root.gap
        const left = root.asides[output]?.left ?? 0
        const right = root.asides[output]?.right ?? 0
        const fit = Math.max(0.2, Math.min((w - left - right - 4 * root.gap) / w, (bottom - top) / h))
        // At rest the card is whole pixels from its corner to its size, so its picture lands texel on pixel.
        const s = Math.round(w * fit) / w
        const p = stage.progress
        const x = Math.round(left + (w - left - right - w * s) / 2)
        const y = Math.round(top + Math.max(0, (bottom - top - h * s) / 2))
        // `rest`: the scale it settles at, for what renders once at the size it will be shown.
        return { x: x * p, y: y * p, s: 1 + (s - 1) * p, p: p, rest: s }
    }

    // ── Who arranges each output ──
    // A family that hosts arranging on an output (its own shelf and head) says so; the shared editor (toolbar, library)
    // stays out of that output.
    property var hosts: ({})
    function setHost(output: string, on: bool): void {
        if (Boolean(root.hosts[output]) === on)
            return
        const next = Object.assign({}, root.hosts)
        if (on) next[output] = true
        else delete next[output]
        root.hosts = next
    }
    function hosted(output: string): bool { return Boolean(root.hosts[output]) }

    // ── A chosen widget's controls ──
    // A family that draws them at true size beside the card (iRiS's edit window) says so per output; the widget then
    // keeps its own sheet closed and hands itself over while its controls are open.
    property var sheetHosts: ({})
    function setSheetHost(output: string, on: bool): void {
        if (Boolean(root.sheetHosts[output]) === on)
            return
        const next = Object.assign({}, root.sheetHosts)
        if (on) next[output] = true
        else delete next[output]
        root.sheetHosts = next
    }
    function hostsSheet(output: string): bool { return Boolean(root.sheetHosts[output]) }
    // The chosen widget and the one under the pointer ({ output, widget } or null): their outfit (ring, name, keys)
    // is drawn by the host at true size over the card.
    property var chosen: null
    property var pointed: null
    function choose(output: string, widget: var, on: bool): void {
        if (on) root.chosen = { output: output, widget: widget }
        else if (root.chosen?.widget === widget) root.chosen = null
    }
    function point(output: string, widget: var, on: bool): void {
        if (on) root.pointed = { output: output, widget: widget }
        else if (root.pointed?.widget === widget) root.pointed = null
    }
    // { output, widget }: the widget whose controls are open, or null.
    property var inspected: null
    function inspect(output: string, widget: var, open: bool): void {
        if (open) root.inspected = { output: output, widget: widget }
        else if (root.inspected?.widget === widget) root.inspected = null
    }

    // ── Pictures of widgets, for the shelf ──
    // Each widget on the desktop takes its own picture when arranging starts and after it changes size (key -> { url,
    // width, height } in logical px), and leaves it on disk so the shelf shows a widget that is not out with its last look.
    // `look` names the look a family is wearing (scheme, Design): a picture from another look is not shown.
    // One at a time, a beat apart: every widget grabbing and writing its PNG on the same turn hitched the mode just after
    // it opened (11-02).
    // A host whose gallery makes its own pictures asks for the chosen widget's alone.
    property bool chosenPictured: false
    property var _pictureQueue: []
    function askPicture(taker: var): void {
        if (!taker || root._pictureQueue.includes(taker)) return
        root._pictureQueue = root._pictureQueue.concat([taker])
        if (!pictureBeat.running) pictureBeat.start()
    }
    function forgetPicture(taker: var): void {
        root._pictureQueue = root._pictureQueue.filter(entry => entry !== taker)
    }
    // A grab renders the widget again and writes a PNG on this thread: never while a stage still moves (opening,
    // closing, a panel resizing the card), so the motion keeps every frame; the queue waits for it to come to rest.
    property bool stageMoving: false
    onStagesChanged: {
        root.stageMoving = true
        stageRest.restart()
    }
    Timer {
        id: stageRest
        interval: 160
        onTriggered: root.stageMoving = false
    }
    Timer {
        id: pictureBeat
        interval: 90
        repeat: true
        onTriggered: {
            if (root.stageMoving) return
            const next = root._pictureQueue[0]
            root._pictureQueue = root._pictureQueue.slice(1)
            if (next) next.takePicture()
            if (root._pictureQueue.length === 0) pictureBeat.stop()
        }
    }
    property string look: "default"
    // What a picture shows: the family's look and the language its words are in (a picture taken in English kept
    // showing English on the shelf after the language changed).
    readonly property string pictureKey: root.look + "-" + (Translation.loadedLanguageCode || "en_US")
    property var pictures: ({})
    // Another look or language (a scheme or Design changed while arranging): the pictures of the old one go at once,
    // and every widget takes its own again once it has redrawn (WidgetShelfMotion); before, the shelf kept the old
    // look's plates.
    onPictureKeyChanged: {
        root.pictures = ({})
        root._pictureQueue = []
        pictureBeat.stop()
    }
    // The colours or the wallpaper the widgets wear changed: every picture is of the old ones. A wallpaper being tried
    // on counts once it rests, so going through a row of them takes the pictures once.
    signal repainted()
    Connections {
        target: MaterialThemeLoader
        enabled: GlobalStates.widgetEditMode
        function onRecoloured(): void { root.repainted() }
    }
    Connections {
        target: Wallpapers
        enabled: GlobalStates.widgetEditMode
        function onShownWallpaperUrlChanged(): void { wallpaperRest.restart() }
    }
    Timer {
        id: wallpaperRest
        interval: 900
        onTriggered: if (GlobalStates.widgetEditMode) root.repainted()
    }
    readonly property string pictureDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/inir/widget-pictures"
    // An empty url drops the live picture (its grab is gone); the shelf falls back to the one on disk.
    function setPicture(key: string, url: string, width: real, height: real): void {
        const next = Object.assign({}, root.pictures)
        if (url.length === 0) delete next[key]
        else next[key] = { url: url, width: width, height: height }
        root.pictures = next
    }
    function savedPicture(key: string): string {
        return root.pictureDir + "/" + key.replace(/[^A-Za-z0-9._-]/g, "_") + "-" + root.pictureKey + ".png"
    }

    // ── Pulling a widget off the shelf ──
    // The family carrying a picture over the card writes where it will land ({ output, key, width, height, plan }, desktop
    // px; DesktopArrange snaps it); each output's desktop draws the spot.
    property var carry: null

    // ── Carrying a widget back to the shelf ──
    // Where a family's gallery is on each output (screen px): a widget let go there comes off. `binned` is the output
    // whose gallery one is held over now.
    property var bins: ({})
    property string binned: ""
    function setBin(output: string, at: rect): void {
        const next = Object.assign({}, root.bins)
        if (at.width > 0 && at.height > 0) next[output] = at
        else delete next[output]
        root.bins = next
        if (root.binned === output && !next[output]) root.binned = ""
    }
    function overBin(output: string, at: point): bool {
        const bin = root.bins[output]
        return bin !== undefined && at.x >= bin.x && at.x <= bin.x + bin.width && at.y >= bin.y && at.y <= bin.y + bin.height
    }

    // ── Adding and taking away from the shelf ──
    // A widget taken from the shelf lands where it was dropped (`at`, desktop px, its centre) or on a free spot, and
    // grows out of the picture it was (`from`, screen px). One taken back shrinks into its picture before it goes.
    // Each output owns its shelf geometry; a second shelf cannot overwrite
    // the target of an animation on the first one.
    property var tilesByOutput: ({})
    // Compatibility for already installed family versions. New shelves publish
    // by output; remove the legacy field when the supported Hub floor advances.
    property var tiles: ({})
    function setTiles(output: string, tiles: var): void {
        if (!output) return
        const next = Object.assign({}, root.tilesByOutput)
        if (tiles && Object.keys(tiles).length) next[output] = tiles
        else delete next[output]
        root.tilesByOutput = next
    }
    function tile(output: string, key: string): var {
        return root.tilesByOutput[output]?.[key] ?? root.tiles[key] ?? null
    }
    property var arrivals: ({})
    property var departures: ({})
    // `at` with `exact` is a plan: the widget takes that spot as it is. `glide`: the widget was out already and slides.
    function arrive(output: string, key: string, at: var, from: var, glide: bool): void {
        const next = Object.assign({}, root.arrivals)
        next[output + "::" + key] = { at: at, from: from, glide: Boolean(glide) }
        root.arrivals = next
        DesktopWidgetLayout.setEnabledOn(output, key, true)
        root.releaseDeparture(output, key)
    }
    function arrival(output: string, key: string): var { return root.arrivals[output + "::" + key] ?? null }
    function arrived(output: string, key: string): void {
        const next = Object.assign({}, root.arrivals)
        delete next[output + "::" + key]
        root.arrivals = next
    }
    function depart(output: string, key: string, to: var): void {
        if (GlobalStates.widgetEditMode && root.departDuration > 0 && to) {
            const next = Object.assign({}, root.departures)
            next[output + "::" + key] = { to: to }
            root.departures = next
            departTimer.restart()
        }
        // The user's action is a model mutation now, not a timer callback.
        // Slots retain the outgoing delegate only for its visual animation.
        // Undo, Cancel, hotplug and family changes cannot race a late write.
        DesktopWidgetLayout.setEnabledOn(output, key, false)
    }
    function departure(output: string, key: string): var { return root.departures[output + "::" + key] ?? null }
    function releaseDeparture(output: string, key: string): void {
        const id = output + "::" + key
        if (!root.departures[id]) return
        const next = Object.assign({}, root.departures)
        delete next[id]
        root.departures = next
        if (!Object.keys(next).length) departTimer.stop()
    }
    function clearWidgetTransitions(): void {
        departTimer.stop()
        root.departures = ({})
        root.arrivals = ({})
        root.carry = null
    }
    readonly property int departDuration: FamilyStyle.duration(240)
    onDepartDurationChanged: if (root.departDuration <= 0) root.clearWidgetTransitions()
    Timer {
        id: departTimer
        interval: root.departDuration
        onTriggered: root.departures = ({})
    }
    Connections {
        target: GlobalStates
        function onWidgetEditModeChanged(): void {
            if (GlobalStates.widgetEditMode) return
            root.clearWidgetTransitions()
            root.tilesByOutput = ({})
            root.tiles = ({})
        }
    }

    // ── Windows wait on an empty workspace while the desktop is arranged ──
    property int parkedFrom: -1
    property int parkedOn: -1
    property string parkedOutput: ""

    function park(output: string): void {
        if (!CompositorService.isNiri || root.parkedFrom >= 0)
            return
        const spaces = Object.values(NiriService.workspaces ?? {}).filter(ws => ws?.output === output)
        const active = spaces.find(ws => ws.is_active)
        if (!active || !NiriService.hasWindowsOnActiveWorkspace(output))
            return
        const windows = Array.isArray(NiriService.windows) ? NiriService.windows : []
        const empty = spaces.filter(ws => !windows.some(win => win?.workspace_id === ws.id))
            .sort((a, b) => b.idx - a.idx)[0]
        if (!empty)
            return
        root.parkedFrom = active.id
        root.parkedOn = empty.id
        root.parkedOutput = output
        NiriService.switchToWorkspaceById(empty.id)
    }

    // Back where the person was, unless they went somewhere else meanwhile.
    function unpark(): void {
        const from = root.parkedFrom
        const on = root.parkedOn
        const output = root.parkedOutput
        root.parkedFrom = -1
        root.parkedOn = -1
        root.parkedOutput = ""
        if (from < 0)
            return
        const active = Object.values(NiriService.workspaces ?? {}).find(ws => ws?.is_active && ws.output === output)
        if (active && active.id === on)
            NiriService.switchToWorkspaceById(from)
    }
}
