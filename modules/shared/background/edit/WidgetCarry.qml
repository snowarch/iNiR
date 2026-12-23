pragma ComponentBehavior: Bound

import QtQuick
import qs
import qs.services
import qs.modules.common.widgets

// Pulling a widget's picture off a gallery and onto the shrunk desktop, for every family's gallery. Over the card the
// picture takes the size it will have there and is pulled onto the desktop's lines (DesktopArrange), and the desktop
// draws the spot; it lands exactly there. Let go anywhere else, it goes back to its place in the gallery.
// A tile gives `key`, `on`, `picture` (the item that shows it), `pictured`, `pictureUrl`, `live` and `modelData`
// ({ glyph, tint }), and must stay alive and visible while it is carried: it holds the press.
Item {
    id: root

    required property string outputName
    required property Item ghostLayer
    property real density: 1
    property var durationFor: value => value
    property var morphCurve: [0.2, 0, 0, 1, 1, 1]
    property int feedbackEasing: Easing.OutCubic
    property color plate: "transparent"
    property color line: "transparent"
    // Whether a point of the ghost's layer is still over the gallery.
    property var overShelf: at => false
    signal landed(Item tile)
    signal returned(Item tile)

    property Item tile: null
    readonly property bool carrying: root.tile !== null
    property point at: Qt.point(0, 0)
    readonly property var card: DesktopEditStage.cardFor(root.outputName, root.ghostLayer.width, root.ghostLayer.height)
    readonly property rect cardRect: Qt.rect(root.card.x, root.card.y, root.ghostLayer.width * root.card.s, root.ghostLayer.height * root.card.s)
    readonly property bool overCard: root.carrying && !root.overShelf(root.at)
        && root.at.x >= root.cardRect.x && root.at.x <= root.cardRect.x + root.cardRect.width
        && root.at.y >= root.cardRect.y && root.at.y <= root.cardRect.y + root.cardRect.height

    function screenRect(item: Item): rect {
        const at = item.mapToItem(root.ghostLayer, 0, 0)
        return Qt.rect(at.x, at.y, item.width, item.height)
    }
    function lift(tile: Item, at: point): void {
        root.tile = tile
        DesktopArrange.begin(root.outputName, root.outputName + "::" + tile.key)
        root.at = at
        ghost.take(tile, root.screenRect(tile.picture))
        ghost.ride = true
    }
    function carry(at: point): void { root.at = at }

    property var plan: null
    function planCarry(): void {
        if (!root.overCard) {
            if (root.plan !== null) {
                root.plan = null
                DesktopEditStage.carry = null
            }
            return
        }
        const w = ghost.logicalWidth
        const h = ghost.logicalHeight
        const p = DesktopArrange.snap(root.outputName, root.outputName + "::" + root.tile.key, (root.at.x - root.card.x) / root.card.s - w / 2,
            (root.at.y - root.card.y) / root.card.s - h / 2, w, h, false, "")
        root.plan = { x: p.x, y: p.y, width: w, height: h }
        DesktopEditStage.carry = { output: root.outputName, key: root.tile.key, width: w, height: h, plan: root.plan }
    }
    onAtChanged: root.planCarry()
    onOverCardChanged: root.planCarry()
    function drop(): void {
        const tile = root.tile
        if (root.overCard) {
            const from = Qt.rect(ghost.x, ghost.y, ghost.width, ghost.height)
            const plan = root.plan
            const spot = plan ? DesktopArrange.end(root.outputName, root.outputName + "::" + tile.key, plan.x, plan.y, plan.width, plan.height, false, "") : null
            const at = spot ? { x: spot.x, y: spot.y, exact: true }
                : { x: (root.at.x - root.card.x) / root.card.s, y: (root.at.y - root.card.y) / root.card.s }
            root.plan = null
            DesktopEditStage.carry = null
            // One already out slides from its place to the drop while the picture in hand dissolves over it.
            const glide = tile.on
            ghost.ride = false
            root.tile = null
            if (glide) ghostFade.restart()
            else ghost.visible = false
            DesktopEditStage.arrive(root.outputName, tile.key, at, glide ? null : from, glide)
            root.landed(tile)
            return
        }
        // Back to its place.
        DesktopArrange.cancel()
        ghost.ride = false
        root.tile = null
        ghost.goHome(root.screenRect(tile.picture))
        root.returned(tile)
    }
    Component.onDestruction: if (DesktopEditStage.carry?.output === root.outputName) DesktopEditStage.carry = null

    // The picture in hand: the size it will have on the card, a tile's size back over the gallery.
    Item {
        id: ghost
        parent: root.ghostLayer
        z: 100
        visible: false
        property bool ride: false
        property bool homing: false
        readonly property real targetWidth: root.overCard ? ghost.logicalWidth * root.card.s : ghost.tileWidth
        readonly property real targetHeight: root.overCard ? ghost.logicalHeight * root.card.s : ghost.tileHeight
        property real logicalWidth: 0
        property real logicalHeight: 0
        property real tileWidth: 0
        property real tileHeight: 0
        property string url: ""
        property string glyph: ""
        property color tint: "transparent"
        // A picture of a widget's content alone (WidgetPortraits.posed) is carried on a plate.
        property bool seated: false
        function take(tile: Item, from: rect): void {
            homeAnim.stop()
            ghostFade.stop()
            ghost.homing = false
            ghost.fade = 1
            ghost.tileWidth = from.width
            ghost.tileHeight = from.height
            ghost.url = tile.pictured ? tile.pictureUrl : ""
            // A picture on disk is as big as its widget.
            ghost.logicalWidth = tile.live?.width ?? (ghostPicture.status === Image.Ready ? ghostPicture.implicitWidth : Math.round(180 * root.density))
            ghost.logicalHeight = tile.live?.height ?? (ghostPicture.status === Image.Ready ? ghostPicture.implicitHeight : Math.round(180 * root.density))
            ghost.seated = tile.pictured && (tile.posed ?? false)
            ghost.glyph = tile.modelData.glyph
            ghost.tint = tile.modelData.tint
            ghost.x = from.x
            ghost.y = from.y
            ghost.width = from.width
            ghost.height = from.height
            ghost.visible = true
        }
        function goHome(to: rect): void {
            homeX.to = to.x
            homeY.to = to.y
            homeW.to = to.width
            homeH.to = to.height
            ghost.homing = true
            homeAnim.restart()
        }
        // Follows the pointer, its centre on it, and changes size as it crosses from the gallery to the card.
        Binding { target: ghost; property: "x"; value: root.at.x - ghost.width / 2; when: ghost.ride; restoreMode: Binding.RestoreNone }
        Binding { target: ghost; property: "y"; value: root.at.y - ghost.height / 2; when: ghost.ride; restoreMode: Binding.RestoreNone }
        Binding { target: ghost; property: "width"; value: ghost.targetWidth; when: ghost.ride; restoreMode: Binding.RestoreNone }
        Binding { target: ghost; property: "height"; value: ghost.targetHeight; when: ghost.ride; restoreMode: Binding.RestoreNone }
        Behavior on width { enabled: ghost.ride; NumberAnimation { duration: root.durationFor(180); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve } }
        Behavior on height { enabled: ghost.ride; NumberAnimation { duration: root.durationFor(180); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve } }
        ParallelAnimation {
            id: homeAnim
            NumberAnimation { id: homeX; target: ghost; property: "x"; duration: root.durationFor(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve }
            NumberAnimation { id: homeY; target: ghost; property: "y"; duration: root.durationFor(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve }
            NumberAnimation { id: homeW; target: ghost; property: "width"; duration: root.durationFor(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve }
            NumberAnimation { id: homeH; target: ghost; property: "height"; duration: root.durationFor(220); easing.type: Easing.BezierSpline; easing.bezierCurve: root.morphCurve }
            onFinished: { ghost.visible = false; ghost.homing = false }
        }
        SequentialAnimation {
            id: ghostFade
            NumberAnimation { target: ghost; property: "fade"; from: 1; to: 0; duration: root.durationFor(200); easing.type: root.feedbackEasing }
            ScriptAction { script: { ghost.visible = false; ghost.fade = 1 } }
        }
        property real fade: 1
        opacity: (root.overCard || ghost.homing || ghostFade.running ? 1 : 0.8) * ghost.fade

        Rectangle {
            anchors.fill: parent
            visible: ghost.seated
            radius: Math.min(width, height) * 0.14
            color: root.plate
        }
        Image {
            id: ghostPicture
            anchors.fill: parent
            visible: ghost.url.length > 0
            source: ghost.url
            cache: false
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        Rectangle {
            anchors.fill: parent
            visible: ghost.url.length === 0
            radius: Math.min(width, height) * 0.18
            color: root.plate
            border.width: 1
            border.color: root.line
            MaterialSymbol {
                anchors.centerIn: parent
                text: ghost.glyph
                iconSize: Math.round(Math.min(parent.width, parent.height) * 0.36)
                fill: 1
                color: ghost.tint
            }
        }
    }
}
