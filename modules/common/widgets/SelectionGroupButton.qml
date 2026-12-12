import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

GroupButton {
    id: root
    horizontalPadding: Appearance.regaliaEverywhere ? Appearance.regalia.controlPaddingHorizontal : 11
    verticalPadding: Appearance.regaliaEverywhere ? Appearance.regalia.controlPaddingVertical : 6
    bounce: false
    property string buttonIcon
    property string buttonPreviewKind: ""
    // Room for a long name in a wide face too: at 180 the inir style's mono cut "Auto (first available)".
    property real maxTextWidth: Math.round(240 * Appearance.fontSizeScale)
    property bool leftmost: false
    property bool rightmost: false
    property color colTextOverride: "transparent"
    property color colTextToggledOverride: "transparent"
    readonly property bool showZzzPreview: Appearance.zzzEverywhere && buttonPreviewKind.length > 0
    // chosen while the group is off: on GroupButton's neutral plate, in full ink
    readonly property bool held: root.toggled && !root.enabled
    leftRadius: Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
        : Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
        : Appearance.editorialEverywhere
            ? ((toggled || leftmost) ? Appearance.rounding.small : Appearance.rounding.unsharpen)
        : (toggled || leftmost) ? (height / 2) : Appearance.rounding.unsharpenmore
    rightRadius: Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
        : Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
        : Appearance.editorialEverywhere
            ? ((toggled || rightmost) ? Appearance.rounding.small : Appearance.rounding.unsharpen)
        : (toggled || rightmost) ? (height / 2) : Appearance.rounding.unsharpenmore
    Behavior on leftRadius {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
    }
    Behavior on rightRadius {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
    }
    // Unselected keys are the neutral highest container, the chosen one the accent, as in an M3 button group; the
    // secondary container made a whole row of heavy tinted keys.
    // ZZZ: idle segments are NEUTRAL plate, not bright secondary. Under zzz
    // colSecondaryContainer resolves to zzz.secondary (a signal) — using it for
    // the unselected base/hover made every segment glow and the hover glare.
    // Selected state stays the inherited GroupButton sticker (colBackgroundToggled).
    colBackground: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlate
        : Appearance.zzzEverywhere ? ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
        : Appearance.editorialEverywhere ? "transparent"
        : SettingsMaterialPreset.controlColor
    colBackgroundHover: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlateHover
        : Appearance.zzzEverywhere ? Appearance.colors.colLayer1Hover
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCardHover
        : Appearance.editorialEverywhere ? Appearance.editorial.controlHover
        : SettingsMaterialPreset.controlHoverColor
    colBackgroundActive: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlateActive
        : Appearance.zzzEverywhere ? Appearance.colors.colLayer1Active
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCardActive
        : Appearance.auroraEverywhere ? Appearance.aurora.colSubSurfaceActive
        : Appearance.editorialEverywhere ? Appearance.editorial.controlPressed
        : Appearance.colors.colSurfaceContainerHighestActive

    /**
     * Mini screen-top mockup: the tile is a screen, the shape is the bar. Every
     * kind shares one size and one fill (zzz doctrine: separation by fill, no
     * outlines) so only the actual corner geometry differs — hug touches the
     * top edge and rounds downward, float detaches fully rounded, rect bleeds
     * square, card floats narrower with its accent tick.
     */
    component ZzzCornerPreview: Item {
        id: preview
        required property string kind
        implicitWidth: 18
        implicitHeight: 12

        readonly property bool hug: kind === "hug"
        readonly property bool rect: kind === "rect"
        readonly property bool card: kind === "card"
        readonly property color barFill: root.held ? ColorUtils.applyAlpha(Appearance.colors.colOnSurface, 0.6)
            : root.toggled ? ColorUtils.mix(Appearance.zzz.inkOnSticker, Appearance.zzz.sticker, 0.75)
            : ColorUtils.applyAlpha(Appearance.zzz.ink, 0.5)

        Rectangle {
            id: miniBar
            x: preview.card ? 3 : (preview.hug || preview.rect ? 0 : 2)
            y: preview.hug || preview.rect ? 0 : 2
            width: preview.implicitWidth - 2 * x
            height: 7
            color: preview.barFill
            topLeftRadius: preview.hug || preview.rect ? 0 : 3
            topRightRadius: preview.hug || preview.rect ? 0 : 3
            bottomLeftRadius: preview.rect ? 0 : 3
            bottomRightRadius: preview.rect ? 0 : 3
        }

        Rectangle {
            visible: preview.card
            anchors.horizontalCenter: miniBar.horizontalCenter
            y: miniBar.y + miniBar.height + 2
            width: 8
            height: 1.5
            radius: height / 2
            color: preview.barFill
            opacity: 0.7
        }
    }

    contentItem: RowLayout {
        spacing: (root.showZzzPreview || root.buttonIcon?.length > 0) && root.buttonText?.length > 0 ? 4 : 0

        Behavior on spacing {
            enabled: Appearance.animationsEnabled
            animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
        }

        Item {
            id: iconReveal
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: root.showZzzPreview ? cornerPreview.implicitWidth : (root.buttonIcon?.length > 0 ? materialSymbol.implicitWidth : 0)
            implicitHeight: root.showZzzPreview ? cornerPreview.implicitHeight : materialSymbol.implicitHeight
            opacity: root.showZzzPreview || root.buttonIcon?.length > 0 ? 1 : 0
            visible: opacity > 0
            clip: true

            Behavior on implicitWidth {
                enabled: Appearance.animationsEnabled
                animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
            }
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
            }

            Loader {
                id: cornerPreview
                anchors.centerIn: parent
                active: root.showZzzPreview
                sourceComponent: ZzzCornerPreview {
                    kind: root.buttonPreviewKind
                }
            }

            MaterialSymbol {
                id: materialSymbol
                anchors.centerIn: parent
                visible: !root.showZzzPreview
                text: root.buttonIcon
                iconSize: Appearance.font.pixelSize.normal
                color: root.toggled && root.colTextToggledOverride.a > 0 ? root.colTextToggledOverride
                    : !root.toggled && root.colTextOverride.a > 0 ? root.colTextOverride
                    : root.held ? Appearance.colors.colOnSurface
                    : Appearance.regaliaEverywhere
                    ? (root.toggled ? Appearance.regalia.primaryPlateInk : Appearance.regalia.onColor)
                    : Appearance.zzzEverywhere
                        ? (root.toggled ? Appearance.zzz.inkOnSticker : Appearance.zzz.ink)
                        : Appearance.editorialEverywhere
                            ? (root.toggled ? Appearance.editorial.accentInk : Appearance.editorial.accent)
                        : (root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant)
            }
        }

        Item {
            Layout.minimumWidth: 0
            implicitWidth: root.buttonText?.length > 0
                ? Math.min(textItem.implicitWidth, root.maxTextWidth) : 0
            implicitHeight: textMetrics.height // Force height to that of regular text
            opacity: root.buttonText?.length > 0 ? 1 : 0
            visible: opacity > 0

            Behavior on implicitWidth {
                enabled: Appearance.animationsEnabled
                animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
            }
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
            }

            TextMetrics {
                id: textMetrics
                font.family: Appearance.font.family.main
                text: "Abc"
            }

            // Wider than the line it lays out: the metrics' height cuts descenders.
            Item {
                anchors.fill: parent
                anchors.topMargin: -4
                anchors.bottomMargin: -4
                clip: true
                StyledText {
                    id: textItem
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: root.toggled && root.colTextToggledOverride.a > 0 ? root.colTextToggledOverride
                        : !root.toggled && root.colTextOverride.a > 0 ? root.colTextOverride
                        : root.held ? Appearance.colors.colOnSurface
                        : Appearance.regaliaEverywhere
                        ? (root.toggled ? Appearance.regalia.primaryPlateInk : Appearance.regalia.onColor)
                        : Appearance.zzzEverywhere
                            ? (root.toggled ? Appearance.zzz.inkOnSticker : Appearance.zzz.ink)
                            : Appearance.editorialEverywhere
                                ? (root.toggled ? Appearance.editorial.accentInk : Appearance.editorial.ink)
                            : (root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant)
                    text: root.buttonText
                }
            }
        }
    }
}
