import QtQuick
import qs.modules.common
import qs.services

// A widget while arranging, under a family that hosts it (DesktopEditStage): the picture of itself it leaves on the shelf,
// landing where it was dropped and growing out of that picture, shrinking into it when taken back. Gone with edit mode.
Item {
    id: root

    required property var widget

    // Its own picture for the shelf, when arranging starts and after it changes size (a grab per second per widget
    // stalled the whole mode); held or carried it keeps the last one. It stays on disk when this goes.
    readonly property bool picturing: DesktopEditStage.hosted(root.widget.outputName) && root.widget.visible
        && (!DesktopEditStage.chosenPictured || DesktopEditStage.chosen?.widget === root.widget)
        && root.widget.width > 0 && root.widget.height > 0 && root.widget.configEntryName.length > 0
    property var picture: null
    property int takes: 0
    property bool saved: false
    function takePicture(): void {
        const widget = root.widget
        // Chosen, it wears its host's outfit outside itself (DesktopEditStage.hostsSheet): it can still be photographed.
        const worn = widget._editEngaged && !DesktopEditStage.hostsSheet(widget.outputName)
        if (worn || widget.containsPress || widget.editHovered || widget.isDragging || widget._isResizing || root.moving || !root.Window.window?.visible)
            return
        const w = Math.round(widget.width)
        const h = Math.round(widget.height)
        widget.sitting = true
        const taken = widget.grabToImage(result => {
            widget.sitting = false
            root.picture = result
            // On disk at once: the shelf reads a file at the size it shows it, sharp; a grab's own url can't be.
            const path = DesktopEditStage.savedPicture(widget.configEntryName)
            root.saved = result.saveToFile(path)
            DesktopEditStage.setPicture(widget.configEntryName, root.saved
                ? "file://" + path + "?" + (++root.takes) : result.url, w, h)
        }, Qt.size(w, h))
        if (!taken) widget.sitting = false
    }
    Timer {
        id: pictureTimer
        interval: 600
        running: root.picturing
        onTriggered: DesktopEditStage.askPicture(root)
    }
    function retake(): void {
        if (root.picturing) pictureTimer.restart()
    }
    Connections {
        target: DesktopEditStage
        function onPictureKeyChanged(): void { root.retake() }
        function onRepainted(): void { root.retake() }
    }
    // While its page of controls shows its picture, a change made there is seen in it.
    readonly property bool inspected: DesktopEditStage.inspected?.widget === root.widget
    Connections {
        target: Config
        enabled: root.inspected
        function onRevisionChanged(): void { root.retake() }
    }
    // One the pointer rested on wore its size grip, and was passed over: its turn comes once the pointer leaves.
    Connections {
        target: root.widget
        function onEditHoveredChanged(): void { if (!root.widget.editHovered && !root.picture) root.retake() }
    }
    // takePicture wrote it to disk when it took it; only a write that failed is tried again on the way out (one PNG
    // encode per widget there stalled leaving the mode).
    Component.onDestruction: {
        DesktopEditStage.forgetPicture(root)
        if (!root.picture) return
        if (!root.saved) root.picture.saveToFile(DesktopEditStage.savedPicture(root.widget.configEntryName))
        DesktopEditStage.setPicture(root.widget.configEntryName, "", 0, 0)
    }

    // `shelf` runs 0 (the picture) to 1 (the widget in place).
    property real shelf: 1
    property rect shelfRect: Qt.rect(0, 0, 0, 0)
    readonly property bool moving: grow.running || shrinking.running
    readonly property real k: root.shelfRect.width > 0 && root.widget.width > 0 && root.widget.height > 0
        ? Math.min(root.shelfRect.width / root.widget.width, root.shelfRect.height / root.widget.height) : 1
    readonly property real shrink: 1 + (root.k - 1) * (1 - root.shelf)
    readonly property real dx: root.shelfRect.width > 0
        ? (root.shelfRect.x + (root.shelfRect.width - root.widget.width * root.k) / 2 - root.widget.x) * (1 - root.shelf) : 0
    readonly property real dy: root.shelfRect.width > 0
        ? (root.shelfRect.y + (root.shelfRect.height - root.widget.height * root.k) / 2 - root.widget.y) * (1 - root.shelf) : 0
    // A rect in screen px (the shelf's) seen from the desktop, which is a card while arranging.
    function fromScreen(rect: var): rect {
        const card = DesktopEditStage.cardFor(root.widget.outputName, root.widget.screenWidth, root.widget.screenHeight)
        return Qt.rect((rect.x - card.x) / card.s, (rect.y - card.y) / card.s, rect.width / card.s, rect.height / card.s)
    }

    property var landed: null
    function land(): void {
        const widget = root.widget
        const arrival = DesktopEditStage.arrival(widget.outputName, widget.configEntryName)
        if (!arrival || !widget._geometryReady || arrival === root.landed)
            return
        root.landed = arrival
        const reversing = shrinking.running || root.shelf < 1
        if (shrinking.running) shrinking.stop()
        // A turn later: dropped from inside the handler of `arrival` it re-read itself (binding loop).
        Qt.callLater(DesktopEditStage.arrived, widget.outputName, widget.configEntryName)
        let spot = null
        if (arrival.at?.exact) {
            spot = { x: widget.placement.clampX(arrival.at.x), y: widget.placement.clampY(arrival.at.y) }
        } else if (arrival.at) {
            spot = widget._planDrop(arrival.at.x - widget.width / 2, arrival.at.y - widget.height / 2)
        } else {
            spot = DesktopArrange.plan(widget.outputName, widget.editInstanceKey, widget.x, widget.y, widget.width, widget.height, widget._stackId)
        }
        const wasX = widget.x
        const wasY = widget.y
        if (spot && (Math.abs(spot.x - widget.x) > 0.5 || Math.abs(spot.y - widget.y) > 0.5)) {
            widget.x = spot.x
            widget.y = spot.y
            widget._setOutputValues({ x: spot.x, y: spot.y, placementStrategy: "free" })
        }
        if (arrival.glide) {
            if (spot && widget.animationsActive) widget.glideFrom(wasX, wasY)
            return
        }
        if (!arrival.from || !widget.animationsActive)
            return
        root.shelfRect = root.fromScreen(arrival.from)
        if (!reversing) root.shelf = 0
        grow.restart()
    }
    readonly property var arrival: DesktopEditStage.arrival(root.widget.outputName, root.widget.configEntryName)
    readonly property bool ready: root.widget._geometryReady
    onArrivalChanged: root.land()
    onReadyChanged: root.land()
    Component.onCompleted: root.land()

    readonly property var departure: DesktopEditStage.departure(root.widget.outputName, root.widget.configEntryName)
    onDepartureChanged: {
        if (!root.departure) {
            if (shrinking.running) shrinking.stop()
            // If the logical widget is shown again (Undo or a new arrival),
            // continue from its current pose rather than snapping to one.
            if (root.widget.parent?.shown && root.shelf < 1) {
                if (root.widget.animationsActive) grow.restart()
                else root.shelf = 1
            }
            return
        }
        if (grow.running) grow.stop()
        root.shelfRect = root.fromScreen(root.departure.to)
        shrinking.restart()
    }
    // Away from the shelf, or back into it from wherever the drop or the grid moved it.
    NumberAnimation {
        id: grow
        target: root
        property: "shelf"
        to: 1
        duration: FamilyStyle.duration(380)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: FamilyStyle.morphCurve
    }
    NumberAnimation {
        id: shrinking
        target: root
        property: "shelf"
        to: 0
        duration: DesktopEditStage.departDuration
        easing.type: Easing.InCubic
    }
}
