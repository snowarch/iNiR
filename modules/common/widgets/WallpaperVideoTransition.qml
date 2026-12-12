pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common

// Temporary compositor for the two already-decoded slots. The normal player
// remains the fallback and these textures exist only during a wallpaper swap.
ShaderEffect {
    id: root
    required property string shaderName
    required property Item outgoing
    required property Item incoming
    required property real progress
    property int captureHeight: 0
    property bool liveFrames: true
    property bool outgoingLive: liveFrames
    property bool incomingLive: liveFrames
    signal shaderFailed()
    readonly property size captureSize: captureHeight > 0
        ? Qt.size(Math.max(1, Math.round(width * captureHeight / Math.max(1, height))), captureHeight)
        : Qt.size(0, 0)
    property var source1: fromFrame
    property var source2: toFrame
    property var source: fromFrame
    property var fromImage: fromFrame
    property var toImage: toFrame
    property real time: progress * 2.0
    // pixelate and stripes read the two sides as separate uniforms, as in WallpaperCrossfader.
    property real aspectX: width / Math.max(1, height)
    property real aspectY: 1
    property vector2d aspectRatio: Qt.vector2d(aspectX, aspectY)
    property vector2d origin: Qt.vector2d(0.5, 0.5)
    property vector2d resolution: Qt.vector2d(width, height)
    property color studioSurface: Appearance.colors.colLayer0Base
    property color studioSurfaceVariant: Appearance.colors.colLayer2Base
    property color studioPrimary: Appearance.m3colors.m3primaryContainer
    property color studioSecondary: Appearance.m3colors.m3secondaryContainer
    // Qt reports Uncompiled until its first visible render, and some RHI
    // backends leave that status unchanged. Do not gate the draw on it.
    visible: status !== ShaderEffect.Error
    fragmentShader: Qt.resolvedUrl("wallpaperTransitions/" + shaderName + ".frag.qsb")
    onStatusChanged: if (status === ShaderEffect.Error) {
        console.warn("[WallpaperVideoTransition] Shader failed:", log)
        root.shaderFailed()
    }

    ShaderEffectSource {
        id: fromFrame
        visible: false
        sourceItem: root.outgoing
        textureSize: root.captureSize
        live: root.outgoingLive
        hideSource: root.visible
    }
    ShaderEffectSource {
        id: toFrame
        visible: false
        sourceItem: root.incoming
        textureSize: root.captureSize
        live: root.incomingLive
        hideSource: root.visible
    }
}
