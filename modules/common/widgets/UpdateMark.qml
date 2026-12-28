import QtQuick
import QtQuick.Shapes

// iNiR's mark with its diagonal lit from the top down to `progress`, as the terminal draws an update.
Item {
    id: root

    property real size: 48
    property color ink
    property color accent
    property color track
    property real progress: 1
    readonly property real unit: root.size / 4
    readonly property real lit: root.size * Math.max(0, Math.min(1, root.progress))

    implicitWidth: root.size
    implicitHeight: root.size

    Rectangle { width: root.unit; height: root.size; color: root.ink }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.track
            PathLine { x: root.unit; y: 0 }
            PathLine { x: root.size; y: root.size }
            PathLine { x: root.size - root.unit; y: root.size }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: root.lit > 0 ? root.accent : "transparent"
            PathLine { x: root.unit; y: 0 }
            PathLine { x: root.unit + root.lit * 0.75; y: root.lit }
            PathLine { x: root.lit * 0.75; y: root.lit }
        }
    }
    Rectangle { x: root.size - root.unit; width: root.unit; height: root.unit; color: root.ink }
    Rectangle { x: root.size - root.unit; y: root.size * 0.37; width: root.unit; height: root.size - y; color: root.ink }
}
