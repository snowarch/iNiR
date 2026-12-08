pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.modules.common.widgets
import qs.services

Item {
    id: root
    property bool active: false
    property string wallpaperUrl: ""
    property real blur: 1
    property int blurMax: 64
    property real saturation: 0
    property real contrast: 0
    property real brightness: 0
    readonly property Item host: root.QsWindow.contentItem ?? null
    readonly property string recipeKey: JSON.stringify(["frost", clear.recipeKey, root.blur, root.blurMax, root.grain, root.saturation, root.contrast, root.brightness])
    readonly property Item leader: root.active ? WallpaperMaterialPool.leader(root) : null
    readonly property bool direct: root.blur <= 0 && root.saturation === 0 && root.contrast === 0 && root.brightness === 0
    readonly property Item localTexture: root.direct ? clear.texture : frost.item
    readonly property bool localReady: clear.ready && (root.direct || frost.item !== null)
    readonly property bool ready: root.active && (root.leader?.localReady ?? false)
    readonly property Item texture: root.leader?.localTexture ?? null
    property real grain: root.blur >= 0.3 ? 0.25 : 1
    width: clear.width
    height: clear.height
    opacity: 0
    function syncRequest(): void {
        if (root.active && root.host) WallpaperMaterialPool.register(root)
        else WallpaperMaterialPool.unregister(root)
    }
    onActiveChanged: syncTimer.restart()
    onHostChanged: syncTimer.restart()
    onRecipeKeyChanged: syncTimer.restart()
    Component.onCompleted: syncTimer.restart()
    Component.onDestruction: WallpaperMaterialPool.unregister(root)
    Timer {
        id: syncTimer
        interval: 0
        onTriggered: root.syncRequest()
    }
    WallpaperMaterialSource {
        id: clear
        active: root.active && root.leader === root
        wallpaperUrl: root.wallpaperUrl
        grain: Wallpapers.glyphs && root.blur >= 0.3 ? Math.max(0.25, root.grain) : 1
    }
    Loader {
        id: frost
        anchors.fill: parent
        active: clear.ready && !root.direct
        sourceComponent: MultiEffect {
            source: clear.texture
            autoPaddingEnabled: false
            blurEnabled: root.blur > 0
            blur: root.blur
            blurMax: root.blurMax
            saturation: root.saturation
            contrast: root.contrast
            brightness: root.brightness
            layer.enabled: true
            layer.textureSize: Qt.size(Math.max(1, Math.round(root.width * root.grain)), Math.max(1, Math.round(root.height * root.grain)))
            layer.smooth: true
        }
    }
}
