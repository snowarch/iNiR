import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import "../recorderView.js" as View
import "../hotkeys.js" as Hotkeys

SettingRow {
    id: root

    property var entry: null
    property var value: null
    property var schema: null
    signal edited(var value)
    signal captureRequested()
    property bool overflowOpen: false

    readonly property real d: OverlayLook.d
    readonly property bool isSet: View.hotkeyIsSet(root.value)
    readonly property string displayText: {
        if (!root.isSet) return Translation.tr("Set shortcut");
        var text = Hotkeys.formatHotkey(root.value, true);
        if (text) return root.compactChord(text);
        var parts = [];
        if (Number(root.value.modifiers) > 0) parts.push(Translation.tr("Modifiers %1").arg(root.value.modifiers));
        if (Number(root.value.key) > 0) parts.push(Translation.tr("Key %1").arg(root.value.key));
        if (Number(root.value.keycode) > 0) parts.push(Translation.tr("Keycode %1").arg(root.value.keycode));
        return parts.join(" + ") || Translation.tr("Set shortcut");
    }
    readonly property var defaultHotkey: View.defaultFor(root.schema, root.entry)
    readonly property bool isDefault: root.defaultHotkey !== undefined
        && root.defaultHotkey !== null && View.hotkeyEquals(root.value, root.defaultHotkey)
    readonly property bool canReset: root.defaultHotkey !== undefined
        && root.defaultHotkey !== null && !root.isDefault

    label: root.entry ? String(root.entry.label ?? "") : ""
    onOverflowOpenChanged: root.popupOpen = root.overflowOpen

    function closePopup(): void {
        root.overflowOpen = false;
    }
    function toggleOverflow(): void {
        if (root.overflowOpen) {
            root.overflowOpen = false;
            return;
        }
        if (Date.now() - overflowPopup.closedAt < 250) return;
        root.overflowOpen = true;
    }

    function compactChord(raw: string): string {
        var s = String(raw);
        s = s.replace(/\bLeft Shift\b/g, "Shift").replace(/\bRight Shift\b/g, "RShift");
        s = s.replace(/\bLeft (?:Ctrl|Control)\b/g, "Ctrl").replace(/\bRight (?:Ctrl|Control)\b/g, "RCtrl");
        s = s.replace(/\bLeft Alt\b/g, "Alt").replace(/\bRight Alt\b/g, "AltGr");
        s = s.replace(/\bLeft (?:Meta|Super)\b/g, "Super").replace(/\bRight (?:Meta|Super)\b/g, "RSuper");
        s = s.replace(/\bPrintScreen\b/g, "PrtSc");
        s = s.replace(/\bNum Lock\b/g, "NumLock").replace(/\bScroll Lock\b/g, "ScrollLock");
        s = s.replace(/\bPage Up\b/g, "PageUp").replace(/\bPage Down\b/g, "PageDown");
        s = s.replace(/\s*\+\s*/g, "+");
        return s;
    }

    Item {
        implicitWidth: Math.round(124 * root.d)
        implicitHeight: Math.round(30 * root.d)

        RowLayout {
            anchors.fill: parent
            spacing: Math.round(3 * root.d)

            RippleButton {
                id: captureButton
                Layout.fillWidth: true
                Layout.fillHeight: true
                padding: 0
                rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                buttonRadius: OverlayLook.roundingSmall
                colBackground: OverlayLook.colLayer2
                colBackgroundHover: OverlayLook.colLayer2Hover
                colRipple: OverlayLook.colLayer2Active
                Accessible.name: Translation.tr("%1: %2").arg(root.label).arg(root.isSet ? root.displayText : Translation.tr("not set"))
                onClicked: {
                    root.overflowOpen = false;
                    root.captureRequested();
                }

                contentItem: Item {
                    StyledText {
                        anchors.fill: parent
                        anchors.leftMargin: Math.round(7 * root.d)
                        anchors.rightMargin: Math.round(4 * root.d)
                        text: root.displayText
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        color: root.isSet ? OverlayLook.colOnLayer1 : OverlayLook.colSubtext
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeFootnote
                        font.weight: root.isSet ? Font.DemiBold : Font.Normal
                    }
                }
                StyledToolTip {
                    text: root.isSet ? Translation.tr("%1 — click to change").arg(root.displayText) : Translation.tr("Click to capture a shortcut")
                }
            }

            OverlayButton {
                id: menuButton
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(24 * root.d)
                glyphSize: Math.round(16 * root.d)
                glyph: "more_vert"
                tip: Translation.tr("Shortcut actions")
                quiet: true
                Accessible.name: Translation.tr("Shortcut actions for %1").arg(root.label)
                onClicked: root.toggleOverflow()
            }
        }

        Popup {
            id: overflowPopup
            property double closedAt: 0
            visible: root.overflowOpen
            width: Math.round(184 * root.d)
            height: overflowColumn.implicitHeight + Math.round(8 * root.d)
            padding: Math.round(4 * root.d)
            focus: true
            modal: false
            dim: false
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onAboutToShow: root.positionPopup(overflowPopup, menuButton, overflowPopup.width, overflowPopup.height)
            onHeightChanged: if (overflowPopup.opened) root.positionPopup(overflowPopup, menuButton, overflowPopup.width, overflowPopup.height)
            onClosed: {
                overflowPopup.closedAt = Date.now();
                if (root.overflowOpen) root.overflowOpen = false;
            }

            background: Rectangle {
                radius: OverlayLook.roundingSmall
                color: root.popupSurface
                border.width: 1
                border.color: OverlayLook.colHairline
            }

            ColumnLayout {
                id: overflowColumn
                anchors.fill: parent
                spacing: Math.round(1 * root.d)

                MenuItem {
                    label: Translation.tr("Clear shortcut")
                    glyph: "close"
                    enabled: root.isSet
                    onTriggered: {
                        root.overflowOpen = false;
                        root.edited({ key: 0, modifiers: 0, keycode: -1 });
                    }
                }
                MenuItem {
                    label: Translation.tr("Reset to GSR-UI default")
                    glyph: "restart_alt"
                    enabled: root.canReset
                    onTriggered: {
                        root.overflowOpen = false;
                        root.edited(View.cloneValue(root.defaultHotkey));
                    }
                }
            }
        }
    }

    component MenuItem: RippleButton {
        id: menuItem
        property string label
        property string glyph
        signal triggered()

        Layout.fillWidth: true
        implicitHeight: Math.round(30 * root.d)
        padding: 0
        opacity: menuItem.enabled ? 1 : 0.45
        rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
        buttonRadius: OverlayLook.roundingSmall
        colBackground: "transparent"
        colBackgroundHover: OverlayLook.colLayer2Hover
        colRipple: OverlayLook.colLayer2Active
        Accessible.name: menuItem.label
        onClicked: menuItem.triggered()

        contentItem: Item {
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.round(6 * root.d)
                anchors.rightMargin: Math.round(6 * root.d)
                spacing: Math.round(6 * root.d)

                MaterialSymbol {
                    text: menuItem.glyph
                    iconSize: Math.round(15 * root.d)
                    color: OverlayLook.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    text: menuItem.label
                    elide: Text.ElideRight
                    color: OverlayLook.colOnLayer1
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeMeta
                }
            }
        }
    }
}
