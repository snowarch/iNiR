import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay

// Compact settings row: label and validation message on the left, typed control on the right.
Item {
    id: root

    property string label: ""
    property string error: ""
    property bool interactive: false
    // Set by fields while their popup is open, so the page can defer Escape and keep popups layered.
    property bool popupOpen: false
    signal activated()
    default property alias content: controlSlot.data

    readonly property real d: OverlayLook.d
    // Popup backplate: the layer fill composited onto the family sheet, forced opaque so rows cannot bleed through.
    readonly property color popupSurface: {
        var fill = Qt.color(OverlayLook.colLayer2);
        var base = Qt.color(FamilyStyle.bodySurface);
        var a = fill.a;
        return Qt.rgba(fill.r * a + base.r * (1 - a), fill.g * a + base.g * (1 - a),
            fill.b * a + base.b * (1 - a), 1);
    }

    Component.onDestruction: {
        if (root.popupOpen) root.popupOpen = false;
    }

    function closePopup(): void {
        root.popupOpen = false;
    }

    // Place a Popup relative to its trigger, clamped to the window and flipped above
    // when there is not enough room below.
    function positionPopup(popup: var, anchor: var, width: real, height: real): void {
        if (!popup || !anchor) return;
        var margin = Math.round(4 * root.d);
        var gap = Math.round(4 * root.d);
        var win = root.Window.window;
        var winW = win ? win.width : root.width;
        var winH = win ? win.height : root.height;
        var parentItem = popup.parent || anchor.parent;
        var anchorPos = anchor.mapToItem(null, 0, 0);
        var parentPos = parentItem ? parentItem.mapToItem(null, 0, 0) : { x: 0, y: 0 };
        var safeWidth = Math.min(width, Math.max(1, winW - 2 * margin));
        var safeHeight = Math.min(height, Math.max(1, winH - 2 * margin));
        var x = anchorPos.x + anchor.width - safeWidth;
        x = Math.max(margin, Math.min(x, winW - safeWidth - margin));
        var below = anchorPos.y + anchor.height + gap;
        var above = anchorPos.y - gap - safeHeight;
        var y = below;
        if (below + safeHeight > winH - margin && above >= margin)
            y = above;
        else
            y = Math.min(below, winH - safeHeight - margin);
        y = Math.max(margin, y);
        popup.x = x - parentPos.x;
        popup.y = y - parentPos.y;
    }

    implicitWidth: Math.round(340 * root.d)
    width: parent ? parent.width : implicitWidth
    implicitHeight: Math.max(Math.round(34 * root.d),
        Math.max(labelColumn.implicitHeight, controlSlot.implicitHeight) + Math.round(14 * root.d))

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        onClicked: root.activated()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Math.round(8 * root.d)
        anchors.rightMargin: Math.round(8 * root.d)
        anchors.topMargin: Math.round(6 * root.d)
        anchors.bottomMargin: Math.round(6 * root.d)
        spacing: Math.round(10 * root.d)

        ColumnLayout {
            id: labelColumn
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Math.round(2 * root.d)

            StyledText {
                Layout.fillWidth: true
                text: root.label
                wrapMode: Text.Wrap
                color: OverlayLook.colOnLayer1
                font.family: OverlayLook.fontMain
                font.pixelSize: OverlayLook.typeBody
                font.weight: Font.Medium
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.error.length > 0
                text: root.error
                wrapMode: Text.Wrap
                color: OverlayLook.colError
                font.family: OverlayLook.fontMain
                font.pixelSize: OverlayLook.typeFootnote
            }
        }

        RowLayout {
            id: controlSlot
            Layout.alignment: Qt.AlignVCenter
            spacing: Math.round(4 * root.d)
        }
    }
}
