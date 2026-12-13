import QtQuick
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

ClippingRectangle {
    id: desk
    readonly property var root: WelcomeHost.wizard

    property var look: ({})
    property real head: 0
    property real inset: 8

    color: "transparent"

    // The screen in its poster, clear of the edge on every side.
    ClippingRectangle {
        id: stage
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: desk.inset }
        height: Math.max(0, desk.height - desk.head - desk.inset)
        radius: Math.max(4, desk.radius - desk.inset)
        color: "transparent"

        EffectiveWallpaperView {
            anchors.fill: parent
            screen: desk.root.focusedScreen
            live: false
            decodeSize: Qt.size(Math.round(width), Math.round(height))
        }

        Loader {
            readonly property var look: desk.look
            anchors.fill: parent
            sourceComponent: desk.root.familyWelcome?.desktopArt ?? null
        }
    }
}
