pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.common

// The card itself: a solid, shadowed sheet in the original design, bare over a family's plate.
ClippingRectangle {
    id: body
    property var slot: null
    readonly property bool original: slot?.surface.original ?? false
    radius: (slot?.rounding ?? 26) * (slot?.unit ?? 1)
    color: original ? FamilyStyle.inkOnLight : "transparent"
    layer.enabled: original
    layer.smooth: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: FamilyStyle.shadow
        shadowBlur: 1
        shadowVerticalOffset: 8 * (body.slot?.unit ?? 1)
        autoPaddingEnabled: true
    }
}
