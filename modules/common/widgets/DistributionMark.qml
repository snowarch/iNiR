import QtQuick
import QtQuick.Effects
import Quickshell
import qs.services

// Use the same bundled symbolic OS mark in the bar and its icon picker.
Item {
    id: root
    required property int size
    required property color ink
    implicitWidth: root.size
    implicitHeight: root.size
    Image {
        id: mark
        anchors.fill: parent
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        layer.enabled: true
        source: Quickshell.shellPath("assets/icons/" + (SystemInfo.distroIcon || "linux-symbolic") + ".svg")
        visible: false
    }
    Rectangle {
        id: paint
        anchors.fill: parent
        color: root.ink
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: paint
        maskEnabled: true
        maskSource: mark
    }
}
