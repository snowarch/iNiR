pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common.widgets

Item {
    id: root
    property bool active: false
    property var screen: root.QsWindow.window?.screen ?? null
    property string wallpaperUrl: ""
    property bool live: true
    readonly property Item host: root.QsWindow.contentItem ?? null
    readonly property string output: WallpaperListener.getMonitorName(root.screen)
    readonly property string path: Wallpapers.internalPreviewFor(root.output, Wallpapers.desktopWallpaperPath(root.output))
    readonly property bool desktop: !root.wallpaperUrl || root.wallpaperUrl === Wallpapers.stillUrlFor(root.path)
        || root.wallpaperUrl === WallpaperListener.wallpaperUrlForScreen(root.screen)
        || root.wallpaperUrl === Wallpapers.effectiveWallpaperUrl
    readonly property string recipeKey: JSON.stringify(["clear", root.output, root.desktop ? root.path : root.wallpaperUrl, root.live])
    readonly property Item leader: root.active ? WallpaperMaterialPool.leader(root) : null
    readonly property Item localTexture: renderer.item?.textureItem ?? null
    readonly property bool localReady: renderer.item?.ready ?? false
    readonly property Item texture: root.leader?.localTexture ?? null
    readonly property bool ready: root.active && (root.leader?.localReady ?? false) && root.texture !== null
    width: root.screen?.width ?? 0
    height: root.screen?.height ?? 0
    opacity: 0
    function syncRequest(): void {
        if (root.active && root.host) WallpaperMaterialPool.register(root)
        else WallpaperMaterialPool.unregister(root)
    }
    // Provider election can activate another request; defer registry writes out of binding evaluation.
    onActiveChanged: Qt.callLater(root.syncRequest)
    onHostChanged: Qt.callLater(root.syncRequest)
    onRecipeKeyChanged: Qt.callLater(root.syncRequest)
    Component.onCompleted: Qt.callLater(root.syncRequest)
    Component.onDestruction: WallpaperMaterialPool.unregister(root)
    Loader {
        id: renderer
        anchors.fill: parent
        active: root.active && root.leader === root && root.width > 0 && root.height > 0
        sourceComponent: EffectiveWallpaperView {
            screen: root.screen
            glyphBackdrop: root.desktop
            stillOverride: root.desktop ? "" : root.wallpaperUrl
            live: root.live
            provideTexture: true
            mipmapped: true
            decodeSize: Qt.size(Math.round(root.width), Math.round(root.height))
            decodeFps: 15
        }
    }
}
