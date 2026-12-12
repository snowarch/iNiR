pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.common
import qs.modules.common.widgets

TextField {
    cursorDelegate: TextCursor {}
    id: filterField
    QQC.ContextMenu.menu: null
    QQC.ContextMenu.onRequested: position => TextEditMenu.open(filterField, position)

    property alias colBackground: background.color

    Layout.fillHeight: true
    implicitWidth: 200
    implicitHeight: Math.max(Appearance.sizes.baseBarHeight, contentHeight + Math.round(12 * Appearance.fontSizeScale))
    leftPadding: Appearance.regaliaEverywhere ? Appearance.regalia.controlPaddingHorizontal : 10
    rightPadding: leftPadding
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter

    placeholderTextColor: Appearance.regaliaEverywhere ? Appearance.regalia.onMuted
        : Appearance.zzzEverywhere ? Appearance.zzz.inkMuted : Appearance.colors.colSubtext
    color: Appearance.regaliaEverywhere ? Appearance.regalia.onColor
        : Appearance.zzzEverywhere ? Appearance.zzz.ink : Appearance.colors.colOnLayer1
    font {
        family: Appearance.font.family.main
        pixelSize: Appearance.font.pixelSize.small
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }
    renderType: Text.NativeRendering
    selectedTextColor: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlateInk
        : Appearance.zzzEverywhere ? Appearance.zzz.inkOnSignal : Appearance.colors.colOnSecondaryContainer
    selectionColor: Appearance.regaliaEverywhere ? Appearance.regalia.primaryPlate
        : Appearance.zzzEverywhere ? Appearance.zzz.signal : Appearance.colors.colSecondaryContainer

    background: Rectangle {
        id: background
        color: Appearance.regaliaEverywhere ? "transparent"
            : Appearance.zzzEverywhere ? Appearance.zzz.paper : Appearance.colors.colLayer1
        radius: Appearance.editorialEverywhere ? Appearance.rounding.small : Appearance.regaliaEverywhere ? Appearance.regalia.roundSmall
            : Appearance.zzzEverywhere ? Appearance.zzz.controlRadius : Appearance.rounding.full
        border.width: Appearance.editorialEverywhere ? 1 : Appearance.zzzEverywhere ? 1 : 0
        border.color: Appearance.editorialEverywhere ? (filterField.activeFocus ? Appearance.editorial.accent : Appearance.editorial.rule) : Appearance.zzzEverywhere ? Appearance.zzz.hairlineStrong : "transparent"

        RegaliaControlFace {
            anchors.fill: parent
            visible: Appearance.regaliaEverywhere
            fillColor: filterField.activeFocus
                ? Appearance.regalia.controlPlateHover
                : Appearance.regalia.controlPlate
            radius: background.radius
            hovered: filterField.hovered && !filterField.activeFocus
        }
        Behavior on color { enabled: Appearance.animationsEnabled; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
        Behavior on radius { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementResize.duration; easing.type: Appearance.animation.elementResize.type; easing.bezierCurve: Appearance.animation.elementResize.bezierCurve } }
        Behavior on border.width { enabled: Appearance.animationsEnabled; NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
        Behavior on border.color { enabled: Appearance.animationsEnabled; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
    }

    TextInputContextMenu {
        target: filterField
    }
}
