pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Wayland background-effect accepts integer regions, unlike the antialiased
// scene graph. Keep the binary boundary under the painted edge (as iRiS does).
// The item follows the plate and every ancestor transform via Region.item.
Region {
    id: root
    property Item plate: null
    property bool active: false
    property real inset: 1
    property real plateRadius: plate?.radius ?? 0
    property real scaleFactor: plate?.scale ?? 1

    function corner(value: real): int {
        return Math.max(0, Math.floor((Math.min(value >= 0 ? value : plateRadius, (plate?.width ?? 0) / 2,
            (plate?.height ?? 0) / 2) - inset) * scaleFactor))
    }
    property Item inner: Item {
        parent: root.plate
        anchors.fill: parent
        anchors.margins: root.inset
        visible: false
    }
    item: root.active && root.plate && root.plate.visible && inner.width > 0 && inner.height > 0
        ? inner : null
    radius: root.corner(root.plateRadius)
    topLeftRadius: root.corner(root.plate?.topLeftRadius ?? root.plateRadius)
    topRightRadius: root.corner(root.plate?.topRightRadius ?? root.plateRadius)
    bottomLeftRadius: root.corner(root.plate?.bottomLeftRadius ?? root.plateRadius)
    bottomRightRadius: root.corner(root.plate?.bottomRightRadius ?? root.plateRadius)
}
