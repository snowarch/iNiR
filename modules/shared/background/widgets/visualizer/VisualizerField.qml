pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// The visualizer's spectrum as its options set it: bars, a wave, or organic with the cover in its middle. The widget
// draws it on its own card; a family's face draws it on its plate, in its own colours. A LiveLayer's content.
Item {
    id: root

    required property var widget
    property bool drawing: false
    property var colors: root.widget.spectrumPalette
    property color color: root.widget.widgetAccentVisible
    property color coverColor: root.widget.widgetSemanticContainer(root.widget.widgetSurfaceRole)
    property color coverInk: root.widget.widgetSemanticOnContainer(root.widget.widgetSurfaceRole)
    property real inset: root.widget.look.clipInset
    property real plateRadius: -1
    property real topRadius: root.plateRadius
    readonly property bool organic: root.widget.vizType === "organic"
    readonly property color primary: (root.colors ?? []).length > 0 ? root.colors[0] : root.color

    function option(key: string, fallback: var): var { return Config.getNestedValue("background.widgets.visualizer." + key, fallback) }

    AudioVisualizerLayer {
        anchors.fill: parent
        anchors.margins: root.inset
        points: root.widget.fieldPoints
        active: root.widget.fieldLive
        animate: root.widget.motionActive && root.drawing
        visualizerType: root.widget.vizType
        normalizationCeiling: root.widget.printCeiling
        spectrumColors: root.colors
        spectrumColor: root.color
        spectrumOpacity: (root.widget.vizType === "wave"
            ? (root.widget.waveOpacity >= 0 ? root.widget.waveOpacity : (Config.options?.appearance?.cava?.waveOpacity ?? 30))
            : root.option("barOpacity", 100)) / 100
        fillRatio: root.organic ? root.widget.organicRange : root.option("fillRatio", 90) / 100
        barCount: root.option("barCount", 48)
        topLeftRadius: root.organic ? -1 : root.topRadius
        topRightRadius: root.organic ? -1 : root.topRadius
        bottomLeftRadius: root.organic ? -1 : root.plateRadius
        bottomRightRadius: root.organic ? -1 : root.plateRadius
        barSpacing: root.option("barSpacing", 2)
        barMinHeight: root.option("barMinHeight", 1)
        barRadius: root.option("barRadius", 2)
        barsOrigin: root.option("barsOrigin", "bottom")
        smoothing: root.widget.smoothing
        waveMode: root.option("waveMode", "fill")
        lineWidth: root.option("lineWidth", 2)
        edgeInset: root.option("edgeInset", 0)
        edgeSoftness: root.option("edgeSoftness", 28) / 100
        frequencyProfile: root.widget.frequencyProfile
        accentStrength: root.widget.accentStrength
        organicSensitivity: root.widget.organicSensitivity
        organicPulse: root.widget.organicPulse
        organicCompression: root.widget.organicCompression
        organicMotionSpeed: root.widget.organicMotionSpeed
        organicIdleMotion: root.widget.organicIdleMotion
        organicOpacity: root.widget.organicOpacity
        organicGlow: root.widget.organicGlow
        organicOverscan: root.widget.organicRenderOverscan
        organicBaseRadius: root.widget.organicBaseRadius
        organicHollowAmount: root.widget.organicHollowAmount
    }

    Item {
        id: organicCluster
        anchors.fill: parent
        anchors.margins: Math.round(4 * root.widget.scaleFactor)
        visible: root.organic

        ClippingRectangle {
            id: organicArtwork
            readonly property real span: Math.min(organicCluster.width, organicCluster.height)

            width: Math.round(span * root.widget.organicCoverSize)
            height: width
            anchors.centerIn: parent
            visible: root.widget.organicPresent
            scale: 0.70 + root.widget.organicReveal * 0.30
            opacity: 0.18 + root.widget.organicReveal * 0.82
            radius: width * 0.36
            color: root.coverColor
            border.width: Math.max(1, Math.round(root.widget.scaleFactor))
            border.color: ColorUtils.applyAlpha(root.primary, 0.34)

            StyledImage {
                anchors.fill: parent
                source: root.widget.organicArt
                sourceSize: Qt.size(Math.max(128, Math.ceil(width * 2)), Math.max(128, Math.ceil(height * 2)))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                retainWhileLoading: true
                cache: true
                smooth: true
                mipmap: true
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.widget.organicArt.length === 0
                text: "music_note"
                fill: 1
                iconSize: Math.round(organicArtwork.width * 0.34)
                color: root.coverInk
            }
        }
    }
}
