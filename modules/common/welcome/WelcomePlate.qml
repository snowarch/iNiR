import QtQuick

// A quiet group on the family's frame: its own plate (`plate` of its welcome part), or a tonal one.
Item {
    id: plate
    readonly property var root: WelcomeHost.wizard
    default property alias content: holder.data
    property real padding: 18
    implicitHeight: holder.childrenRect.height + 2 * padding

    Loader {
        anchors.fill: parent
        sourceComponent: plate.root.familyWelcome?.plate ?? base
    }
    Component {
        id: base
        Rectangle {
            radius: plate.root.welcomePlateRadius
            color: plate.root.welcomeQuietFill.a > 0 ? plate.root.welcomeQuietFill : plate.root.welcomeSurfaceHighest
        }
    }
    Item {
        id: holder
        x: plate.padding
        y: plate.padding
        width: plate.width - 2 * plate.padding
        height: plate.height - 2 * plate.padding
    }
}
