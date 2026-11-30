pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Region {
    id: root
    property Item plate: null
    property bool active: false
    item: active && plate && plate.visible ? plate : null
    readonly property real extent: plate?.implicitSize ?? 0
    readonly property point origin: {
        if (!plate) return Qt.point(0, 0)
        // A corner can move with the bar's auto-hide and its loader.
        let item = plate
        while (item) {
            void item.x; void item.y
            item = item.parent
        }
        return plate.mapToItem(null, 0, 0)
    }
    Region {
        intersection: Intersection.Subtract
        shape: RegionShape.Ellipse
        readonly property real r: root.extent + 0.5
        x: Math.floor(root.origin.x + (root.plate?.isLeft ? root.extent : 0) - r)
        y: Math.floor(root.origin.y + (root.plate?.isTop ? root.extent : 0) - r)
        width: root.active && root.plate && root.plate.visible ? Math.ceil(2 * r) : 0
        height: root.active && root.plate && root.plate.visible ? Math.ceil(2 * r) : 0
    }
}
