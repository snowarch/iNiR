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
    property real grain: 1
    readonly property Item host: root.QsWindow.contentItem ?? null
    readonly property string output: WallpaperListener.getMonitorName(root.screen)
    readonly property string path: Wallpapers.internalPreviewFor(root.output, Wallpapers.desktopWallpaperPath(root.output))
    readonly property bool desktop: !root.wallpaperUrl || root.wallpaperUrl === Wallpapers.stillUrlFor(root.path)
        || root.wallpaperUrl === WallpaperListener.wallpaperUrlForScreen(root.screen)
        || root.wallpaperUrl === Wallpapers.effectiveWallpaperUrl
    readonly property string recipeKey: JSON.stringify(["clear", root.output, root.desktop ? root.path : root.wallpaperUrl, root.live, root.grain])
    readonly property Item leader: root.active ? WallpaperMaterialPool.leader(root) : null
    readonly property var desktopWindow: root.desktop && !Wallpapers.desktopShowsBackdrop ? root.QsWindow.window : null
    readonly property Item desktopLayer: root.desktopWindow?.wallpaperLayer ?? null
    // The full scene may be sampled directly only when it maps exactly to
    // the output. Pan/span still use the existing mapped copy.
    readonly property Item desktopTexture: root.desktopWindow?.wallpaperTexture ?? null
    readonly property bool direct: {
        void root.desktopWindow?.wallpaperLayerRevision
        if (!root.desktopTexture || !root.host
            || Math.abs(root.desktopTexture.width - root.width) >= 0.5
            || Math.abs(root.desktopTexture.height - root.height) >= 0.5) return false
        const at = root.host.mapToItem(root.desktopTexture, 0, 0)
        return Math.abs(at.x) < 0.5 && Math.abs(at.y) < 0.5
    }
    readonly property Item localTexture: (root.direct ? root.desktopTexture : liveCopy.item) ?? renderer.item?.textureItem ?? null
    readonly property bool localReady: root.direct || liveCopy.item !== null || (renderer.item?.ready ?? false)
    readonly property Item texture: root.leader?.localTexture ?? null
    readonly property bool ready: root.active && (root.leader?.localReady ?? false) && root.texture !== null
    width: root.screen?.width ?? 0
    height: root.screen?.height ?? 0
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
    Loader {
        id: renderer
        anchors.fill: parent
        active: root.active && root.leader === root && root.desktopLayer === null && root.width > 0 && root.height > 0
        sourceComponent: EffectiveWallpaperView {
            screen: root.screen
            glyphBackdrop: root.desktop
            stillOverride: root.desktop ? "" : root.wallpaperUrl
            live: root.live
            provideTexture: true
            mipmapped: true
            decodeSize: Qt.size(Math.max(1, Math.round(root.width * root.grain)), Math.max(1, Math.round(root.height * root.grain)))
            decodeFps: 15
        }
    }
    Loader {
        id: liveCopy
        anchors.fill: parent
        active: root.active && root.leader === root && !root.direct && root.desktopLayer !== null && root.width > 0 && root.height > 0
        sourceComponent: ShaderEffectSource {
            id: copy
            sourceItem: root.desktopLayer
            hideSource: false
            mipmap: true
            smooth: true
            live: root.live && Boolean(root.desktopWindow?.wallpaperLayerAnimating)
            textureSize: Qt.size(Math.max(1, Math.round(root.width * root.grain)), Math.max(1, Math.round(root.height * root.grain)))
            sourceRect: {
                const item = root.desktopLayer
                if (!item) return Qt.rect(0, 0, root.width, root.height)
                void item.x; void item.y; void item.width; void item.height
                const pos = root.host.mapToItem(item, 0, 0)
                return Qt.rect(pos.x, pos.y, root.width, root.height)
            }
            onSourceRectChanged: scheduleUpdate()
            Connections {
                target: root.desktopWindow
                ignoreUnknownSignals: true
                function onWallpaperLayerFrameChanged(): void { if (root.live) copy.scheduleUpdate() }
                function onWallpaperLayerRevisionChanged(): void { copy.scheduleUpdate() }
            }
            Connections {
                target: root.desktopLayer
                ignoreUnknownSignals: true
                function onStepped(): void { if (root.live && root.desktopWindow?.wallpaperLayerFrame === undefined) copy.scheduleUpdate() }
            }
            Component.onCompleted: scheduleUpdate()
        }
    }

}
