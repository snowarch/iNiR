import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

ClippingRectangle {
    id: desk
    readonly property var root: WelcomeHost.wizard

    property var look: ({})
    property bool awake: false
    property real head: 0
    readonly property bool paper: !ColorUtils.isDark(root.welcomeSurfaceHigh)

    color: "transparent"

    Item {
        id: stage
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.max(0, desk.height - desk.head)
        layer.enabled: true
        layer.effect: MultiEffect {
            saturation: desk.awake ? 0 : -1
            brightness: desk.awake ? 0 : desk.paper ? 0.05 : -0.03
            Behavior on saturation { enabled: Appearance.animationsEnabled; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            Behavior on brightness { enabled: Appearance.animationsEnabled; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }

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
