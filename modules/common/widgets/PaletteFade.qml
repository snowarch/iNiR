import QtQuick
import qs.services

/**
 * PaletteFade - put it last inside a window (or any surface) and its colours change by dissolving instead of snapping.
 * When the shell changes its palette (Recolour) it takes a picture of the surface in the old colours, stays over it while
 * the new ones land and fades out. The picture exists only for the turn, so nothing is kept at rest. It sits inside what
 * it covers: the source is recursive and draws one frame, and each turn gets a new one, since a source used twice would draw
 * its last picture into the next.
 */
Item {
    id: root

    property Item target: root.parent
    anchors.fill: parent
    z: 9999
    visible: root.covering
    // Nothing reads or touches the picture.
    enabled: false

    property bool covering: false
    property bool taken: false

    function end(): void {
        fade.stop()
        root.covering = false
        root.taken = false
    }

    Connections {
        target: Recolour
        function onTaking(): void {
            fade.stop()
            if (!root.target?.visible || !root.Window.window?.visible || root.width < 2 || root.height < 2) { root.end(); return }
            Recolour.hold()
            root.covering = false
            root.taken = false
            root.opacity = 1
            root.covering = true
        }
        function onDissolving(): void {
            if (!root.covering) return
            // A picture that never came would only blank the surface.
            if (root.taken) fade.restart()
            else root.end()
        }
    }

    Loader {
        anchors.fill: parent
        active: root.covering
        sourceComponent: ShaderEffectSource {
            id: shot
            sourceItem: root.target
            recursive: true
            live: false
            hideSource: false
            Component.onCompleted: shot.scheduleUpdate()
            onScheduledUpdateCompleted: {
                if (!root.covering || root.taken) return
                root.taken = true
                Recolour.release()
            }
        }
    }

    NumberAnimation {
        id: fade
        target: root
        property: "opacity"
        from: 1
        to: 0
        duration: Recolour.duration
        easing.type: Easing.InOutSine
        onFinished: root.end()
    }
}
