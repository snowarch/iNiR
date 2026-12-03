pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.shared.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "visualizer"

    // Under an iRiS Design that prints this widget (AIRISU), the print is its face; elsewhere it draws itself.
    printPart: "widgetVisualizer"
    printKey: "visualizer"
    // What a print reads: the spectrum, whether it is moving, and its ceiling.
    readonly property var printPoints: cavaProcess.points
    readonly property bool printLive: root._active && cavaProcess.audioSignalActive
    readonly property real printCeiling: cavaProcess.normalizationCeiling
    // What its field (VisualizerField, on its card or in a family's face) draws, and while it moves.
    readonly property bool fieldLive: root.vizType === "organic" ? root.organicPresent : root.printLive
    readonly property var fieldPoints: root.vizType === "organic" && !root.printLive ? root._organicSilentPoints : cavaProcess.points

    visibleWhenLocked: false
    needsColText: true
    resizeMinWidth: 120
    resizeMinHeight: 48

    readonly property string vizType: Config.getNestedValue("background.widgets.visualizer.vizType", "bars")
    readonly property int waveOpacity: Config.getNestedValue("background.widgets.visualizer.waveOpacity", -1)
    readonly property string paletteMode: Config.getNestedValue(
        "background.widgets.visualizer.paletteMode", "cava")
    // Album is artwork-owned, so the shared semantic palette editor is only
    // relevant for the widget semantic color modes.
    semanticPaletteQuickControls: root.paletteMode === "accent"
        || root.paletteMode === "primary"
    readonly property var spectrumPalette: {
        // iRiS draws its widgets from one solved palette; Cava's colours are Material's.
        if (root.paletteMode === "accent" || (root.familyDesign && root.paletteMode === "cava"))
            return [root.widgetAccentVisible, root.widgetAccent2Visible, root.widgetAccent3Visible]
        if (root.paletteMode === "primary")
            return [root.widgetAccent]
        if (root.paletteMode === "album") {
            const colors = albumArtworkQuantizer?.colors ?? []
            if (colors.length > 0)
                return colors
            return [root.widgetAccentVisible, root.widgetAccent2Visible, root.widgetAccent3Visible]
        }
        return CavaTheme.visualizerColors
    }
    readonly property int smoothing: Config.getNestedValue(
        "background.widgets.visualizer.smoothing", 2)
    readonly property string frequencyProfile: Config.getNestedValue(
        "background.widgets.visualizer.frequencyProfile", "flat")
    readonly property real accentStrength: Config.getNestedValue(
        "background.widgets.visualizer.accentStrength", 70) / 100
    readonly property real organicSensitivitySetting: Config.getNestedValue(
        "background.widgets.visualizer.organicSensitivity", 25) / 100
    // Keep the useful low end almost linear, then progressively compress the
    // upper half. The raw 25-200 slider used to multiply deformation linearly,
    // making 100-200 jump far more than the visual control implied.
    readonly property real organicSensitivity: root.organicSensitivitySetting <= 0.4
        ? root.organicSensitivitySetting
        : 0.4 + 0.85 * (1 - Math.exp(-(root.organicSensitivitySetting - 0.4) * 1.4))
    readonly property real organicPulse: Config.getNestedValue(
        "background.widgets.visualizer.organicPulse", 150) / 100
    readonly property real organicCompression: Config.getNestedValue(
        "background.widgets.visualizer.organicCompression", 0) / 100
    readonly property real organicMotionSpeed: Config.getNestedValue(
        "background.widgets.visualizer.organicMotionSpeed", 250) / 100
    readonly property real organicIdleMotion: Config.getNestedValue(
        "background.widgets.visualizer.organicIdleMotion", 18) / 100
    readonly property real organicOpacity: Config.getNestedValue(
        "background.widgets.visualizer.organicOpacity", 100) / 100
    readonly property real organicGlow: Config.getNestedValue(
        "background.widgets.visualizer.organicGlow", 100) / 100
    readonly property real organicCoverSize: Config.getNestedValue(
        "background.widgets.visualizer.organicCoverSize", 51) / 100
    readonly property real organicRange: Config.getNestedValue(
        "background.widgets.visualizer.organicRange", 20) / 100
    // The Organic texture renders larger than the widget so peaks have room.
    // Compensate that overscan when cutting the centre hole: the inner edge
    // should track the artwork itself, not an arbitrary shader-space radius.
    readonly property real organicRenderOverscan: 1.34
    // The original Organic kept roughly 0.075-0.08 radial units of body between
    // the artwork edge and the resting outer contour. Derive the resting radius
    // from the actual cover instead of letting a fixed blob radius make smaller
    // covers look disproportionately thick.
    readonly property real organicBaseRadius: Math.min(0.78,
        root.organicCoverSize / root.organicRenderOverscan + 0.078)
    // Let the Organic body continue underneath the artwork. Matching two
    // antialiased edges exactly leaves a wallpaper-colored seam; underlapping
    // the halo means the cover is always the visual owner of the centre edge.
    readonly property real organicCoverUnderlap: 0.055
    readonly property real organicHollowAmount: Math.max(0, Math.min(1,
        ((root.organicCoverSize - root.organicCoverUnderlap)
            / root.organicRenderOverscan) / 0.565))

    readonly property bool _active: root.visible
        && root.motionActive && MprisController.isPlaying
    readonly property MprisPlayer _activePlayer: MprisController.activePlayer
    readonly property bool organicPresent: root.visible && root.powerActive
        && root.vizType === "organic" && root._activePlayer !== null
    readonly property string _activeArt: organicArtworkResolver.displaySource
    property string organicArt: ""
    property string _organicDisplayedArtIdentity: ""
    property string _organicPendingArt: ""
    property string _organicPendingArtIdentity: ""
    property real organicReveal: 1
    readonly property var _organicSilentPoints: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    function _organicArtIdentity(source: string): string {
        const value = source ?? ""
        let marker = value.indexOf("?inir_art=")
        if (marker < 0)
            marker = value.indexOf("&inir_art=")
        return marker >= 0 ? value.slice(0, marker) : value
    }
    MediaArtworkResolver {
        id: organicArtworkResolver
        sourceUrl: (root.vizType === "organic" || root.paletteMode === "album")
            ? MprisController.effectiveArtUrl(root._activePlayer) : ""
        title: MprisController.titleOf(root._activePlayer) ?? ""
        artist: MprisController.artistOf(root._activePlayer) ?? ""
        album: root._activePlayer?.trackAlbum ?? ""
    }

    ColorQuantizer {
        id: albumArtworkQuantizer
        source: root.paletteMode === "album" ? organicArtworkResolver.displaySource : ""
        depth: 2
        rescaleSize: 24
    }

    on_ActiveArtChanged: {
        const next = root._activeArt
        if (next.length === 0)
            return
        const identity = root._organicArtIdentity(next)
        if (root.organicArt.length === 0) {
            root.organicArt = next
            root._organicDisplayedArtIdentity = identity
            return
        }
        if (identity === root._organicDisplayedArtIdentity) {
            root.organicArt = next
            return
        }
        if (organicArtTransition.running
                && identity === root._organicPendingArtIdentity) {
            root._organicPendingArt = next
            return
        }
        root._organicPendingArt = next
        root._organicPendingArtIdentity = identity
        organicArtTransition.restart()
    }

    SequentialAnimation {
        id: organicArtTransition
        NumberAnimation {
            target: root
            property: "organicReveal"
            to: 0
            duration: Appearance.calcEffectiveDuration(170)
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                root.organicArt = root._organicPendingArt
                root._organicDisplayedArtIdentity = root._organicPendingArtIdentity
            }
        }
        NumberAnimation {
            target: root
            property: "organicReveal"
            to: 1
            duration: Appearance.calcEffectiveDuration(300)
            easing.type: Easing.OutBack
            easing.overshoot: 1.08
        }
    }

    // ── Style tokens ───────────────────────────────────────────
    readonly property real cardRadius: root.widgetCardRadius

    CavaProcess {
        id: cavaProcess
        active: root._active
        sampleCount: Math.max(50,
            Config.getNestedValue("background.widgets.visualizer.barCount", 48))
    }

    // ── Card background ────────────────────────────────────────
    WidgetSurface {
        visible: !root.familyFaced
        widget: root
        id: cardBg
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        surfaceRadius: root.cornerRadiusOverride >= 0 ? root.cornerRadiusOverride : root.cardRadius
        shown: root.backgroundOpacity > 0 || root.borderWidth > 0 || root.effectiveBlur
    }

    // ── Visualizer rendering ─────────────────────────────────────
    // The field and the artwork on top of it move out together (LiveLayer): in their own surface, in their own
    // order, so a still widget does not repaint the whole desktop every frame. The card stays in the host, below.
    Loader {
        anchors.fill: parent
        active: !root.familyFaced
        sourceComponent: Item {
            LiveLayer {
                anchors.fill: parent
                live: root.motionActive && root.fieldLive
                content: vizContent
            }
        }
    }

    Component {
        id: vizContent
        VisualizerField {
            widget: root
            // A visible plate rounds the box, so bars and waves take its corners; bare, they keep the full rect.
            plateRadius: cardBg.shown ? Math.max(0, cardBg.surfaceRadius - root.look.clipInset) : -1
        }
    }
}
