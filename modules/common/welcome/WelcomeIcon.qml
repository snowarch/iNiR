import QtQuick
import qs.modules.common.widgets

// A glyph in the family's own icon set; the wizard names it once, by its Material name.
Item {
    id: glyph
    readonly property var root: WelcomeHost.wizard
    property string text: ""
    property real iconSize: 18
    property color color: root.welcomeAccent
    implicitWidth: iconSize
    implicitHeight: iconSize

    Loader {
        readonly property var spec: glyph
        anchors.centerIn: parent
        sourceComponent: glyph.root.familyWelcome?.icon ?? symbol
    }
    Component {
        id: symbol
        MaterialSymbol {
            text: glyph.text
            iconSize: glyph.iconSize
            color: glyph.color
        }
    }
}
