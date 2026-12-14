import QtQuick
import "StudioLayout.js" as Layout

// Move a real greeter part without replacing its native anchors, layout or
// authentication behaviour. The original position is retained until edited.
Translate {
    id: offset
    required property Item part
    required property Item canvas
    required property var design
    required property string key

    readonly property point destination: {
        const p = part.parent
        if (!p || !canvas) return Qt.point(0,0)
        const a = part.x, b = part.y
        // Mapping functions are not reactive to ancestor animation on their own.
        for (let ancestor = p; ancestor && ancestor !== canvas; ancestor = ancestor.parent) {
            ancestor.x; ancestor.y; ancestor.width; ancestor.height
            ancestor.scale; ancestor.rotation; ancestor.transformOrigin
        }
        const origin = p.mapToItem(canvas,a,b)
        const target = Qt.point(Layout.position(design[key+"X"],canvas.width,part.width,origin.x),
                                Layout.position(design[key+"Y"],canvas.height,part.height,origin.y))
        const local = p.mapFromItem(canvas,target.x,target.y)
        return Qt.point(local.x-a,local.y-b)
    }
    x: design[key+"X"] === undefined ? 0 : destination.x
    y: design[key+"Y"] === undefined ? 0 : destination.y
}
