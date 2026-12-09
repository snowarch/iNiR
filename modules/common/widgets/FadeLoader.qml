import QtQuick

import qs.modules.common
import qs.modules.common.widgets

Loader {
    id: root
    property bool shown: true
    // An outgoing delegate may own a custom exit animation. Retain its
    // visual lifetime without keeping the logical control enabled.
    property bool retaining: false
    property bool _animatingOut: false
    opacity: shown || retaining ? 1 : 0
    visible: opacity > 0
    active: shown || retaining || _animatingOut
    enabled: shown && !retaining

    onShownChanged: {
        if (shown)
            _animatingOut = false
        else
            _animatingOut = !retaining && opacity > 0
    }
    onRetainingChanged: if (retaining) _animatingOut = false

    onOpacityChanged: {
        if (!shown && opacity <= 0)
            _animatingOut = false
    }

    Behavior on opacity {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
    }
}
