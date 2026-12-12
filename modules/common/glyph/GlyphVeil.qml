/**
 * A surface leaves in glyphs while the next one is already under it: `veil.take(() => change())`. `target` is a sibling
 * below; its last picture is frozen, `change` runs, and the picture comes apart from `origin`. With motion off it only changes.
 */

import QtQuick

Item {
    id: root
    property Item target: null
    property string hand: ""
    property real radius: 0
    property color tint
    property color warmth
    property point origin: Qt.point(0.5, 0.5)
    property int duration: 900
    readonly property bool running: leave.running || root._pending !== null
    property var _pending: null
    // The old picture keeps its own size: the next surface may be wider.
    property size _held: Qt.size(0, 0)

    function take(change): void {
        if (!Glyph.enabled || !root.target || !root.visible) { change(); return }
        if (root._pending) { root._pending(); root._pending = null }
        leave.stop()
        // Barely over zero: nothing shows yet, and the picture is asked for.
        field.veil = 0.0004
        root._pending = change
        root._held = Qt.size(root.target.width, root.target.height)
        shot.sourceItem = root.target
        shot.scheduleUpdate()
        late.restart()
    }
    function _go(): void {
        if (!root._pending) return
        late.stop()
        field.veil = 0.001
        const change = root._pending
        root._pending = null
        change()
        leave.restart()
    }
    // A window that is not drawn never reports the picture: the change still happens.
    Timer { id: late; interval: 160; onTriggered: root._go() }
    ShaderEffectSource {
        id: shot
        anchors.centerIn: parent
        width: root._held.width
        height: root._held.height
        visible: false
        live: false
        mipmap: true
        onScheduledUpdateCompleted: root._go()
    }
    GlyphField {
        id: field
        anchors.fill: shot
        active: false
        hand: root.hand
        radius: root.radius
        picture: shot
        tint: root.tint
        warmth: root.warmth
        origin: root.origin
    }
    NumberAnimation {
        id: leave
        target: field
        property: "veil"
        from: 0.001
        to: 1
        duration: root.duration
        easing.type: Easing.InOutSine
        onFinished: { field.veil = 0; shot.sourceItem = null }
    }
}
