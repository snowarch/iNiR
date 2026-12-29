pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications

Scope {
    id: root

    readonly property bool isOpen: ShellUpdates.overlayOpen
    readonly property bool hasUpdate: ShellUpdates.hasUpdate
    property bool detailsOpen: false
    // What was asked for comes into view.
    onDetailsOpenChanged: if (root.detailsOpen) Qt.callLater(() => page.go(fold.y - page.contentY - 8))
    property bool suppressOutsideClose: false

    readonly property bool _zzz: Appearance.zzzEverywhere
    readonly property bool _editorial: Appearance.editorialEverywhere

    // Style-aware tokens (no hardcoded hex fallbacks)
    readonly property color accentColor: root._zzz ? Appearance.zzz.accent
        : root._editorial ? Appearance.editorial.accent
        : Appearance.angelEverywhere ? Appearance.angel.colPrimary
        : Appearance.inirEverywhere ? (Appearance.inir?.colAccent ?? Appearance.colors.colPrimary)
        : Appearance.auroraEverywhere ? (Appearance.aurora?.colAccent ?? Appearance.colors.colPrimary)
        : Appearance.colors.colPrimary

    readonly property color layerColor: root._zzz ? Appearance.zzz.bg0
        : root._editorial ? Appearance.editorial.paper
        : Appearance.angelEverywhere ? Appearance.colors.colLayer0Base
        : Appearance.inirEverywhere ? Appearance.inir.colLayer0
        : Appearance.auroraEverywhere ? (Appearance.aurora?.colSurface ?? Appearance.colors.colLayer0)
        : Appearance.colors.colLayer0

    readonly property color surfaceColor: root._zzz ? Appearance.zzz.bg1
        : root._editorial ? Appearance.editorial.layer(1)
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
        : Appearance.inirEverywhere ? Appearance.inir.colLayer1
        : Appearance.auroraEverywhere ? (Appearance.aurora?.colSubSurface ?? Appearance.colors.colSurfaceContainerLow)
        : Appearance.colors.colSurfaceContainerLow

    readonly property color textColor: root._zzz ? Appearance.zzz.onBg
        : root._editorial ? Appearance.editorial.ink
        : Appearance.angelEverywhere ? Appearance.angel.colText : Appearance.colors.colOnSurface
    readonly property color subtextColor: root._zzz ? Appearance.zzz.ghostInk
        : root._editorial ? Appearance.editorial.muted
        : Appearance.angelEverywhere ? Appearance.angel.colTextSecondary : Appearance.colors.colSubtext
    readonly property color borderColor: root._zzz ? Appearance.zzz.borderColor
        : root._editorial ? Appearance.editorial.rule
        : Appearance.angelEverywhere ? Appearance.angel.colBorder
        : Appearance.inirEverywhere ? Appearance.inir.colBorder
        : Appearance.colors.colLayer0Border

    // Adaptive rounding
    readonly property real cardRadius: root._zzz ? Appearance.zzz.panelRadius
        : root._editorial ? Appearance.editorial.radius
        : Appearance.angelEverywhere ? Appearance.angel.roundingNormal
        : Appearance.inirEverywhere ? Appearance.inir.roundingNormal
        : Appearance.rounding.windowRounding
    readonly property real sectionRadius: root._zzz ? Appearance.zzz.controlRadius
        : root._editorial ? Appearance.rounding.small
        : Appearance.angelEverywhere ? Appearance.angel.roundingSmall
        : Appearance.inirEverywhere ? Appearance.inir.roundingSmall
        : Appearance.rounding.small

    onIsOpenChanged: {
        if (!isOpen) {
            detailsOpen = false
            suppressOutsideClose = false
            return
        }
        suppressOutsideClose = true
        outsideCloseGuard.restart()
    }

    Timer {
        id: outsideCloseGuard
        interval: 220
        repeat: false
        onTriggered: root.suppressOutsideClose = false
    }

    PanelWindow {
        id: window
        visible: root.isOpen
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "quickshell:shellUpdate"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None : root.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Key handler
        Item {
            id: keys
            anchors.fill: parent
            focus: root.isOpen
            Keys.onPressed: function(event) {
                if (!root.isOpen) return
                const page = body.height * 0.8
                switch (event.key) {
                case Qt.Key_Escape: ShellUpdates.closeOverlay(); break
                case Qt.Key_Return:
                case Qt.Key_Enter: ShellUpdates.canUpdate ? ShellUpdates.performUpdate() : ShellUpdates.closeOverlay(); break
                case Qt.Key_Down: body.go(48); break
                case Qt.Key_Up: body.go(-48); break
                case Qt.Key_PageDown:
                case Qt.Key_Space: body.go(page); break
                case Qt.Key_PageUp: body.go(-page); break
                default: return
                }
                event.accepted = true
            }
        }

        // Glassmorphism backdrop
        Item {
            anchors.fill: parent
            visible: root.isOpen

            Image {
                id: wallpaperSource
                anchors.fill: parent
                source: Wallpapers.stillUrlFor(Config.options?.background?.wallpaperPath ?? "")
                fillMode: Image.PreserveAspectCrop
                visible: false
                cache: true
                sourceSize.width: 480
                sourceSize.height: 270
                asynchronous: true
            }

            MultiEffect {
                anchors.fill: parent
                source: wallpaperSource
                blurEnabled: Appearance.effectsEnabled && !Appearance.inirEverywhere
                blur: (Appearance.effectsEnabled && !Appearance.inirEverywhere) ? 1.0 : 0
                blurMax: 64
                blurMultiplier: 1.0
                saturation: (Appearance.effectsEnabled && !Appearance.inirEverywhere) ? 0.2 : 0
                visible: !Appearance.inirEverywhere
                opacity: root.isOpen ? 1 : 0

                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation?.elementMoveEnter?.duration ?? 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves?.emphasizedDecel ?? [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Appearance.inirEverywhere
                    ? ColorUtils.applyAlpha(root.layerColor, 0.95)
                    : ColorUtils.applyAlpha(root.layerColor, 0.85)
                opacity: root.isOpen ? 1 : 0

                Behavior on color {
                    enabled: Appearance.colourFades
                    animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                }
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation?.elementMoveEnter?.duration ?? 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves?.emphasizedDecel ?? [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }
            }
        }

        // Click outside to close
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: mouse => {
                if (root.suppressOutsideClose) {
                    mouse.accepted = false
                    return
                }
                const localPos = mapToItem(card, mouse.x, mouse.y)
                if (localPos.x < 0 || localPos.x > card.width || localPos.y < 0 || localPos.y > card.height) {
                    ShellUpdates.closeOverlay()
                } else {
                    mouse.accepted = false
                }
            }
        }

        StyledRectangularShadow {
            target: card
            radius: card.radius
            visible: Appearance.angelEverywhere || !Appearance.auroraEverywhere
        }

        // Main card
        ZzzPlate {
            anchors.fill: card
            visible: root._zzz
            fillColor: Appearance.colors.colLayer0
            strokeColor: Appearance.zzz.borderColor
            strokeWidth: Appearance.zzz.hairlineThick
            chamfer: Appearance.zzz.cutCorner
        }

        Rectangle {
            id: card
            Keys.forwardTo: [keys]
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 560)
            height: Math.min(parent.height - 48, 640, contentLayout.implicitHeight)

            Behavior on height {
                enabled: Appearance.animationsEnabled
                NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
            }
            color: root._zzz ? "transparent" : root.layerColor
            border.width: root._zzz ? 0 : 1
            border.color: root.borderColor
            radius: root.cardRadius
            clip: true

            Behavior on color {
                enabled: Appearance.colourFades
                animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
            }
            Behavior on border.color {
                enabled: Appearance.colourFades
                animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
            }

            scale: root.isOpen ? 1.0 : 0.95
            opacity: root.isOpen ? 1 : 0

            Behavior on scale {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: root.isOpen ?
                        (Appearance.animation?.elementMoveEnter?.duration ?? 400) :
                        (Appearance.animation?.elementMoveExit?.duration ?? 200)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.isOpen ?
                        (Appearance.animationCurves?.emphasizedDecel ?? [0.05, 0.7, 0.1, 1, 1, 1]) :
                        (Appearance.animationCurves?.emphasizedAccel ?? [0.3, 0, 0.8, 0.15, 1, 1])
                }
            }
            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: root.isOpen ?
                        (Appearance.animation?.elementMoveEnter?.duration ?? 400) :
                        (Appearance.animation?.elementMoveExit?.duration ?? 200)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.isOpen ?
                        (Appearance.animationCurves?.emphasizedDecel ?? [0.05, 0.7, 0.1, 1, 1, 1]) :
                        (Appearance.animationCurves?.emphasizedAccel ?? [0.3, 0, 0.8, 0.15, 1, 1])
                }
            }

            ColumnLayout {
                id: contentLayout
                anchors.fill: parent
                spacing: 0

                // ── What it is ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 24
                    Layout.rightMargin: 16
                    Layout.bottomMargin: 18
                    spacing: 18

                    UpdateMark {
                        visible: !updateMascot.active
                        size: 48
                        ink: root.textColor
                        accent: root.accentColor
                        track: ColorUtils.transparentize(root.textColor, 0.82)
                        progress: ShellUpdates.isUpdating ? progressBar.value : 1
                    }
                    MascotImage {
                        id: updateMascot
                        Layout.preferredWidth: 84
                        Layout.preferredHeight: 84
                        surface: "updates"
                        pose: root.hasUpdate ? "update-ready" : "success-celebrate"
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            text: ShellUpdates.headline
                            elide: Text.ElideRight
                            font {
                                pixelSize: Appearance.font.pixelSize.huge
                                family: root._editorial ? Appearance.editorial.displayFamily : Appearance.font.family.main
                                weight: root._editorial ? Appearance.editorial.titleWeight : Font.DemiBold
                                letterSpacing: root._editorial ? Appearance.editorial.titleTracking * 0.55 : 0
                            }
                            color: root.textColor
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: ShellUpdates.standing
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: root.subtextColor
                        }
                    }

                    RippleButton {
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 36
                        implicitHeight: 36
                        buttonRadius: Appearance.rounding.full
                        Accessible.name: Translation.tr("Close")
                        onClicked: ShellUpdates.closeOverlay()
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "close"
                            iconSize: Appearance.font.pixelSize.larger
                            color: root.subtextColor
                        }
                    }
                }

                // ── What it brings ──
                StyledFlickable {
                    id: body
                    function go(by: real): void { contentY = Math.max(0, Math.min(contentHeight - height, contentY + by)) }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: news.implicitHeight
                    contentHeight: news.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: news
                        x: 24
                        width: body.width - 48
                        spacing: 0

                        Repeater {
                            model: ShellUpdates.notices
                            ColumnLayout {
                                id: notice
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.bottomMargin: 16
                                spacing: 2
                                StyledText {
                                    Layout.fillWidth: true
                                    text: notice.modelData.title
                                    wrapMode: Text.Wrap
                                    font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold }
                                    color: notice.modelData.bad ? Appearance.colors.colError : Appearance.colors.colTertiary
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: notice.modelData.text
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: root.subtextColor
                                }
                            }
                        }

                        StyledText {
                            visible: !root.hasUpdate && ShellUpdates.newsRows.length > 0
                            text: Translation.tr("Recent History")
                            font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold }
                            color: root.textColor
                        }
                        Repeater {
                            model: ShellUpdates.newsRows
                            RowLayout {
                                id: line
                                required property var modelData
                                required property int index
                                readonly property string row: line.modelData.row
                                Layout.fillWidth: true
                                Layout.topMargin: line.index === 0 && root.hasUpdate ? 0 : line.row === "release" ? 22 : line.row === "kind" ? 14 : line.row === "area" ? 10 : 5
                                spacing: 12

                                StyledText {
                                    visible: line.row === "note" && line.modelData.columns
                                    Layout.preferredWidth: 96
                                    Layout.alignment: Qt.AlignTop
                                    text: line.modelData.area ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: root.subtextColor
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: line.modelData.text
                                    wrapMode: Text.Wrap
                                    font {
                                        pixelSize: line.row === "release" ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.small
                                        weight: line.row === "release" || line.row === "area" ? Font.DemiBold : line.row === "kind" ? Font.Medium : Font.Normal
                                    }
                                    color: line.row === "kind" ? root.accentColor : line.row === "summary" ? root.subtextColor : root.textColor
                                }
                            }
                        }

                        // ── The rest, on demand ──
                        RippleButton {
                            id: fold
                            Layout.topMargin: 14
                            Layout.bottomMargin: 8
                            Layout.leftMargin: -10
                            implicitHeight: 32
                            implicitWidth: detailsRow.implicitWidth + 20
                            onClicked: root.detailsOpen = !root.detailsOpen
                            contentItem: Item {
                                RowLayout {
                                    id: detailsRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    StyledText {
                                        text: Translation.tr("Details")
                                        font { pixelSize: Appearance.font.pixelSize.small; weight: Font.Medium }
                                        color: root.subtextColor
                                    }
                                    MaterialSymbol {
                                        text: root.detailsOpen ? "expand_less" : "expand_more"
                                        iconSize: Appearance.font.pixelSize.larger
                                        color: root.subtextColor
                                    }
                                }
                            }
                        }
                        Loader {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 8
                            active: root.detailsOpen
                            visible: active
                            sourceComponent: ColumnLayout {
                                spacing: 6
                                Repeater {
                                    model: ShellUpdates.details()
                                    RowLayout {
                                        id: fact
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 12
                                        StyledText {
                                            Layout.preferredWidth: 128
                                            Layout.alignment: Qt.AlignTop
                                            text: fact.modelData.name
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: root.subtextColor
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: fact.modelData.text
                                            wrapMode: Text.Wrap
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: root.textColor
                                        }
                                        StyledText {
                                            visible: text.length > 0
                                            text: fact.modelData.end ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: root.subtextColor
                                        }
                                    }
                                }
                                DialogButton {
                                    Layout.leftMargin: -14
                                    buttonText: Translation.tr("Copy diagnostics")
                                    onClicked: {
                                        Quickshell.clipboardText = ShellUpdates.getDiagnostics()
                                        buttonText = Translation.tr("Copied")
                                    }
                                }
                            }
                        }
                    }
                }

                // ── What to do ──
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: 24
                    Layout.topMargin: 14
                    Layout.bottomMargin: 20
                    spacing: 10

                    StyledProgressBar {
                        id: progressBar
                        visible: ShellUpdates.isUpdating
                        Layout.fillWidth: true
                        wavy: ShellUpdates.updateProgress > 0 && ShellUpdates.updateProgress < 1
                        value: ShellUpdates.isUpdating ? ShellUpdates.updateProgress : 0
                        highlightColor: root.accentColor
                    }
                    RowLayout {
                        visible: ShellUpdates.isUpdating
                        Layout.fillWidth: true
                        spacing: 8
                        StyledText {
                            text: ShellUpdates.updateStage || Translation.tr("Updating…")
                            font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold }
                            color: root.textColor
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: ShellUpdates.updateDetail
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: root.subtextColor
                        }
                        StyledText {
                            text: ShellUpdates.progressText
                            font { pixelSize: Appearance.font.pixelSize.small; family: Appearance.font.family.numbers }
                            color: root.textColor
                        }
                    }

                    RowLayout {
                        visible: !ShellUpdates.isUpdating
                        Layout.fillWidth: true
                        spacing: 8
                        StyledText {
                            Layout.fillWidth: true
                            text: ShellUpdates.trouble || (root.hasUpdate ? Translation.tr("Your settings and edits stay") : "")
                            wrapMode: Text.Wrap
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: ShellUpdates.trouble.length > 0 ? Appearance.colors.colError : root.subtextColor
                        }
                        DialogButton {
                            buttonText: root.hasUpdate ? Translation.tr("Not now") : Translation.tr("Check for updates")
                            visible: root.hasUpdate || ShellUpdates.available
                            enabled: !ShellUpdates.isChecking
                            onClicked: root.hasUpdate ? ShellUpdates.dismiss() : ShellUpdates.check()
                        }
                        RippleButton {
                            implicitHeight: 36
                            implicitWidth: updateLabel.implicitWidth + 40
                            buttonRadius: root._zzz || root._editorial || Appearance.angelEverywhere || Appearance.inirEverywhere ? root.sectionRadius : Appearance.rounding.full
                            colBackground: root.accentColor
                            colBackgroundHover: ColorUtils.mix(root.accentColor, root.textColor, 0.9)
                            colRipple: ColorUtils.mix(root.accentColor, root.textColor, 0.8)
                            onClicked: ShellUpdates.canUpdate ? ShellUpdates.performUpdate() : ShellUpdates.closeOverlay()
                            contentItem: StyledText {
                                id: updateLabel
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: ShellUpdates.canUpdate ? ShellUpdates.actionLabel : Translation.tr("Close")
                                font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold }
                                color: ColorUtils.ensureReadable(Appearance.colors.colOnPrimary, root.accentColor, 4.5)
                            }
                        }
                    }
                }
            }
        }
    }
}
