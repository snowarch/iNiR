import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A round button on a card.
Rectangle {
    id: key
    property real unit: 1
    property color ink: FamilyStyle.onMedia
    property string symbol
    property real size: 30
    property bool active: false
    signal used()
    width: size * unit
    height: width
    radius: width / 2
    color: active || area.containsMouse ? Qt.alpha(ink, 0.18) : "transparent"
    opacity: enabled ? 1 : 0.35
    scale: area.pressed ? 0.9 : 1
    MaterialSymbol {
        anchors.centerIn: parent
        text: key.symbol
        fill: 1
        iconSize: key.width * 0.6
        color: key.ink
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: key.used()
    }
}
