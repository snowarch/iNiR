pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import Quickshell

// Instantiated only on a runtime advertising video-frame-relay. Resolve the
// C++ type by module/name so older runtimes can still compile the base tree.
// The two native sinks mirror both sides of a crossfade, including loops.
Item {
    id: root
    property Item provider: null
    property int fillMode: VideoOutput.PreserveAspectCrop
    property int maxFps: 0
    property bool playing: true
    property int presentedSlot: 0
    property real presentedOpacityA: 0
    property real presentedOpacityB: 0
    property string presentedShader: ""
    property real presentedProgress: 1
    readonly property Component relayType: Qt.createComponent("Quickshell", "VideoFrameRelay", Component.PreferSynchronous, root)
    readonly property bool ready: provider !== null && (presentedSlot === 0 ? !!relayA.item?.ready : !!relayB.item?.ready)
    signal frameShown()

    function syncPresentation(force: bool): void {
        if (!root.provider || (!force && !root.playing && root.ready)) return
        root.presentedSlot = root.provider.activeSlot
        root.presentedOpacityA = root.provider.frameOpacityA
        root.presentedOpacityB = root.provider.frameOpacityB
        root.presentedShader = root.provider.frameShader
        root.presentedProgress = root.provider.frameShaderProgress
    }
    onProviderChanged: syncPresentation(true)
    onPlayingChanged: if (root.playing) syncPresentation(true)
    Connections {
        target: root.provider
        function onActiveSlotChanged(): void { root.syncPresentation(false) }
        function onFrameOpacityAChanged(): void { root.syncPresentation(false) }
        function onFrameOpacityBChanged(): void { root.syncPresentation(false) }
        function onFrameShaderChanged(): void { root.syncPresentation(false) }
        function onFrameShaderProgressChanged(): void { root.syncPresentation(false) }
    }

    VideoOutput {
        id: outputA
        anchors.fill: parent
        fillMode: root.fillMode
        opacity: root.presentedOpacityA
        z: root.presentedSlot === 0 ? 1 : 0
        visible: (relayA.item?.ready ?? false) && opacity > 0
    }
    VideoOutput {
        id: outputB
        anchors.fill: parent
        fillMode: root.fillMode
        opacity: root.presentedOpacityB
        z: root.presentedSlot === 1 ? 1 : 0
        visible: (relayB.item?.ready ?? false) && opacity > 0
    }
    Loader {
        id: cinematicLoader
        z: 2
        anchors.fill: parent
        active: root.presentedShader !== "" && (relayA.item?.ready ?? false) && (relayB.item?.ready ?? false)
        sourceComponent: WallpaperVideoTransition {
            shaderName: root.presentedShader || "softWarp"
            outgoing: root.presentedSlot === 0 ? outputB : outputA
            incoming: root.presentedSlot === 0 ? outputA : outputB
            progress: root.presentedProgress
            captureHeight: root.provider?.glyphPlayback ? root.provider._decodeHeight : 0
            liveFrames: root.playing
            onShaderFailed: root.presentedShader = ""
        }
    }
    Loader {
        id: relayA
        sourceComponent: root.relayType
        onLoaded: {
            item.sink = outputA.videoSink
            item.maxFps = Qt.binding(() => root.maxFps)
            item.paused = Qt.binding(() => !root.playing)
            item.source = Qt.binding(() => root.playing || root.presentedOpacityA > 0 ? (root.provider?.frameSinkA ?? null) : null)
        }
    }
    Loader {
        id: relayB
        sourceComponent: root.relayType
        onLoaded: {
            item.sink = outputB.videoSink
            item.maxFps = Qt.binding(() => root.maxFps)
            item.paused = Qt.binding(() => !root.playing)
            item.source = Qt.binding(() => root.playing || root.presentedOpacityB > 0 ? (root.provider?.frameSinkB ?? null) : null)
        }
    }
    Connections {
        target: relayA.item
        function onFrameForwarded(): void { if (root.presentedSlot === 0) root.frameShown() }
    }
    Connections {
        target: relayB.item
        function onFrameForwarded(): void { if (root.presentedSlot === 1) root.frameShown() }
    }
}
