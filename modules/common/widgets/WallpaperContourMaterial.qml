pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Layer effect for a concave silhouette: sample the window's shared frost and keep its antialiased coverage.
ShaderEffect {
    id: root
    property var source
    required property Item wallpaper
    property color tint: "transparent"
    property point origin: Qt.point(0, 0)
    readonly property size outputSize: Qt.size(root.QsWindow.window?.screen?.width ?? 1, root.QsWindow.window?.screen?.height ?? 1)
    readonly property vector4d place: Qt.vector4d(root.origin.x, root.origin.y, root.outputSize.width, root.outputSize.height)
    readonly property size box: Qt.size(root.width, root.height)
    fragmentShader: Qt.resolvedUrl("WallpaperContourMaterial.frag.qsb")
}
