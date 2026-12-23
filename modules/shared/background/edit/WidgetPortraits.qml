pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets

// The picture of every widget a shelf offers, for any family. A widget on the desktop takes its own (WidgetShelfMotion)
// and leaves it on disk; one never put out has none, and its card shows a glyph. Here each widget with no picture for
// the look on show sits off screen, made from the same file the desktop loads, photographed at its own size, written
// beside the others and let go: a few at a time, once the stage is at rest, so the opening stays smooth. One taken in
// other colours stays on its card and is taken again after those missing.
Item {
    id: root

    // The widget keys the shelf shows, and the screen it arranges (a widget out there takes its own picture). With no
    // screen named, as in Settings, every widget is photographed here.
    property var keys: []
    property string outputName: ""
    property bool running: GlobalStates.widgetEditMode
    property int screenWidth: 1920
    property int screenHeight: 1080
    // Every widget as its content alone, with no plate and in the scheme's own ink, for a gallery that stands them all on
    // one plate of its own: each sits here once, those on the desktop too, and their live pictures are not used.
    property bool posed: false
    function fileFor(key: string): string {
        const path = DesktopEditStage.savedPicture(key)
        return root.posed ? path.replace(/\.png$/, "-posed.png") : path
    }

    width: 0
    height: 0

    // key -> url: the live picture, else the one on disk; "" while there is none yet.
    function url(key: string): string {
        if (root.blank[key]) return ""
        const live = root.posed ? null : DesktopEditStage.pictures[key]
        if (live) return live.url
        const made = root.made[key + "@" + DesktopEditStage.pictureKey]
        if (made) return made.url
        const path = root.fileFor(key)
        return root.saved[path.slice(path.lastIndexOf("/") + 1)] ? "file://" + path : ""
    }

    property bool directoryReady: false
    property bool directoryAttempted: false
    Process {
        command: ["mkdir", "-p", DesktopEditStage.pictureDir]
        running: root.running && !root.directoryReady && !root.directoryAttempted
        onExited: (code, status) => {
            root.directoryAttempted = true
            root.directoryReady = code === 0
        }
    }

    // The pictures on disk (file name -> when it was taken), read once per arranging and again when one is added.
    FolderListModel {
        id: savedFolder
        folder: root.running && root.directoryReady ? "file://" + DesktopEditStage.pictureDir : ""
        nameFilters: ["*.png"]
        showDirs: false
        onStatusChanged: if (savedFolder.status === FolderListModel.Ready) root.readSaved()
        onCountChanged: if (savedFolder.status === FolderListModel.Ready) root.readSaved()
    }
    property var saved: ({})
    property bool savedRead: false
    function readSaved(): void {
        const out = {}
        for (let i = 0; i < savedFolder.count; i++) out[savedFolder.get(i, "fileName")] = savedFolder.get(i, "fileModified").getTime()
        root.saved = out
        root.savedRead = true
        seatTimer.restart()
    }
    function probeSaved(): void {
        for (const key of root.keys) {
            if (root.bare[key] !== undefined || root.probes.some(entry => entry.key === key)) continue
            const url = root.url(key)
            if (url.length > 0) root.probe(key, url)
        }
    }
    // When the colours on show were made, or the wallpaper last changed: a picture older than them is taken again.
    FolderListModel {
        id: coloursFolder
        readonly property string path: Directories.generatedMaterialThemePath
        folder: root.running ? "file://" + coloursFolder.path.slice(0, coloursFolder.path.lastIndexOf("/")) : ""
        nameFilters: [coloursFolder.path.slice(coloursFolder.path.lastIndexOf("/") + 1)]
        showDirs: false
        onStatusChanged: coloursFolder.read()
        onCountChanged: coloursFolder.read()
        function read(): void {
            if (coloursFolder.status === FolderListModel.Ready && coloursFolder.count > 0)
                root.colouredAt = Math.max(root.colouredAt, coloursFolder.get(0, "fileModified").getTime())
        }
    }
    property real colouredAt: 0
    Connections {
        target: DesktopEditStage
        enabled: root.running
        function onRepainted(): void { root.colouredAt = Date.now() }
    }
    // Pictures made this session (key@look -> { url, at }), so a card shows one before the folder notices the file.
    property var made: ({})
    // Keys that gave no picture in this look and these colours: never tried again in a loop.
    property var failed: ({})
    // Keys whose picture has nothing in it (a visualizer with no sound): the card keeps its glyph.
    property var blank: ({})
    // Keys drawn straight on the wallpaper, with no card of their own: their ink is made for it, so a shelf puts the
    // wallpaper's colour behind their picture.
    property var bare: ({})
    // Those of them whose ink is light: a widget reads the wallpaper under its own place, whatever the scheme is.
    property var pale: ({})
    function setBlank(key: string, on: bool): void {
        if (Boolean(root.blank[key]) === on) return
        const next = Object.assign({}, root.blank)
        next[key] = on
        root.blank = next
    }

    function fileOf(key: string): string {
        if (key.startsWith("custom.")) return CustomWidgets.widgets.find(widget => "custom." + widget.id === key)?.qmlPath ?? ""
        return DesktopWidgetRegistry.entry(key)?.file ?? ""
    }
    function onDesktop(key: string): bool {
        return DesktopWidgetLayout.enabled(root.outputName, key, Config.getNestedValue("background.widgets." + key + ".enable", false))
    }
    function takenAt(key: string): real {
        const made = root.made[key + "@" + DesktopEditStage.pictureKey]
        if (made) return made.at
        const path = root.fileFor(key)
        return root.saved[path.slice(path.lastIndexOf("/") + 1)] ?? 0
    }
    readonly property var wanted: {
        if (!root.running || !root.savedRead) return []
        Config.revision
        DesktopEditStage.pictures
        const due = root.keys.filter(key => root.takenAt(key) < Math.max(1, root.colouredAt)
            && root.failed[key + "@" + DesktopEditStage.pictureKey] !== root.colouredAt
            && (root.posed || root.outputName.length === 0 || !root.onDesktop(key)) && root.fileOf(key).length > 0)
        return [...due.filter(key => root.takenAt(key) === 0), ...due.filter(key => root.takenAt(key) > 0)]
    }
    property var sitting: ({})
    onWantedChanged: seatTimer.restart()
    onRunningChanged: {
        if (root.running) return
        seatTimer.stop()
        root.probes = []
        root.eachSeat(seat => seat.release())
    }

    // Those waiting sit while the stage rests; until then the timer asks again.
    Timer {
        id: seatTimer
        interval: 40
        onTriggered: {
            if (!root.running) return
            const stage = DesktopEditStage.stages[root.outputName]
            if (DesktopEditStage.stageMoving || !DesktopEditStage.prepared(root.outputName) || (DesktopEditStage.hosted(root.outputName) && (stage?.progress ?? 0) < 1)) {
                seatTimer.interval = 160
                seatTimer.restart()
                return
            }
            seatTimer.interval = 40
            root.probeSaved()
            if (root.wanted.length === 0) return
            const queue = root.wanted.filter(key => !root.sitting[key])
            root.eachSeat(seat => {
                if (seat.key.length === 0 && queue.length > 0) seat.sit(queue.shift())
            })
        }
    }
    function eachSeat(act: var): void {
        for (let i = 0; i < seats.count; i++) act(seats.itemAt(i))
    }

    Repeater {
        id: seats
        model: root.running && root.wanted.length > 0 || Object.keys(root.sitting).length > 0 ? 4 : 0
        delegate: Seat {}
        onCountChanged: if (seats.count === 4) seatTimer.restart()
    }

    // Far off the window: drawn into its own picture, never seen, never under the pointer.
    component Seat: Loader {
        id: seat
        property string key: ""
        x: -100000
        y: -100000
        asynchronous: true
        function sit(key: string): void {
            seat.key = key
            root.sitting = Object.assign({}, root.sitting, { [key]: true })
            watchdog.restart()
            seat.setSource(root.fileOf(key), {
                screenWidth: root.screenWidth, screenHeight: root.screenHeight,
                scaledScreenWidth: root.screenWidth, scaledScreenHeight: root.screenHeight, posing: root.posed,
                backdropOutput: root.outputName || GlobalStates.focusedScreen?.name || (Quickshell.screens[0]?.name ?? "")
            })
        }
        function release(): void {
            if (seat.key.length === 0) return
            watchdog.stop()
            settle.stop()
            seat.source = ""
            const next = Object.assign({}, root.sitting)
            delete next[seat.key]
            seat.key = ""
            root.sitting = next
            seatTimer.restart()
        }
        // A widget that gave no picture for this look is not tried again in it.
        function giveUp(): void {
            root.failed = Object.assign({}, root.failed, { [seat.key + "@" + DesktopEditStage.pictureKey]: root.colouredAt })
            seat.release()
        }
        onStatusChanged: {
            if (seat.status === Loader.Ready) settle.restart()
            else if (seat.status === Loader.Error) seat.giveUp()
        }
        // A widget that draws nothing (hidden while it has nothing to show) is never painted, and its grab never answers.
        Timer { id: watchdog; interval: 3000; onTriggered: seat.giveUp() }
        // Its face loads and its data lands a moment after it is made.
        Timer { id: settle; interval: 450; onTriggered: if (seat.item?.pictureReady ?? true) seat.take(); else settle.restart() }
        function take(): void {
            const key = seat.key
            const look = DesktopEditStage.pictureKey
            const at = root.colouredAt
            const w = Math.round(seat.item?.width ?? 0)
            const h = Math.round(seat.item?.height ?? 0)
            if (w < 8 || h < 8 || !seat.Window.window?.visible) {
                seat.giveUp()
                return
            }
            const asked = seat.item.grabToImage(result => {
                if (seat.key !== key) return
                // The look or the colours changed while it sat: this picture is of the old one, and it sits again.
                if (look !== DesktopEditStage.pictureKey || at !== root.colouredAt) { seat.release(); return }
                const path = root.fileFor(key)
                if (!result.saveToFile(path)) { seat.giveUp(); return }
                const now = Date.now()
                root.made = Object.assign({}, root.made, { [key + "@" + look]: { url: "file://" + path + "?" + now, at: now } })
                root.probe(key, "file://" + path + "?" + now)
                seat.release()
            }, Qt.size(w, h))
            if (!asked) seat.giveUp()
        }
    }

    // A picture with nothing in it is no picture: read back on a grid, one at a time, when it is taken. The grid is fine
    // enough to land on small text: on 8x8 a calendar with no card behind it read as empty, and lost its picture.
    property var probes: []
    function probe(key: string, url: string): void {
        root.probes = [...root.probes.filter(entry => entry.key !== key), { key: key, url: url }]
        canvas.next()
    }
    property var livePictures: ({})
    Connections {
        target: DesktopEditStage
        enabled: root.running && !root.posed
        function onPicturesChanged(): void {
            for (const key in DesktopEditStage.pictures) {
                const url = DesktopEditStage.pictures[key].url
                if (root.livePictures[key] !== url) root.probe(key, url)
                root.livePictures[key] = url
            }
        }
    }
    Canvas {
        id: canvas
        x: -100000
        width: 96
        height: 96
        property var entry: null
        // An image that never answers (its file was replaced meanwhile) goes back to the end of the line, once.
        Timer {
            id: probeWatch
            interval: 2000
            onTriggered: {
                if (!canvas.entry) return
                if (!canvas.entry.again) root.probes = [...root.probes, Object.assign({}, canvas.entry, { again: true })]
                canvas.done()
            }
        }
        function next(): void {
            if (canvas.entry || root.probes.length === 0) return
            probeWatch.restart()
            canvas.entry = root.probes[0]
            root.probes = root.probes.slice(1)
            canvas.loadImage(canvas.entry.url)
            if (canvas.isImageLoaded(canvas.entry.url)) canvas.requestPaint()
            else if (canvas.isImageError(canvas.entry.url)) canvas.done()
        }
        function done(): void {
            probeWatch.stop()
            canvas.unloadImage(canvas.entry.url)
            canvas.entry = null
            canvas.next()
        }
        onImageLoaded: {
            if (!canvas.entry) return
            if (canvas.isImageLoaded(canvas.entry.url)) canvas.requestPaint()
            else if (canvas.isImageError(canvas.entry.url)) canvas.done()
        }
        onPaint: {
            if (!canvas.entry || !canvas.isImageLoaded(canvas.entry.url)) return
            const ctx = canvas.getContext("2d")
            ctx.clearRect(0, 0, canvas.width, canvas.height)
            ctx.drawImage(canvas.entry.url, 0, 0, canvas.width, canvas.height)
            const data = ctx.getImageData(0, 0, canvas.width, canvas.height).data
            let alpha = 0
            let light = 0
            for (let i = 3; i < data.length; i += 4) {
                alpha += data[i]
                light += data[i] * (0.2126 * data[i - 3] + 0.7152 * data[i - 2] + 0.0722 * data[i - 1])
            }
            ctx.clearRect(0, 0, canvas.width, canvas.height)
            const covered = alpha / (data.length / 4 * 255)
            const empty = covered < 0.008
            root.setBlank(canvas.entry.key, empty)
            const bare = covered < 0.5
            if (root.bare[canvas.entry.key] !== bare) root.bare = Object.assign({}, root.bare, { [canvas.entry.key]: bare })
            const pale = light > alpha * 128
            if (root.pale[canvas.entry.key] !== pale) root.pale = Object.assign({}, root.pale, { [canvas.entry.key]: pale })
            if (empty) Quickshell.execDetached(["rm", "-f", decodeURIComponent(canvas.entry.url.replace(/^file:\/\//, "").replace(/\?.*$/, ""))])
            canvas.done()
        }
    }
}
