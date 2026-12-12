import QtQuick
import qs.modules.common
import qs.modules.common.functions

ShaderEffect {
    id: root
    property string form: "bloom"
    property color tint: Appearance.colors.colPrimary
    property color warmth: Appearance.colors.colTertiary
    property color ground: "black"
    property bool awake: false
    property real radius: 0
    property point centre: Qt.point(0.7, 0.7)
    property real reach: 0.8
    property real angle: 0
    property point pointer: Qt.point(0.5, 0.5)
    property bool motion: Appearance.animationsEnabled

    readonly property var kinds: ["bloom", "iris", "eclipse", "panes"]
    property real wake: root.awake ? 1 : 0
    property real leanX: root.awake && root.motion ? root.pointer.x - 0.5 : 0
    property real leanY: root.awake && root.motion ? root.pointer.y - 0.5 : 0
    Behavior on wake { enabled: root.motion; NumberAnimation { duration: root.awake ? 320 : 460; easing.type: Easing.OutCubic } }
    Behavior on leanX { enabled: root.motion; NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    Behavior on leanY { enabled: root.motion; NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    readonly property vector4d box: Qt.vector4d(root.width, root.height, root.radius, 0)
    readonly property color glow: ColorUtils.glow(root.tint)
    readonly property color fire: ColorUtils.glow(root.warmth)
    readonly property vector4d rim: Qt.vector4d(root.glow.r, root.glow.g, root.glow.b, root.wake)
    readonly property vector4d warm: Qt.vector4d(root.fire.r, root.fire.g, root.fire.b, 1)
    readonly property vector4d groundColour: Qt.vector4d(root.ground.r, root.ground.g, root.ground.b, 1)
    readonly property vector4d pose: Qt.vector4d(root.centre.x, root.centre.y, root.reach, root.angle)
    readonly property vector4d lean: Qt.vector4d(root.leanX, root.leanY, Math.max(0, root.kinds.indexOf(root.form)), root.kinds.indexOf(root.form) + 1)

    fragmentShader: Qt.resolvedUrl("LightForm.frag.qsb")
}
