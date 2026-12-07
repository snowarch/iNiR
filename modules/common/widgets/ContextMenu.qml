pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Loader {
    id: root

    property var model: []
    property Item anchorItem: parent
    property real padding: 4
    property bool noSmoothClosing: false
    property bool closeOnFocusLost: true
    property bool closeOnHoverLost: true
    property bool closeOnHoverLostAfterEntered: false
    property int closeOnHoverLostDelay: 500  // ms before closing when hover lost (waffle uses 500)
    property bool anchorHovered: false
    property bool closeOnOutsideClick: false
    property var anchorRect: null
    property var popupAdjustment: null
    property bool scaleContent: Appearance.motion.popupReveal.enableScale
    property bool fadeContent: Appearance.motion.popupReveal.enableFade
    property real revealDistance: -1
    property int enterDuration: Appearance.animation.elementMoveEnter.duration
    property int exitDuration: Appearance.animation.elementMoveExit.duration
    property real visualMargin: 8
    property bool popupAbove: true  // true = popup appears above anchor, false = below
    property int popupSide: 0  // For horizontal popup: Edges.Left or Edges.Right, 0 = vertical
    property real ambientShadowWidth: 1
    readonly property bool hasIcons: model.some(item => item.iconName !== undefined && item.iconName !== "")

    function close(): void {
        if (item) item.close();
        else root.active = false;
    }

    function requestOpen(): void {
        if (GlobalStates.activeContextMenu && GlobalStates.activeContextMenu !== root)
            GlobalStates.activeContextMenu.active = false
        root.active = true
    }

    function activateAction(action): void {
        if (!root.active || root.item?.closing) return;
        root.close();
        if (action) action();
    }

    function updateAnchor(): void {
        item?.anchor.updateAnchor();
    }

    active: false
    visible: active

    onActiveChanged: {
        if (active) {
            GlobalStates.activeContextMenu = root
            GlobalStates.activeContextMenuCount++
        } else {
            if (GlobalStates.activeContextMenu === root)
                GlobalStates.activeContextMenu = null
            GlobalStates.activeContextMenuCount--
        }
    }

    sourceComponent: PopupWindow {
        id: popupWindow
        visible: true
        grabFocus: false
        property bool closing: false
        property bool popupWasHovered: false

        // Keep the Loader's logical state in sync when the compositor dismisses
        // the xdg-popup because its grab/focus was lost. Without this, Niri can
        // close the backing popup while the ContextMenu remains logically active.
        onClosed: {
            if (root.active)
                root.active = false
        }

        // Keep the Niri click surface below the popup content, matching the
        // SysTrayMenu stacking order so outside clicks close without blocking buttons.
        PanelWindow {
            id: clickOutsideBackdrop
            visible: CompositorService.isNiri && popupWindow.visible
                && (root.closeOnFocusLost || root.closeOnOutsideClick)
            screen: popupWindow.screen
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:contextMenuBackdrop"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }

        // A layer-anchored xdg-popup on Niri does not acquire seat keyboard
        // focus just by setting Qt.Popup. Keep pointer placement and outside
        // dismissal independent of an input-transparent keyboard surface.
        PanelWindow {
            visible: CompositorService.isNiri && popupWindow.visible
            screen: popupWindow.screen
            color: "transparent"
            implicitWidth: 1
            implicitHeight: 1
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; left: true }
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:contextMenuKeyboard"
            WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: event => {
                    event.accepted = true
                    root.close()
                }
            }
        }

        Component.onCompleted: {
            realContent.shown = true;
            Qt.callLater(() => keyHandler.forceActiveFocus());
            openAnim.start();
        }

        Item {
            id: keyHandler
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.close();
                    event.accepted = true;
                }
            }
        }

        anchor {
            adjustment: root.popupAdjustment ?? ((root.popupSide !== 0)
                ? (PopupAdjustment.ResizeX | PopupAdjustment.SlideY)
                : (PopupAdjustment.ResizeY | PopupAdjustment.SlideX))
            item: root.anchorItem
            rect.x: Number(root.anchorRect?.x ?? 0)
            rect.y: Number(root.anchorRect?.y ?? 0)
            rect.width: Number(root.anchorRect?.width ?? (root.anchorItem?.width ?? 0))
            rect.height: Number(root.anchorRect?.height ?? (root.anchorItem?.height ?? 0))
            gravity: root.popupSide !== 0 
                ? root.popupSide 
                : (root.popupAbove ? Edges.Top : Edges.Bottom)
            edges: root.popupSide !== 0 
                ? root.popupSide 
                : (root.popupAbove ? Edges.Top : Edges.Bottom)
        }

        Timer {
            id: closeTimer
            interval: root.closeOnHoverLostDelay
            running: root.closeOnHoverLost
                && popupWindow.visible
                && !popupWindow.popupContainsMouse
                && !root.anchorHovered
                && (!root.closeOnHoverLostAfterEntered || popupWindow.popupWasHovered)
            onTriggered: root.close()
        }

        function close(): void {
            if (root.noSmoothClosing || !Appearance.animationsEnabled) {
                root.active = false;
            } else {
                popupWindow.closing = true;
                realContent.shown = false;
                closeAnim.start();
            }
        }

        implicitWidth: realContent.implicitWidth + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
        implicitHeight: realContent.implicitHeight + (root.ambientShadowWidth * 2) + (root.visualMargin * 2)
        mask: Region {
            item: realContent
        }

        readonly property real settledMargin: root.ambientShadowWidth + root.visualMargin
        readonly property real hiddenMargin: root.revealDistance >= 0
            ? settledMargin - root.revealDistance
            : (isHorizontalPopup ? -implicitWidth : -implicitHeight)
        // Cookie fades in at its final geometry. Sliding an overshooting spring
        // inside this fixed PopupWindow clipped the face and temporarily split
        // visual rows from their pointer regions.
        property real sourceEdgeMargin: Appearance.cookieEverywhere && root.revealDistance < 0
            ? settledMargin : hiddenMargin
        readonly property bool isHorizontalPopup: root.popupSide !== 0
        readonly property bool isLeftSide: root.popupSide === Edges.Left

        PropertyAnimation {
            id: openAnim
            target: popupWindow
            property: "sourceEdgeMargin"
            to: popupWindow.settledMargin
            duration: root.enterDuration
            easing.type: Appearance.animation.elementMoveEnter.type
            easing.bezierCurve: Appearance.motion.popupReveal.enterBezierCurve
        }
        SequentialAnimation {
            id: closeAnim
            PropertyAnimation {
                target: popupWindow
                property: "sourceEdgeMargin"
                to: popupWindow.hiddenMargin
                duration: root.exitDuration
                easing.type: Appearance.animation.elementMoveExit.type
                easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
            }
            ScriptAction {
                script: root.active = false
            }
        }

        color: "transparent"

        // Blurred by the compositor where panels are (Niri); elsewhere the plate carries the wallpaper glass.
        readonly property bool nativeBlurActive: !Appearance.regaliaEverywhere
            && !(Appearance.zzzEverywhere && !Appearance.zzz.round)
            && Appearance.useCompositorBlur("panels", Appearance.blurTopology.roundedRectangle)
        property SurfaceBlurRegion nativeBlurRegion: SurfaceBlurRegion {
            plate: realContent
            active: popupWindow.nativeBlurActive && realContent.opacity > 0.01
        }
        BackgroundEffect.blurRegion: CompositorService.blurRegions && nativeBlurActive
            ? nativeBlurRegion : null

        StyledRectangularShadow {
            target: realContent
        }

        GlassBackground {
            id: realContent
            z: 1
            property bool shown: false
            anchors {
                // Vertical popup (above/below)
                left: !popupWindow.isHorizontalPopup ? parent.left : (popupWindow.isLeftSide ? undefined : parent.left)
                right: !popupWindow.isHorizontalPopup ? parent.right : (popupWindow.isLeftSide ? parent.right : undefined)
                top: !popupWindow.isHorizontalPopup ? (root.popupAbove ? undefined : parent.top) : parent.top
                bottom: !popupWindow.isHorizontalPopup ? (root.popupAbove ? parent.bottom : undefined) : parent.bottom

                margins: root.ambientShadowWidth + root.visualMargin
                bottomMargin: !popupWindow.isHorizontalPopup && root.popupAbove ? popupWindow.sourceEdgeMargin : (root.ambientShadowWidth + root.visualMargin)
                topMargin: !popupWindow.isHorizontalPopup && !root.popupAbove ? popupWindow.sourceEdgeMargin : (root.ambientShadowWidth + root.visualMargin)
                leftMargin: popupWindow.isHorizontalPopup && !popupWindow.isLeftSide ? popupWindow.sourceEdgeMargin : (root.ambientShadowWidth + root.visualMargin)
                rightMargin: popupWindow.isHorizontalPopup && popupWindow.isLeftSide ? popupWindow.sourceEdgeMargin : (root.ambientShadowWidth + root.visualMargin)
            }
            // The panel's own layer, so a menu reads as part of the bar or dock it opens from.
            followWindow: true
            compositorBacked: popupWindow.nativeBlurActive
            fallbackColor: Appearance.regaliaEverywhere ? "transparent"
                : Appearance.editorialEverywhere || Appearance.cookieEverywhere || Appearance.zzzEverywhere ? Appearance.colors.colSurfaceContainer
                : Appearance.auroraEverywhere && popupWindow.nativeBlurActive ? ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.46)
                : Appearance.colors.colLayer0
            inirColor: Appearance.inir.colLayer1
            auroraTransparency: Appearance.aurora.popupTransparentize
            radius: Appearance.angelEverywhere ? Appearance.angel.roundingNormal
                : Appearance.inirEverywhere ? Appearance.inir.roundingNormal
                : Appearance.rounding.normal
            border.width: Appearance.regaliaEverywhere ? 0 : 1
            border.color: Appearance.editorialEverywhere ? Appearance.editorial.rule : Appearance.regaliaEverywhere ? "transparent"
                        : Appearance.angelEverywhere ? Appearance.angel.colBorder
                        : Appearance.inirEverywhere ? Appearance.inir.colBorder
                        : Appearance.auroraEverywhere
                            ? Appearance.aurora.colTooltipBorder
                            : Appearance.colors.colSurfaceContainerHighest

            RegaliaPlate {
                anchors.fill: parent
                z: -1
                visible: Appearance.regaliaEverywhere
                fillColor: Appearance.regalia.bg2
                radius: realContent.radius
                inset: Appearance.regalia.surfaceInset
                elevated: true
            }
            opacity: root.fadeContent ? (shown ? 1 : 0) : 1
            scale: shown ? 1
                : (root.scaleContent
                    ? Appearance.motion.popupReveal.closedScale
                    : 1)
            transformOrigin: popupWindow.isHorizontalPopup
                ? (popupWindow.isLeftSide ? Item.Left : Item.Right)
                : (root.popupAbove ? Item.Bottom : Item.Top)

            readonly property real rowInset: root.padding
            implicitWidth: menuColumn.implicitWidth + (realContent.rowInset * 2)
            implicitHeight: menuColumn.implicitHeight + (realContent.rowInset * 2)

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                animation: NumberAnimation {
                    duration: popupWindow.closing
                        ? root.exitDuration
                        : root.enterDuration
                    easing.type: popupWindow.closing
                        ? Appearance.animation.elementMoveExit.type
                        : Appearance.animation.elementMoveEnter.type
                    easing.bezierCurve: popupWindow.closing
                        ? Appearance.animation.elementMoveExit.bezierCurve
                        : Appearance.motion.popupReveal.enterBezierCurve
                }
            }

            Behavior on scale {
                enabled: Appearance.animationsEnabled && root.scaleContent
                animation: NumberAnimation {
                    duration: popupWindow.closing
                        ? root.exitDuration
                        : root.enterDuration
                    easing.type: popupWindow.closing
                        ? Appearance.animation.elementMoveExit.type
                        : Appearance.animation.elementMoveEnter.type
                    easing.bezierCurve: popupWindow.closing
                        ? Appearance.animation.elementMoveExit.bezierCurve
                        : Appearance.motion.popupReveal.enterBezierCurve
                }
            }

            ColumnLayout {
                id: menuColumn
                anchors.centerIn: parent
                spacing: 0

                Repeater {
                    model: root.model
                    delegate: DelegateChooser {
                        role: "type"
                        DelegateChoice {
                            roleValue: "separator"
                            Rectangle {
                                Layout.topMargin: Appearance.editorialEverywhere ? 5 : 2
                                Layout.bottomMargin: Appearance.editorialEverywhere ? 5 : 2
                                Layout.leftMargin: Appearance.editorialEverywhere ? 10 : 0
                                Layout.rightMargin: Appearance.editorialEverywhere ? 10 : 0
                                Layout.fillWidth: true
                                implicitHeight: 1
                                color: Appearance.editorialEverywhere ? Appearance.editorial.rule
                                    : Appearance.angelEverywhere ? Appearance.angel.colBorderSubtle
                                    : Appearance.inirEverywhere ? Appearance.inir.colBorderSubtle
                                    : Appearance.colors.colOutlineVariant
                            }
                        }
                        DelegateChoice {
                            roleValue: undefined
                            RippleButton {
                                id: menuBtn
                                Layout.fillWidth: true

                                required property var modelData
                                enabled: modelData.enabled !== false
                                opacity: enabled ? 1 : 0.45
                                buttonHovered: enabled && menuHover.hovered

                                implicitWidth: Math.max(140, menuRow.implicitWidth
                                    + (Appearance.regaliaEverywhere ? Appearance.regalia.controlPaddingHorizontal * 2 : 20))
                                implicitHeight: Appearance.regaliaEverywhere ? Appearance.regalia.compactControlHeight : 32
                                buttonRadius: Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
                                    : Appearance.angelEverywhere ? Appearance.angel.roundingSmall
                                    : Appearance.inirEverywhere ? Appearance.inir.roundingSmall
                                    : Appearance.rounding.small
                                colBackground: "transparent"
                                colBackgroundHover: Appearance.regaliaEverywhere
                                    ? Appearance.regalia.controlPlateHover
                                    : Appearance.angelEverywhere
                                        ? Appearance.angel.colGlassPopupHover
                                        : Appearance.inirEverywhere
                                            ? Appearance.inir.colLayer2Hover
                                            : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85)
                                colRipple: Appearance.regaliaEverywhere
                                    ? Appearance.regalia.controlPlateActive
                                    : Appearance.angelEverywhere
                                        ? Appearance.angel.colGlassPopupActive
                                        : Appearance.inirEverywhere
                                            ? Appearance.inir.colLayer2Active
                                            : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)

                                onClicked: {
                                    if (!enabled) return;
                                    // Leave the clicked delegate's event handler before
                                    // closing its Loader. Actions may also destroy the owner.
                                    Qt.callLater(root.activateAction, modelData.action);
                                }

                                HoverHandler {
                                    id: menuHover
                                }

                                contentItem: RowLayout {
                                    id: menuRow
                                    anchors.fill: parent
                                    anchors.leftMargin: Appearance.regaliaEverywhere
                                        ? Appearance.regalia.controlPaddingHorizontal : 8
                                    anchors.rightMargin: anchors.leftMargin
                                    spacing: Appearance.regaliaEverywhere ? Appearance.regalia.controlGap : 8

                                    Loader {
                                        active: root.hasIcons
                                        visible: active
                                        Layout.alignment: Qt.AlignVCenter

                                        sourceComponent: menuBtn.modelData.monochromeIcon === true ? materialIconComp : iconImageComp

                                        Component {
                                            id: materialIconComp
                                            MaterialSymbol {
                                                text: menuBtn.modelData.iconName ?? ""
                                                iconSize: Appearance.font.pixelSize.normal
                                                color: Appearance.angelEverywhere ? Appearance.angel.colText
                                                    : Appearance.inirEverywhere ? Appearance.inir.colText : Appearance.colors.colOnSurface
                                            }
                                        }

                                        Component {
                                            id: iconImageComp
                                            IconImage {
                                                source: Quickshell.iconPath(menuBtn.modelData.iconName ?? "", "application-x-executable")
                                                implicitSize: Appearance.font.pixelSize.normal
                                            }
                                        }
                                    }

                                    StyledText {
                                        text: menuBtn.modelData.text ?? ""
                                        color: Appearance.angelEverywhere ? Appearance.angel.colText
                                            : Appearance.inirEverywhere ? Appearance.inir.colText : Appearance.colors.colOnSurface
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        HoverHandler {
            id: popupHoverHandler
            onHoveredChanged: if (hovered) popupWindow.popupWasHovered = true
        }
        readonly property bool popupContainsMouse: popupHoverHandler.hovered

    }
}
