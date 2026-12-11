pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common.widgets

// A window-sized frost texture positioned behind a plate. The plate still owns its tint and clipping.
Item {
    id: root
    property bool active: true
    property string wallpaperUrl: ""
    property alias blur: frost.blur
    property alias blurMax: frost.blurMax
    property alias saturation: frost.saturation
    property alias contrast: frost.contrast
    property alias brightness: frost.brightness
    property alias grain: frost.grain
    readonly property bool ready: frost.ready
    WallpaperFrostSource {
        id: frost
        active: root.active
        wallpaperUrl: root.wallpaperUrl
    }
    // Do not instantiate the sampler until the pool's provider exists.
    // Hiding a ShaderEffect alone still lets Qt prepare its null sampler
    // when the material switches and its provider is being replaced.
    Loader {
        anchors.fill: parent
        active: root.ready && frost.texture !== null
        sourceComponent: ShaderEffect {
            property variant source: frost.texture
        }
    }
}
