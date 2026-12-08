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
    // Compatibility with older installed families. Region already transforms
    // its local corner radii with the full ancestor scale.
    property real scaleFactor: plate?.scale ?? 1

    // A plate flush with the screen or with a hug corner takes inset 0: an inset there is an unblurred seam. Its
    // rounded corners still keep a pixel under the paint, through a wider radius instead of a smaller rectangle.
    function corner(value: real): int {
        const r = Math.min(value >= 0 ? value : plateRadius, (plate?.width ?? 0) / 2, (plate?.height ?? 0) / 2)
        return r <= 0 ? 0 : Math.max(0, Math.floor(r - inset + Math.max(0, 1 - inset)))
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
