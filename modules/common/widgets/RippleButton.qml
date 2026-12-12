pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls

/**
 * A button with ripple effect similar to in Material Design.
 */
Button {
    id: root
    hoverEnabled: true
    padding: 0
    property bool toggled
    property bool buttonHovered: buttonMouseArea.containsMouse
    property string buttonText
    property bool pointingHandCursor: true
    property real buttonRadius: Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
        : Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
        : Appearance.angelEverywhere ? Appearance.angel.roundingSmall
        : (Appearance?.rounding?.small ?? 4)
    property real buttonRadiusPressed: buttonRadius
    property real buttonEffectiveRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    // A tile in a segmented list rounds its top and bottom apart: only a run's outer corners are round.
    property real buttonRadiusTop: root.buttonEffectiveRadius
    property real buttonRadiusBottom: root.buttonEffectiveRadius
    property int rippleDuration: Appearance.regaliaEverywhere ? Appearance.regalia.pressDuration
        : Appearance.cookieEverywhere ? Appearance.animation.elementMoveFast.duration
        : Appearance.zzzEverywhere ? Appearance.zzz.overshootDuration : 1200
    // Regalia uses material compression + metal edge feedback, not a Material ripple.
    property bool rippleEnabled: !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
    property bool stateTransitionsEnabled: true
    property bool pressScaleEnabled: true
    // Expensive organic morph is explicit. Generic buttons remain familiar
    // pills; compact semantic controls can opt in and keep one persistent face.
    property bool cookieMorphing: false
    // Cookie made EVERY button rectangle a full pill. On a compact control that
    // is the point, but on a wide row — a clipboard entry, a list item — a
    // height/2 radius is an enormous stadium and the content spills out of it.
    // Pill only within CookieFace's own control aspect range; past it, cookie's
    // plate radius.
    readonly property real _cookieRadius: {
        const w = Math.max(width, 1), h = Math.max(height, 1)
        const withinControlAspect = w / h <= 2.2 && h / w <= 2.2
        return withinControlAspect ? h / 2 : Appearance.cookie.roundNormal
    }
    property var downAction // When left clicking (down)
    property var releaseAction // When left clicking (release)
    property var cancelAction // When the press is canceled before release
    property var moveAction // When mouse moves while pressed (for drag support)
    property var altAction // When right clicking
    property var middleClickAction // When middle clicking
    property Item dragTarget: null
    property int pointerDragThreshold: 10
    readonly property bool pointerDragActive: buttonMouseArea.drag.active

    property color colBackground: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlate
        : Appearance.zzzEverywhere ? "transparent"
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
        : "transparent"
    property color colBackgroundHover: Appearance.regaliaEverywhere ? Appearance.regalia.controlPlateHover : Appearance.colLayer1Hover
    property color colBackgroundToggled: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlate
        : Appearance.zzzEverywhere ? Appearance.zzz.sticker : Appearance.colors.colPrimary
    property color colBackgroundToggledHover: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlateHover : Appearance.colors.colPrimaryHover
    property color colRipple: Appearance.colLayer1Active
    property color colRippleToggled: Appearance.colors.colPrimaryActive

    opacity: root.enabled ? 1 : 0.4
    property color buttonColor: {
        const hoverColor = root.toggled
            ? root.colBackgroundToggledHover : root.colBackgroundHover
        let targetColor = root.toggled
            ? (root.buttonHovered ? root.colBackgroundToggledHover : root.colBackgroundToggled)
            : (root.buttonHovered ? root.colBackgroundHover : root.colBackground)

        if (Appearance.editorialEverywhere && root.down)
            targetColor = root.toggled && root.colBackgroundToggled === Appearance.editorial.accent
                ? Appearance.editorial.accentPressed
                : targetColor.a === 0 ? Appearance.editorial.controlPressed
                : ColorUtils.mix(targetColor, Appearance.editorial.ink, 0.90)

        // Qt's literal "transparent" is transparent black. Interpolating from
        // it to a light/tinted hover first travels through black, producing the
        // apparent two-stage hover seen across Settings. Preserve the target
        // hue at alpha zero so only opacity changes on entry.
        if (!root.buttonHovered && targetColor.a === 0 && hoverColor.a > 0)
            targetColor = ColorUtils.applyAlpha(hoverColor, 0)

        return ColorUtils.transparentize(targetColor, root.enabled ? 0 : 1)
    }
    property color rippleColor: root.toggled ? colRippleToggled : colRipple

    Behavior on opacity {
        enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
    }

    Behavior on buttonEffectiveRadius {
        enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
        animation: NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve }
    }

    function startRipple(x, y) {
        const stateY = buttonBackground.y;
        const dist = (ox,oy) => ox*ox + oy*oy
        const stateEndY = stateY + buttonBackground.height
        // The ripple and its animations are built on the first press: most buttons are never clicked in a session.
        rippleLoader.active = true;
        rippleLoader.item.start(x, y - stateY,
            Math.sqrt(Math.max(dist(0, stateY), dist(0, stateEndY), dist(width, stateY), dist(width, stateEndY))));
    }

    function fadeRipple() {
        if (rippleLoader.item) rippleLoader.item.fade();
    }

    component RippleAnim: NumberAnimation {
        duration: rippleDuration
        easing.type: Appearance?.animation.elementMoveEnter.type ?? Easing.BezierSpline
        easing.bezierCurve: Appearance?.animationCurves.standardDecel ?? [0, 0, 0, 1, 1, 1]
    }

    // Space presses a focused button past the MouseArea: what a press does still runs, the click follows on release
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Space && !event.isAutoRepeat && root.downAction)
            root.downAction({ x: root.width / 2, y: root.height / 2, button: Qt.LeftButton, modifiers: event.modifiers })
    }

    // Keyboard focus, M3's focus ring: 3 px of secondary 2 px outside the shape, only when focus came from the keyboard
    // (a click never leaves one). Rows packed edge to edge (lists, nav rails) draw it inside (focusRingInward).
    // Editorial, Regalia and a morphing Cookie draw focus on their own face.
    property bool focusRingInward: false
    // A host that keeps one stop for many buttons (a list) says which one wears the ring.
    property bool focusRingShown: root.visualFocus
    Rectangle {
        readonly property real out: root.focusRingInward ? 0 : 5
        readonly property bool cookie: Appearance.cookieEverywhere
        visible: root.focusRingShown && !Appearance.editorialEverywhere && !Appearance.regaliaEverywhere
            && !(cookie && root.cookieMorphing)
        z: 2
        x: -out
        y: -out
        width: root.width + 2 * out
        height: root.height + 2 * out
        color: "transparent"
        border.width: 3
        border.color: Appearance.colors.colSecondary
        topLeftRadius: (cookie ? root._cookieRadius : root.buttonRadiusTop) + out
        topRightRadius: topLeftRadius
        bottomLeftRadius: (cookie ? root._cookieRadius : root.buttonRadiusBottom) + out
        bottomRightRadius: bottomLeftRadius
    }

    MouseArea {
        id: buttonMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.pointingHandCursor ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        drag.target: root.dragTarget
        drag.axis: Drag.XAndYAxis
        drag.smoothed: false
        drag.threshold: root.pointerDragThreshold
        onPressed: (event) => {
            if(event.button === Qt.RightButton) {
                if (root.altAction) root.altAction(event);
                return;
            }
            if(event.button === Qt.MiddleButton) {
                if (root.middleClickAction) root.middleClickAction();
                return;
            }
            root.down = true
            if (root.downAction) root.downAction(event);
            if (!root.rippleEnabled) return;
            const {x,y} = event
            // Guard against tear-down race: when a parent Loader / popover is destroying
            // this RippleButton mid-click, the function table can be torn down before
            // the MouseArea callback finishes. Qt 6.11+ warns; pre-6.11 silently no-op'd.
            if (typeof root.startRipple === "function") root.startRipple(x, y)
        }
        onPositionChanged: (event) => {
            if (root.moveAction) root.moveAction(event);
        }
        onReleased: (event) => {
            root.down = false
            if (event.button != Qt.LeftButton) return;
            if (root.releaseAction) root.releaseAction();
            root.click() // Because the MouseArea already consumed the event
            if (!root.rippleEnabled) return;
            // The click may have closed what holds this button: same tear-down race as on press.
            if (typeof root.fadeRipple === "function") root.fadeRipple();
        }
        onCanceled: (event) => {
            root.down = false
            if (root.cancelAction) root.cancelAction(event)
            else if (root.releaseAction) root.releaseAction();
            if (!root.rippleEnabled) return;
            if (typeof root.fadeRipple === "function") root.fadeRipple();
        }
    }

    background: Rectangle {
        id: buttonBackground
        implicitHeight: Appearance.regaliaEverywhere ? Appearance.regalia.compactControlHeight : 30

        color: (Appearance.cookieEverywhere && root.cookieMorphing) || Appearance.regaliaEverywhere
            ? "transparent" : root.buttonColor
        radius: Appearance.cookieEverywhere ? root._cookieRadius : root.buttonEffectiveRadius
        topLeftRadius: Appearance.cookieEverywhere ? root._cookieRadius : root.buttonRadiusTop
        topRightRadius: topLeftRadius
        bottomLeftRadius: Appearance.cookieEverywhere ? root._cookieRadius : root.buttonRadiusBottom
        bottomRightRadius: bottomLeftRadius
        // Cookie has no rectangular chrome: a pill focus ring fights the organic
        // silhouette. cookieMorphing surfaces still show focus through CookieFace.
        border.width: Appearance.editorialEverywhere ? (root.focusRingShown ? 2 : 1)
            : Appearance.cookieEverywhere || Appearance.regaliaEverywhere ? 0
            : (Appearance.angelEverywhere ? 1 : 0)
        border.color: Appearance.editorialEverywhere
            ? (root.focusRingShown ? Appearance.editorial.focusRing : root.buttonHovered || root.toggled ? Appearance.editorial.edge : "transparent")
            : Appearance.angelEverywhere
            ? (root.buttonHovered ? Appearance.angel.colBorderHover : "transparent")
            : "transparent"
        Behavior on border.color {
            enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
            animation: ColorAnimation { duration: Appearance.animation.stateChange.duration; easing.type: Appearance.animation.stateChange.type; easing.bezierCurve: Appearance.animation.stateChange.bezierCurve }
        }
        Behavior on color {
            enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
            animation: ColorAnimation { duration: Appearance.animation.stateChange.duration; easing.type: Appearance.animation.stateChange.type; easing.bezierCurve: Appearance.animation.stateChange.bezierCurve }
        }
        readonly property real _pressScale: {
            const w = Math.max(width, 1);
            const h = Math.max(height, 1);
            if (Appearance.regaliaEverywhere)
                return Appearance.regalia.pressScale;
            const inset = Appearance.cookieEverywhere ? 3 : 2;
            return Math.max(0.94, Math.min(0.995,
                1 - inset / Math.max(w, h)));
        }
        scale: root.down && root.enabled && root.pressScaleEnabled && !Appearance.regaliaEverywhere ? _pressScale : 1
        Behavior on scale {
            enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }

        // Style chrome is built only under its own Global Style: thousands of buttons
        // carried every style's pieces hidden.
        Loader {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            active: Appearance.editorialEverywhere && root.enabled
            sourceComponent: Rectangle {
                width: root.toggled ? Math.min(24, Math.max(0, buttonBackground.width - 16)) : 0
                height: 2
                radius: 1
                color: Appearance.editorial.accent
                Behavior on width {
                    enabled: Appearance.animationsEnabled && root.stateTransitionsEnabled
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }

        Loader {
            anchors.fill: parent
            active: Appearance.regaliaEverywhere
            sourceComponent: RegaliaControlFace {
                fillColor: root.buttonColor
                radius: root.buttonEffectiveRadius
                selected: root.toggled
                focused: root.focusRingShown
            }
        }

        Loader {
            anchors.fill: parent
            active: Appearance.cookieEverywhere && root.cookieMorphing
            // Focus is a ring on the same silhouette, not a plate underneath: a
            // filled face behind a host with a transparent fill (the dock) shows
            // through as a solid accent blob. visualFocus, not activeFocus —
            // clicking a dock icon must not leave it ringed.
            sourceComponent: CookieFace {
                role: "control"
                selected: root.toggled
                color: root.buttonColor
                strokeColor: root.focusRingShown ? Appearance.colors.colPrimary : "transparent"
                strokeWidth: root.focusRingShown ? 2 : 0
            }
        }

        layer.enabled: rippleLoader.item !== null && rippleLoader.item.opacity > 0
        layer.effect: OpacityMask {
            maskSource: Item {
                width: buttonBackground.width
                height: buttonBackground.height

                Rectangle {
                    anchors.fill: parent
                    visible: !Appearance.cookieEverywhere || !root.cookieMorphing
                    radius: Appearance.cookieEverywhere ? root._cookieRadius : root.buttonEffectiveRadius
                    topLeftRadius: buttonBackground.topLeftRadius
                    topRightRadius: buttonBackground.topLeftRadius
                    bottomLeftRadius: buttonBackground.bottomLeftRadius
                    bottomRightRadius: buttonBackground.bottomLeftRadius
                    color: "white"
                }
                Loader {
                    anchors.fill: parent
                    active: Appearance.cookieEverywhere && root.cookieMorphing
                    sourceComponent: CookieFace {
                        role: "control"
                        selected: root.toggled
                        color: "white"
                    }
                }
            }
        }

        Loader {
            id: rippleLoader
            active: false
            sourceComponent: Item {
                id: ripple
                width: ripple.rippleWidth
                height: ripple.rippleHeight
                opacity: 0
                visible: width > 0 && height > 0

                property real rippleWidth: 0
                property real rippleHeight: 0

                // Direct writes, as the PropertyActions before them: the ripple shows at once and only fades.
                function start(px, py, radius) {
                    rippleFadeAnim.complete();
                    ripple.x = px;
                    ripple.y = py;
                    ripple.opacity = 1;
                    rippleGrow.to = radius * 2;
                    rippleGrow.restart();
                }

                function fade() {
                    rippleFadeAnim.restart();
                }

                RippleAnim {
                    id: rippleGrow
                    target: ripple
                    properties: "rippleWidth,rippleHeight"
                    from: 0
                }

                RippleAnim {
                    id: rippleFadeAnim
                    duration: root.rippleDuration * 2
                    target: ripple
                    property: "opacity"
                    to: 0
                }

                RadialGradient {
                    anchors.fill: parent
                    visible: ripple.opacity > 0
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: root.rippleColor }
                        GradientStop { position: 0.3; color: root.rippleColor }
                        GradientStop { position: 0.5; color: Qt.rgba(root.rippleColor.r, root.rippleColor.g, root.rippleColor.b, 0) }
                    }
                }

                transform: Translate {
                    x: -ripple.width / 2
                    y: -ripple.height / 2
                }
            }
        }
    }

    contentItem: StyledText {
        text: root.buttonText
        color: Appearance.regaliaEverywhere
            ? (root.toggled ? Appearance.regalia.primaryPlateInk : Appearance.regalia.onColor)
            : Appearance.zzzEverywhere
                ? (root.toggled ? Appearance.zzz.inkOnSticker : Appearance.zzz.onColor)
                : Appearance.colors.colOnLayer0
    }
}
