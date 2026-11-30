pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common.widgets

// A list of actual painted plates. Reuse Region objects as delegates come and go.
Region {
    id: root
    property var surfaces: []
    property bool active: true
    property real inset: 1
    property var pool: []
    property Component piece: Component {
        SurfaceBlurRegion {
            inset: root.inset
            active: root.active && (plate?.color?.a ?? 0) > 0
        }
    }
    function sync(): void {
        while (pool.length < surfaces.length) {
            const region = piece.createObject(root)
            regions.push(region)
            pool.push(region)
        }
        for (let i = 0; i < pool.length; i++)
            pool[i].plate = surfaces[i] ?? null
    }
    onSurfacesChanged: sync()
    Component.onCompleted: sync()
}
