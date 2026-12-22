pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import "../recorderView.js" as View

SettingRow {
    id: root

    property var entry: null
    property var value: null
    property var schema: null
    property bool expanded: false
    signal edited(var value)

    readonly property real d: OverlayLook.d
    readonly property var current: root.value && typeof root.value === "object" ? root.value : ({ buttons: "", hold: false })
    readonly property var tokens: View.joystickTokens(root.current)
    property var localTokens: []
    property string localError: ""
    readonly property string buttonsText: typeof root.current.buttons === "string" ? root.current.buttons : ""
    readonly property bool hasButtons: root.localTokens.length > 0
    readonly property bool comboValid: View.isValidJoystickCombo(root.localTokens)
    readonly property string displayText: {
        if (!root.hasButtons) return Translation.tr("Set combo");
        var parts = [];
        for (var i = 0; i < root.localTokens.length; i++)
            parts.push(Translation.tr(View.joystickTokenLabel(root.localTokens[i])));
        return parts.join(" + ");
    }
    readonly property var buttonChoices: {
        var source = root.entry ? View.asArray(root.entry.buttonChoices) : [];
        var base = [];
        for (var b = 0; b < source.length; b++) base.push(source[b]);
        for (var i = 0; i < root.tokens.length; i++) {
            if (base.indexOf(root.tokens[i]) < 0) base.push(root.tokens[i]);
        }
        return base;
    }
    readonly property var defaultJoystick: View.defaultFor(root.schema, root.entry)
    readonly property bool isDefault: root.defaultJoystick !== undefined
        && root.defaultJoystick !== null && View.joystickEquals(root.current, root.defaultJoystick)
    readonly property real panelWidth: Math.round(232 * root.d)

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

    onValueChanged: {
        root.localTokens = View.joystickTokens(root.value);
        root.localError = "";
    }
    Component.onCompleted: root.localTokens = View.joystickTokens(root.value)

    function emitCombo(buttons: string, hold: bool): void {
        root.edited({ buttons: buttons, hold: hold });
    }
    function toggleToken(token: string): void {
        var next = root.localTokens.slice();
        var at = next.indexOf(token);
        if (at >= 0) {
            next.splice(at, 1);
        } else {
            if (next.length >= 2) return;
            next.push(token);
        }
        if (next.length === 2) {
            var order = root.buttonChoices;
            next.sort(function(a, b) { return order.indexOf(a) - order.indexOf(b); });
        }
        root.localTokens = next;
        if (View.isValidJoystickCombo(next)) {
            root.localError = "";
            root.emitCombo(next.join("+"), root.current.hold === true);
        } else {
            root.localError = Translation.tr("Add a second button, or use Guide, View or Share alone.");
        }
    }
    function setHold(on: bool): void {
        if (!root.comboValid) return;
        root.emitCombo(root.localTokens.join("+"), on);
    }
    function clearCombo(): void {
        root.localTokens = [];
        root.localError = "";
        root.emitCombo("", false);
    }

    Item {
        implicitWidth: Math.round(176 * root.d)
        implicitHeight: Math.round(30 * root.d)

        RowLayout {
            id: triggerRow
            width: parent.width
            height: Math.round(30 * root.d)
            spacing: Math.round(3 * root.d)

            RippleButton {
                id: comboButton
                Layout.fillWidth: true
                Layout.fillHeight: true
                padding: 0
                rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                buttonRadius: OverlayLook.roundingSmall
                colBackground: OverlayLook.colLayer2
                colBackgroundHover: OverlayLook.colLayer2Hover
                colRipple: OverlayLook.colLayer2Active
                Accessible.name: Translation.tr("%1: %2").arg(root.label).arg(root.hasButtons ? root.displayText : Translation.tr("not set"))
                onClicked: root.togglePopup()

                contentItem: Item {
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Math.round(9 * root.d)
                        anchors.rightMargin: Math.round(5 * root.d)
                        spacing: Math.round(4 * root.d)

                        StyledText {
                            Layout.fillWidth: true
                            text: root.displayText
                            elide: Text.ElideRight
                            color: root.hasButtons ? OverlayLook.colOnLayer1 : OverlayLook.colSubtext
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeMeta
                            font.weight: root.hasButtons ? Font.DemiBold : Font.Normal
                        }
                        MaterialSymbol {
                            text: root.expanded ? "arrow_drop_up" : "arrow_drop_down"
                            iconSize: Math.round(18 * root.d)
                            color: OverlayLook.colSubtext
                        }
                    }
                }
                StyledToolTip {
                    text: root.hasButtons ? root.displayText : Translation.tr("Choose a controller combo")
                }
            }

            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(26 * root.d)
                glyphSize: Math.round(15 * root.d)
                glyph: "close"
                tip: Translation.tr("Clear combo")
                quiet: true
                enabled: root.hasButtons || root.current.hold === true
                Accessible.name: Translation.tr("Clear controller combo for %1").arg(root.label)
                onClicked: root.clearCombo()
            }
            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(26 * root.d)
                glyphSize: Math.round(16 * root.d)
                glyph: "restart_alt"
                tip: Translation.tr("Reset to GSR-UI default")
                quiet: true
                enabled: root.defaultJoystick !== undefined && root.defaultJoystick !== null && !root.isDefault
                Accessible.name: Translation.tr("Reset %1 to default").arg(root.label)
                onClicked: {
                    root.localTokens = View.joystickTokens(root.defaultJoystick);
                    root.localError = "";
                    root.edited(View.cloneValue(root.defaultJoystick));
                }
            }
        }

        Popup {
            id: panelPopup
            property double closedAt: 0
            visible: root.expanded
            width: root.panelWidth
            height: editorColumn.implicitHeight + Math.round(16 * root.d)
            padding: Math.round(8 * root.d)
            focus: true
            modal: false
            dim: false
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onAboutToShow: root.positionPopup(panelPopup, comboButton, panelPopup.width, panelPopup.height)
            onHeightChanged: if (panelPopup.opened) root.positionPopup(panelPopup, comboButton, panelPopup.width, panelPopup.height)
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

            ColumnLayout {
                id: editorColumn
                anchors.fill: parent
                spacing: Math.round(6 * root.d)

                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Choose up to 2 buttons")
                    color: OverlayLook.colSubtext
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeFootnote
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(4 * root.d)

                    Repeater {
                        model: root.buttonChoices
                        delegate: RippleButton {
                            id: tokenButton
                            required property string modelData
                            readonly property bool selected: root.localTokens.indexOf(tokenButton.modelData) >= 0
                            readonly property bool blocked: !tokenButton.selected && root.localTokens.length >= 2
                            implicitHeight: Math.round(24 * root.d)
                            implicitWidth: tokenText.implicitWidth + Math.round(16 * root.d)
                            padding: 0
                            enabled: !tokenButton.blocked
                            opacity: tokenButton.blocked ? 0.45 : 1
                            toggled: tokenButton.selected
                            rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                            buttonRadius: OverlayLook.roundingSmall
                            colBackground: OverlayLook.colLayer2Hover
                            colBackgroundHover: OverlayLook.colToggle
                            colBackgroundToggled: OverlayLook.colToggle
                            colBackgroundToggledHover: OverlayLook.colToggleHover
                            colRipple: OverlayLook.colLayer2Active
                            Accessible.name: Translation.tr(View.joystickTokenLabel(tokenButton.modelData))
                            Accessible.checked: tokenButton.selected
                            onClicked: root.toggleToken(tokenButton.modelData)

                            contentItem: Item {
                                StyledText {
                                    id: tokenText
                                    anchors.centerIn: parent
                                    text: Translation.tr(View.joystickTokenLabel(tokenButton.modelData))
                                    color: tokenButton.selected ? OverlayLook.colOnToggle : OverlayLook.colOnLayer1
                                    font.family: OverlayLook.fontMain
                                    font.pixelSize: OverlayLook.typeFootnote
                                    font.weight: tokenButton.selected ? Font.DemiBold : Font.Normal
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8 * root.d)
                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Hold to trigger")
                        wrapMode: Text.Wrap
                        color: OverlayLook.colOnLayer1
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeMeta
                    }
                    OverlaySwitch {
                        checked: root.current.hold === true
                        enabled: root.comboValid
                        name: Translation.tr("Hold to trigger")
                        onToggled: root.setHold(!(root.current.hold === true))
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.localError.length > 0
                        ? root.localError : Translation.tr("A single button works alone for Guide, View and Share.")
                    wrapMode: Text.Wrap
                    color: root.localError.length > 0 ? OverlayLook.colError : OverlayLook.colSubtext
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeFootnote
                }
            }
        }
    }
}
