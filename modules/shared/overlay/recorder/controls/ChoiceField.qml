pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import "../recorderView.js" as View

SettingRow {
    id: root

    property var entry: null
    property var value: null
    property var monitorNames: []
    property var runtimeChoices: null
    signal edited(var value)
    property bool expanded: false

    readonly property real d: OverlayLook.d
    readonly property var choices: View.choicesFor(root.entry, root.value, root.runtimeChoices, root.monitorNames)
    readonly property string selectedLabel: {
        for (var i = 0; i < root.choices.length; i++) {
            if (root.choices[i].value === root.value) return root.choices[i].label;
        }
        return root.value === undefined || root.value === null ? "" : String(root.value);
    }
    // Two or three short, enabled choices use the native segmented control; longer lists use a compact select.
    readonly property bool useSegments: {
        var list = root.choices;
        if (list.length < 2 || list.length > 3) return false;
        var chars = 0;
        for (var i = 0; i < list.length; i++) {
            if (list[i].disabled === true) return false;
            var length = String(list[i].label).length;
            if (length > 11) return false;
            chars += length;
        }
        return chars <= 22;
    }
    readonly property real fieldWidth: Math.round((root.choices.length === 2 ? 146 : 170) * root.d)
    readonly property real panelWidth: Math.round(232 * root.d)
    readonly property real panelHeight: Math.min(optionColumn.implicitHeight + Math.round(8 * root.d), Math.round(230 * root.d))

    label: root.entry ? String(root.entry.label ?? "") : ""

    onExpandedChanged: root.popupOpen = root.expanded

    function closePopup(): void {
        root.expanded = false;
    }
    function togglePopup(): void {
        if (root.expanded) {
            root.expanded = false;
            return;
        }
        if (Date.now() - panelPopup.closedAt < 250) return;
        root.expanded = true;
    }

    // Segmented choice (2–3 short options).
    Item {
        visible: root.useSegments
        implicitWidth: root.fieldWidth
        implicitHeight: Math.round(30 * root.d)

        OverlaySegments {
            anchors.fill: parent
            options: root.choices
            current: root.value
            accessibleName: root.label
            onPicked: (value) => {
                if (value !== root.value) root.edited(value);
            }
        }
    }

    // Compact select (longer or runtime lists), with a right-aligned option panel.
    Item {
        visible: !root.useSegments
        implicitWidth: root.fieldWidth
        implicitHeight: Math.round(30 * root.d)

        RippleButton {
            id: trigger
            width: parent.width
            height: Math.round(30 * root.d)
            padding: 0
            rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
            buttonRadius: OverlayLook.roundingSmall
            colBackground: OverlayLook.colLayer2
            colBackgroundHover: OverlayLook.colLayer2Hover
            colRipple: OverlayLook.colLayer2Active
            Accessible.name: root.label + ": " + root.selectedLabel
            onClicked: root.togglePopup()

            contentItem: Item {
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Math.round(9 * root.d)
                    anchors.rightMargin: Math.round(6 * root.d)
                    spacing: Math.round(4 * root.d)

                    StyledText {
                        Layout.fillWidth: true
                        text: root.selectedLabel
                        elide: Text.ElideRight
                        color: OverlayLook.colOnLayer1
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeMeta
                        font.weight: Font.Medium
                    }
                    MaterialSymbol {
                        text: root.expanded ? "arrow_drop_up" : "arrow_drop_down"
                        iconSize: Math.round(18 * root.d)
                        color: OverlayLook.colSubtext
                    }
                }
            }
            StyledToolTip {
                text: root.selectedLabel
            }
        }

        Popup {
            id: panelPopup
            property double closedAt: 0
            visible: root.expanded
            width: root.panelWidth
            height: root.panelHeight
            padding: Math.round(4 * root.d)
            focus: true
            modal: false
            dim: false
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onAboutToShow: root.positionPopup(panelPopup, trigger, panelPopup.width, panelPopup.height)
            onHeightChanged: if (panelPopup.opened) root.positionPopup(panelPopup, trigger, panelPopup.width, panelPopup.height)
            onClosed: {
                panelPopup.closedAt = Date.now();
                if (root.expanded) root.expanded = false;
            }

            background: Rectangle {
                radius: OverlayLook.roundingSmall
                color: root.popupSurface
                border.width: 1
                border.color: OverlayLook.colHairline
            }

            Flickable {
                id: optionFlick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: optionColumn.implicitHeight
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: optionColumn
                    width: optionFlick.width

                    Repeater {
                        model: root.choices
                        delegate: Rectangle {
                            id: option
                            required property var modelData
                            required property int index
                            readonly property bool selected: option.modelData.value === root.value
                            readonly property bool blocked: option.modelData.disabled === true
                            width: optionColumn.width
                            height: Math.max(Math.round(30 * root.d), optionLabel.implicitHeight + Math.round(10 * root.d))
                            radius: OverlayLook.roundingSmall
                            color: option.selected ? OverlayLook.colToggle
                                : (optionHover.hovered && !option.blocked) ? OverlayLook.colLayer2Hover : "transparent"
                            opacity: option.blocked && !option.selected ? 0.55 : 1

                            HoverHandler { id: optionHover }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !option.blocked && !option.selected
                                cursorShape: option.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: option.modelData.label
                                Accessible.checked: option.selected
                                onClicked: {
                                    root.expanded = false;
                                    if (!option.selected && !option.blocked) root.edited(option.modelData.value);
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(8 * root.d)
                                anchors.rightMargin: Math.round(8 * root.d)
                                spacing: Math.round(6 * root.d)

                                StyledText {
                                    id: optionLabel
                                    Layout.fillWidth: true
                                    text: option.modelData.label
                                    wrapMode: Text.Wrap
                                    color: option.selected ? OverlayLook.colOnToggle
                                        : (option.blocked ? OverlayLook.colSubtext : OverlayLook.colOnLayer1)
                                    font.family: OverlayLook.fontMain
                                    font.pixelSize: OverlayLook.typeMeta
                                    font.weight: option.selected ? Font.DemiBold : Font.Normal
                                }
                                MaterialSymbol {
                                    visible: option.selected
                                    text: "check"
                                    iconSize: Math.round(16 * root.d)
                                    color: OverlayLook.colOnToggle
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
