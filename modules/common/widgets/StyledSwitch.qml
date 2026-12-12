pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects

/**
 * Material 3 switch. See https://m3.material.io/components/switch/overview
 */
Switch {
    id: root
    property real scale: 0.7 // m3 spec is 52x32; 0.8 read too big beside our rows, 0.6 too small for the check
    // M3 Expressive's thumb carries a check and a hover halo; the styles with their own control faces keep them.
    readonly property bool expressive: !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
        && !Appearance.zzzEverywhere && !Appearance.inirEverywhere && !Appearance.angelEverywhere
    // Android 16's switch says its state in the handle both ways: a check on, a cross off (a 24 px handle each).
    property bool offIcon: root.expressive
    implicitHeight: Appearance.regaliaEverywhere ? 22 : 32 * root.scale
    implicitWidth: Appearance.regaliaEverywhere ? 40 : 52 * root.scale
    property color activeColor: Appearance.editorialEverywhere ? Appearance.editorial.accent
        : Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlate
        : Appearance.zzzEverywhere ? Appearance.zzz.sticker : Appearance.colors.colPrimary
    property color inactiveColor: Appearance.editorialEverywhere ? Appearance.editorial.layer(2)
        : Appearance.regaliaEverywhere ? Appearance.regalia.controlPlate
        : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
        : Appearance.zzzEverywhere ? Appearance.colors.colLayer2
        : Appearance.colors.colSurfaceContainerHighest

    PointingHandInteraction {}

    // Custom track styling
    background: Rectangle {
        width: parent.width
        height: parent.height
        radius: Appearance.editorialEverywhere ? Appearance.rounding.small
            : Appearance.regaliaEverywhere ? Appearance.regalia.roundSmall
            : Appearance.zzzEverywhere ? Appearance.zzz.controlRadius
            : Appearance.angelEverywhere ? Appearance.angel.roundingSmall
            : (Appearance?.rounding.full ?? 9999)
        color: Appearance.regaliaEverywhere ? "transparent"
            : root.checked ? root.activeColor : root.inactiveColor
        border.width: Appearance.editorialEverywhere ? 1
            : Appearance.regaliaEverywhere ? 0
            : Appearance.zzzEverywhere ? Appearance.zzz.hairlineThick : 2 * root.scale
        border.color: Appearance.editorialEverywhere
            ? (root.checked ? Appearance.editorial.accent : Appearance.editorial.rule)
            : Appearance.regaliaEverywhere ? "transparent"
            : root.checked ? root.activeColor
            : (Appearance.zzzEverywhere ? Appearance.zzz.hairlineStrong : Appearance.colors.colOutline)

        RegaliaControlFace {
            anchors.fill: parent
            visible: Appearance.regaliaEverywhere
            fillColor: root.checked ? root.activeColor : root.inactiveColor
            radius: parent.radius
            hovered: root.hovered
            pressed: root.down
            selected: root.checked
            focused: root.visualFocus
        }

        Behavior on radius {
            enabled: Appearance.animationsEnabled
            animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        Behavior on color {
            enabled: Appearance.animationsEnabled
            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        Behavior on border.color {
            enabled: Appearance.animationsEnabled
            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        Behavior on border.width {
            enabled: Appearance.animationsEnabled
            NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
    }

    // Custom thumb styling
    indicator: Rectangle {
        id: thumb
        width: Appearance.regaliaEverywhere ? 16
            : (root.pressed || root.down) ? (28 * root.scale) : (root.checked || root.offIcon) ? (24 * root.scale) : (16 * root.scale)
        height: Appearance.regaliaEverywhere ? 16
            : (root.pressed || root.down) ? (28 * root.scale) : (root.checked || root.offIcon) ? (24 * root.scale) : (16 * root.scale)
        radius: Appearance.editorialEverywhere ? Appearance.rounding.verysmall
            : Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
            : Appearance.zzzEverywhere ? Appearance.zzz.pillRadius
            : Appearance.angelEverywhere ? Appearance.angel.roundingSmall
            : Math.min(width, height) / 2
        color: Appearance.regaliaEverywhere
            ? (root.checked
                ? Appearance.regalia.hardwarePrimary
                : Appearance.regalia.onMuted)
            : root.checked
                ? (Appearance.editorialEverywhere ? Appearance.editorial.accentInk
                    : Appearance.zzzEverywhere ? Appearance.zzz.inkOnSticker
                    : Appearance.angelEverywhere ? Appearance.angel.colOnPrimary
                    : Appearance.colors.colOnPrimary)
                : (Appearance.editorialEverywhere ? Appearance.editorial.muted : Appearance.colors.colOutline)
        border.width: Appearance.regaliaEverywhere ? 1 : 0
        border.color: Appearance.regaliaEverywhere
            ? ColorUtils.applyAlpha(root.checked ? Appearance.regalia.hardwarePrimaryInk : Appearance.regalia.onColor, 0.18)
            : "transparent"
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Appearance.regaliaEverywhere
                    ? ColorUtils.mix(thumb.color,
                        root.checked ? Appearance.regalia.hardwarePrimaryInk : Appearance.regalia.onColor, 0.96)
                    : thumb.color
            }
            GradientStop {
                position: 1
                color: Appearance.regaliaEverywhere
                    ? ColorUtils.mix(thumb.color, Appearance.m3colors.m3shadow, 0.96)
                    : thumb.color
            }
        }
        Rectangle {
            z: -1
            anchors.centerIn: parent
            width: 40 * root.scale
            height: width
            radius: width / 2
            visible: root.expressive && root.enabled
            color: root.checked ? Appearance.colors.colPrimary : Appearance.colors.colOnSurface
            opacity: root.down ? 0.12 : root.hovered ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: Appearance.animation.elementMoveFast.duration } }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: root.offIcon
            text: "close"
            iconSize: Math.round(thumb.width * 0.66)
            color: root.inactiveColor
            opacity: root.checked ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Appearance.animation.elementMoveFast.duration } }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: root.expressive
            text: "check"
            iconSize: Math.round(thumb.width * 0.72)
            color: Appearance.colors.colPrimary
            opacity: root.checked ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Appearance.animation.elementMoveFast.duration } }
        }

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: Appearance.regaliaEverywhere
            ? (root.checked ? parent.width - width - 3 : 3)
            : root.checked ? ((root.pressed || root.down) ? (22 * root.scale) : 24 * root.scale) : ((root.pressed || root.down) ? (2 * root.scale) : (root.offIcon ? 4 : 8) * root.scale)

        Behavior on anchors.leftMargin {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.regaliaEverywhere ? Appearance.regalia.switchDuration : Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.regaliaEverywhere ? Appearance.animationCurves.regaliaWeighted : Appearance.animationCurves.expressiveFastSpatial
            }
        }
        Behavior on width {
            enabled: Appearance.animationsEnabled && !Appearance.regaliaEverywhere
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        Behavior on height {
            enabled: Appearance.animationsEnabled && !Appearance.regaliaEverywhere
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        Behavior on radius {
            enabled: Appearance.animationsEnabled
            animation: NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
        Behavior on color {
            enabled: Appearance.animationsEnabled
            animation: ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
        }
    }
}
