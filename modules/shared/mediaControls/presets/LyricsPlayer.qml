pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects as GE
import Quickshell.Services.Mpris
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import qs.services
import qs.modules.shared.mediaControls.components

Item {
    id: root
    property bool motion: true
    property MprisPlayer player: null
    property list<real> visualizerPoints: []
    property real radius: Appearance.zzzEverywhere ? Appearance.zzz.panelRadius : Appearance.angelEverywhere ? Appearance.angel.roundingNormal : Appearance.rounding.normal
    property real screenX: 0
    property real screenY: 0

    PlayerBase {
        id: playerBase
        player: root.player
        positionUpdatesActive: root.motion
    }

    property color themeSourceColor: playerBase.artDominantColor
    property QtObject blendedColors: AdaptedMaterialScheme {
        color: root.themeSourceColor
    }
    readonly property QtObject effectiveColors: Appearance.editorialEverywhere && Appearance.colors
        ? Appearance.colors : root.blendedColors

    readonly property color ink: Appearance.zzzEverywhere ? Appearance.zzz.ink : Appearance.inirEverywhere ? playerBase.inirText : (root.effectiveColors?.colOnLayer0 ?? Appearance.colors.colOnLayer0)
    readonly property color accent: Appearance.zzzEverywhere ? Appearance.zzz.accent
        : Appearance.inirEverywhere ? playerBase.inirPrimary
        : root.themeSourceColor

    readonly property bool compact: card.width < 260
    readonly property real pad: root.compact ? 14 : 20
    readonly property bool tight: root.compact || card.height < 260

    readonly property string vizType: Config.getNestedValue("background.widgets.mediaControls.visualizerType", "wave")
    readonly property string vizPosition: Config.getNestedValue("background.widgets.mediaControls.visualizerPosition", "bottom")

    StyledRectangularShadow {
        target: card
        visible: !Appearance.zzzEverywhere && (Appearance.angelEverywhere || (!Appearance.inirEverywhere && !Appearance.auroraEverywhere))
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: parent.width - Appearance.sizes.elevationMargin
        height: parent.height - Appearance.sizes.elevationMargin
        radius: Appearance.zzzEverywhere ? Appearance.zzz.panelRadius : Appearance.inirEverywhere ? Appearance.inir.roundingNormal : root.radius
        color: Appearance.zzzEverywhere ? Appearance.zzz.paper : Appearance.inirEverywhere ? playerBase.inirLayer1 : (root.effectiveColors?.colLayer0 ?? Appearance.colors.colLayer0)
        border.width: root.vizType === "organic" && root.vizPosition !== "none"
            ? 0 : (Appearance.zzzEverywhere ? Appearance.zzz.borderThick : 0)
        border.color: Appearance.zzzEverywhere ? Appearance.zzz.hairlineStrong : "transparent"
        clip: true

        Behavior on color {
            enabled: Appearance.animationsEnabled
            ColorAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }

        layer.enabled: true
        layer.effect: GE.OpacityMask {
            maskSource: Rectangle {
                width: card.width
                height: card.height
                radius: card.radius
            }
        }

        // No MultiEffect inside this OpacityMask layer: it has crashed the shell.
        Item {
            anchors.fill: parent
            visible: playerBase.displayedArtFilePath !== ""

            StyledImage {
                id: coverImage
                anchors.fill: parent
                source: playerBase.displayedArtFilePath
                fillMode: Image.PreserveAspectCrop
                cache: false
                antialiasing: true
                smooth: true
                sourceSize.width: 72
                sourceSize.height: 72
                opacity: 0.55
            }

            Rectangle {
                anchors.fill: parent
                color: card.color
                opacity: 0.82
            }
        }

        ZzzGraphicPlate {
            anchors.fill: parent
            accentColor: root.effectiveColors?.colPrimary ?? Appearance.zzz.accent
        }

        Item {
            anchors.fill: parent
            anchors.margins: root.pad
            anchors.bottomMargin: pager.shown ? pager.height + 6 : root.pad
            opacity: lyricSheet.hasLyrics ? 0 : 1
            visible: opacity > 0

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Appearance.animation.elementMove.duration
                    easing.type: Appearance.animation.elementMove.type
                    easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                }
            }

            MediaVisualizerOverlay {
                anchors.fill: parent
                edgeHeight: root.compact ? 28 : 42
                visualizerPoints: root.visualizerPoints
                active: playerBase.effectiveIsPlaying
                animate: root.motion
                playerColor: root.themeSourceColor
            }

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: StringUtils.cleanMusicTitle(playerBase.effectiveTitle) || "—"
                    font.pixelSize: root.compact ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.large
                    font.weight: Appearance.zzzEverywhere ? Font.Black : Font.DemiBold
                    font.italic: Appearance.zzzEverywhere
                    color: root.ink
                    animateChange: true
                    animationDistanceX: playerBase.slideDirection * 8
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    visible: text !== ""
                    text: playerBase.effectiveArtist || ""
                    font.pixelSize: root.compact ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                    color: ColorUtils.applyAlpha(root.ink, 0.72)
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: ColorUtils.applyAlpha(root.ink, 0.56)
                    text: LyricsService.status === "loading" || LyricsService.status === "idle" ? Translation.tr("Looking for lyrics")
                        : LyricsService.status === "offline" ? Translation.tr("Lyrics need an internet connection")
                        : Translation.tr("No synced lyrics")
                }
            }
        }

        PlayerLyrics {
            id: lyricSheet
            motion: root.motion
            showPlaceholder: false
            opacity: lyricSheet.hasLyrics ? 1 : 0
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Appearance.animation.elementMove.duration
                    easing.type: Appearance.animation.elementMove.type
                    easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                }
            }
            anchors.fill: parent
            anchors.leftMargin: root.pad
            anchors.rightMargin: root.pad
            anchors.topMargin: root.compact ? root.pad : 24
            anchors.bottomMargin: pager.shown ? pager.height + 6 : (root.compact ? root.pad : 24)
            textAlignment: Text.AlignHCenter
            wholeLines: true
            lineSpacing: root.tight ? 8 : 12
            baseSize: root.tight ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.large
            activeScale: 1.22
            activeColor: Appearance.zzzEverywhere ? (root.effectiveColors?.colPrimary ?? Appearance.zzz.accent) : Appearance.inirEverywhere ? playerBase.inirPrimary : (root.effectiveColors?.colPrimary ?? Appearance.colors.colPrimary)
            textColor: ColorUtils.applyAlpha(root.ink, 0.75)
            indicatorColor: root.effectiveColors?.colPrimaryContainer ?? Appearance.colors.colPrimaryContainer
        }

        PlayerPager {
            id: pager
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            color: root.ink
        }
    }
}
