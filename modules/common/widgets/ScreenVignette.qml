pragma ComponentBehavior: Bound

import QtQuick

// Four static falloffs on the existing output surface. No extra window or input region.
Item {
    id: root
    required property real strength
    readonly property real depth: Math.round(Math.min(width, height) * 0.22)
    readonly property color shade: Qt.alpha("black", Math.max(0, Math.min(1, strength)))
    Repeater {
        model: 4
        Rectangle {
            id: edge
            required property int index
            readonly property bool upright: edge.index % 2 === 1
            width: edge.upright ? root.depth : root.width
            height: edge.upright ? root.height : root.depth
            x: edge.index === 1 ? root.width - width : 0
            y: edge.index === 2 ? root.height - height : 0
            rotation: edge.index === 1 || edge.index === 2 ? 180 : 0
            gradient: Gradient {
                orientation: edge.upright ? Gradient.Horizontal : Gradient.Vertical
                GradientStop { position: 0; color: root.shade }
                GradientStop { position: 0.25; color: Qt.alpha(root.shade, root.shade.a * 0.56) }
                GradientStop { position: 0.5; color: Qt.alpha(root.shade, root.shade.a * 0.25) }
                GradientStop { position: 0.75; color: Qt.alpha(root.shade, root.shade.a * 0.06) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
}
