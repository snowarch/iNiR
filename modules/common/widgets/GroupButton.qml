pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Material 3 button with expressive bounciness. 
 * See https://m3.material.io/components/button-groups/overview
 */
Button {
    id: root
    property bool toggled
    property string buttonText
    property real buttonRadius: Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
        : (Appearance?.rounding?.small ?? 8)
    property real buttonRadiusPressed: Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
        : (Appearance?.rounding?.small ?? 6)
    property var downAction // When left clicking (down)
    property var releaseAction // When left clicking (release)
    property var altAction // When right clicking
    property var middleClickAction // When middle clicking
    property bool bounce: !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
    // Cookie Shapes: an organic face costs a Canvas, and a segmented group needs
    // its members to share one continuous silhouette. Standalone semantic
    // controls opt in; grouped ones stay rectangular on purpose.
    property bool cookieMorphing: false
    property real baseWidth: contentItem.implicitWidth + horizontalPadding * 2
    property real baseHeight: Appearance.regaliaEverywhere
        ? Math.max(Appearance.regalia.compactControlHeight, contentItem.implicitHeight + verticalPadding * 2)
        : contentItem.implicitHeight + verticalPadding * 2
    property bool enableImplicitWidthAnimation: true
    property bool enableImplicitHeightAnimation: true
    property real clickedWidth: baseWidth + (isAtSide ? 10 : 20)
    property real clickedHeight: baseHeight
    property var parentGroup: root.parent
    property int indexInParent: parentGroup?.children.indexOf(root) ?? -1
    property int clickIndex: parentGroup?.clickIndex ?? -1
    property bool isAtSide: indexInParent === 0 || indexInParent === (parentGroup?.childrenCount - 1)

    // Bounce stretch only while a press is active. With clickIndex at the idle
    // value -1 the raw interval test also matched the first child, permanently
    // stretching it and starving its siblings (disproportionate quick controls).
    property bool clickStretch: root.clickIndex >= 0
        && (root.clickIndex - 1 <= root.indexInParent && root.indexInParent <= root.clickIndex + 1)
    Layout.fillWidth: root.clickStretch
    Layout.fillHeight: root.clickStretch
    implicitWidth: (root.down && bounce) ? clickedWidth : baseWidth
    implicitHeight: (root.down && bounce) ? clickedHeight : baseHeight

    property color colBackground: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlate
        : (ColorUtils.transparentize(colBackgroundHover, 1) || "transparent")
    property color colBackgroundHover: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlateHover : Appearance.colors.colLayer1Hover
    property color colBackgroundActive: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlateActive : Appearance.colors.colLayer1Active
    property color colBackgroundToggled: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlate
        : Appearance.zzzEverywhere ? Appearance.zzz.sticker : Appearance.colors.colPrimary
    property color colBackgroundToggledHover: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlateHover : Appearance.colors.colPrimaryHover
    property color colBackgroundToggledActive: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlateActive : Appearance.colors.colPrimaryActive

    // Disabled, the chosen one is held on a raised neutral plate: a primary fill under the group's dimming read as a
    // smear (Bar › Corner style while the bar isn't Classic, 11-03), the value still has to read.
    property color colBackgroundToggledDisabled: ColorUtils.mix(Appearance.colors.colSurfaceContainerHighest, Appearance.colors.colOnSurface, 0.78)

    property real radius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property real leftRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property real rightRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property color color: root.enabled ? (root.toggled ? 
        (root.down ? colBackgroundToggledActive : 
            root.hovered ? colBackgroundToggledHover : 
            colBackgroundToggled) :
        (root.down ? colBackgroundActive : 
            root.hovered ? colBackgroundHover : 
            colBackground)) : (root.toggled ? colBackgroundToggledDisabled : colBackground)

    onDownChanged: {
        if (root.down) {
            if (root.parent.clickIndex !== undefined) {
                root.parent.clickIndex = parent.children.indexOf(root)
            }
        }
    }

    Behavior on implicitWidth {
        enabled: root.enableImplicitWidthAnimation
        animation: NumberAnimation { duration: Appearance.animation.clickBounce.duration; easing.type: Appearance.animation.clickBounce.type; easing.bezierCurve: Appearance.animation.clickBounce.bezierCurve }
    }

    Behavior on implicitHeight {
        enabled: root.enableImplicitHeightAnimation
        animation: NumberAnimation { duration: Appearance.animation.clickBounce.duration; easing.type: Appearance.animation.clickBounce.type; easing.bezierCurve: Appearance.animation.clickBounce.bezierCurve }
    }

    Behavior on leftRadius {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
    }
    Behavior on rightRadius {
        enabled: Appearance.animationsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
    }

    // TapHandler for right-click (altAction) - works better with Button control
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: {
            if (root.altAction) root.altAction();
        }
    }

    // TapHandler for middle-click
    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: {
            if (root.middleClickAction) root.middleClickAction();
        }
    }

    // TapHandler for long-press (also triggers altAction)
    TapHandler {
        acceptedButtons: Qt.LeftButton
        longPressThreshold: 0.5
        onLongPressed: {
            if (root.altAction) root.altAction();
        }
    }

    // Space presses a focused button past the MouseArea: what a press does still runs, the click follows on release
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Space && !event.isAutoRepeat && root.downAction)
            root.downAction()
    }

    // MouseArea only for cursor shape and left-click handling
    property alias mouseArea: buttonMouseArea
    // Keyboard focus, M3's focus ring (RippleButton has the recipe): 3 px of secondary 2 px outside the shape. A group
    // that is one Tab stop says which of its buttons wears it.
    property bool focusRingShown: root.visualFocus
    Rectangle {
        readonly property real out: 5
        visible: root.focusRingShown && !Appearance.editorialEverywhere && !Appearance.regaliaEverywhere
            && !(Appearance.cookieEverywhere && root.cookieMorphing)
        z: 2
        x: -out
        y: -out
        width: root.width + 2 * out
        height: root.height + 2 * out
        color: "transparent"
        border.width: 3
        border.color: Appearance.colors.colSecondary
        topLeftRadius: root.leftRadius + out
        bottomLeftRadius: root.leftRadius + out
        topRightRadius: root.rightRadius + out
        bottomRightRadius: root.rightRadius + out
    }

    MouseArea {
        id: buttonMouseArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onPressed: (event) => { 
            root.down = true
            if (root.downAction) root.downAction();
        }
        onReleased: (event) => {
            root.down = false
            if (root.releaseAction) root.releaseAction();
        }
        onClicked: (event) => {
            root.clicked()
        }
        onCanceled: (event) => {
            root.down = false
        }
    }


    background: Rectangle {
        id: buttonBackground
        readonly property bool cookieFace: Appearance.cookieEverywhere && root.cookieMorphing
        topLeftRadius: root.leftRadius
        topRightRadius: root.rightRadius
        bottomLeftRadius: root.leftRadius
        bottomRightRadius: root.rightRadius
        implicitHeight: 50

        color: buttonBackground.cookieFace || Appearance.regaliaEverywhere
            ? "transparent" : root.color
        border.width: Appearance.editorialEverywhere ? (root.focusRingShown ? 2 : 1) : 0
        border.color: Appearance.editorialEverywhere
            ? (root.focusRingShown ? Appearance.editorial.focusRing
                : root.hovered || root.down ? Appearance.editorial.edge : "transparent")
            : "transparent"
        scale: Appearance.regaliaEverywhere && root.down ? Appearance.regalia.pressScale : 1
        Behavior on scale {
            enabled: Appearance.animationsEnabled && Appearance.regaliaEverywhere
            NumberAnimation { duration: Appearance.regalia.pressDuration; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            enabled: Appearance.animationsEnabled
            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }

        RegaliaControlFace {
            anchors.fill: parent
            visible: Appearance.regaliaEverywhere
            fillColor: root.color
            radius: root.radius
            selected: root.toggled
            focused: root.focusRingShown
        }

        // The face carries the toggled state as topology (pill → cookie), so the
        // colour is all this needs; press/hover stay on colour and the bounce.
        // Keyboard focus is a ring on that same silhouette.
        Loader {
            anchors.fill: parent
            active: buttonBackground.cookieFace
            sourceComponent: CookieFace {
                role: "control"
                selected: root.toggled
                color: root.color
                strokeColor: root.focusRingShown ? Appearance.colors.colPrimary : "transparent"
                strokeWidth: root.focusRingShown ? 2 : 0
            }
        }
    }

    contentItem: StyledText {
        text: root.buttonText
        font.weight: Appearance.editorialEverywhere ? Appearance.editorial.labelWeight : Font.Normal
        horizontalAlignment: Text.AlignHCenter
        // ZZZ selected = sticker plate → onSticker ink; idle = panel ink. Keeps
        // tab/segment labels readable instead of washed default ink on a pop plate.
        color: Appearance.regaliaEverywhere
            ? (root.toggled ? Appearance.regalia.primaryPlateInk : Appearance.regalia.onColor)
            : Appearance.zzzEverywhere
                ? (root.toggled ? Appearance.zzz.inkOnSticker : Appearance.zzz.ink)
                : Appearance.editorialEverywhere
                    ? (root.toggled ? Appearance.editorial.accentInk : Appearance.editorial.ink)
                : Appearance.colors.colOnLayer0
        Behavior on color {
            enabled: Appearance.animationsEnabled
            ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
    }
}
