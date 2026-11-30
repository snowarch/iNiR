pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Beside a settings control whose value left the factory one: puts it back.
Item {
    id: root

    // The option it resets; a control that keeps its own SettingDefault hands that over instead (several under one title).
    property var setting: ""
    readonly property SettingDefault _own: SettingDefault { setting: root.setting }
    property var states: [root._own]
    readonly property var changed: root.states.filter(state => state?.modified === true)
    readonly property bool shown: root.changed.length > 0
    readonly property string said: root.changed.length === 1 ? root.changed[0].said : ""
    readonly property int size: Math.round(28 * Appearance.fontSizeScale)

    implicitWidth: root.shown ? root.size : 0
    implicitHeight: root.shown ? root.size : 0
    visible: root.shown

    Loader {
        anchors.centerIn: parent
        active: root.shown
        sourceComponent: RippleButton {
            id: button
            implicitWidth: root.size
            implicitHeight: root.size
            buttonRadius: root.size / 2
            padding: 0
            focusRingInward: true
            colBackground: "transparent"
            colBackgroundHover: Appearance.colors.colPrimaryContainer
            colRipple: Appearance.colors.colPrimaryContainerActive
            Accessible.name: tip.text
            Keys.onReturnPressed: button.click()
            Keys.onEnterPressed: button.click()
            onClicked: {
                // The button goes away with the change: a keyboard stays on the row.
                const next = button.visualFocus ? button.nextItemInFocusChain() : null
                for (const state of root.changed) state.restore()
                if (next) next.forceActiveFocus(Qt.TabFocusReason)
            }
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "restart_alt"
                iconSize: Math.round(18 * Appearance.fontSizeScale)
                color: button.hovered || button.buttonHovered ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colPrimary
            }
            StyledToolTip {
                id: tip
                text: root.said.length > 0 ? Translation.tr("Reset to default: %1").arg(root.said) : Translation.tr("Reset to default")
            }
        }
    }
}
