import QtQuick

Rectangle {
    readonly property color words: "#f6f6f8"

    gradient: Gradient {
        GradientStop { position: 0; color: Qt.rgba(0.02, 0.02, 0.028, 0.86) }
        GradientStop { position: 0.45; color: Qt.rgba(0.02, 0.02, 0.028, 0.36) }
        GradientStop { position: 1; color: "transparent" }
    }
}
