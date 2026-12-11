pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common

Item {
    id: root
    property Item source: null
    property bool active: true
    property bool motion: Appearance.animationsEnabled
    property point pointer: Qt.point(hover.point.position.x / Math.max(1, root.width), hover.point.position.y / Math.max(1, root.height))
    property bool responding: hover.hovered
    property real radius: 0
    property real chroma: 1
    property real reach: Math.min(140, Math.max(42, Math.min(width, height) * 0.42))
    readonly property bool ready: root.source !== null && (root.source.painted ?? (root.source.status === undefined || root.source.status === Image.Ready))
    readonly property bool layered: root.source?.layer?.enabled ?? false
    readonly property bool allowed: root.active && root.visible && root.motion && Appearance.effectsEnabled && root.ready
    property real presence: root.allowed && root.responding ? 1 : 0
    readonly property bool engaged: root.allowed && root.presence > 0.001
    property point held: Qt.point(0.5, 0.5)
    property real tailX: root.held.x
    property real tailY: root.held.y

    HoverHandler {
        id: hover
        enabled: root.allowed
    }
    Binding {
        target: root
        property: "held"
        value: root.pointer
        when: root.responding
        restoreMode: Binding.RestoreNone
    }
    Behavior on presence {
        enabled: root.allowed
        NumberAnimation {
            duration: root.responding ? 170 : 380
            easing.type: Easing.OutCubic
        }
    }
    Behavior on tailX {
        enabled: root.engaged
        NumberAnimation { duration: 240 }
    }
    Behavior on tailY {
        enabled: root.engaged
        NumberAnimation { duration: 240 }
    }

    Loader {
        anchors.fill: parent
        active: root.engaged
        sourceComponent: ShaderEffect {
            supportsAtlasTextures: false
            readonly property Item picture: root.source
            readonly property vector4d geometry: Qt.vector4d(width, height,
                root.layered ? 1 : width / Math.max(width, root.source?.paintedWidth ?? width, 1),
                root.layered ? 1 : height / Math.max(height, root.source?.paintedHeight ?? height, 1))
            readonly property vector4d interaction: Qt.vector4d(root.held.x, root.held.y, root.presence, Math.max(1, root.reach))
            readonly property vector4d wake: Qt.vector4d(root.tailX, root.tailY, Math.max(0, root.chroma), Math.max(0, root.radius))
            fragmentShader: Qt.resolvedUrl("ImageDust.frag.qsb")
        }
    }
}
