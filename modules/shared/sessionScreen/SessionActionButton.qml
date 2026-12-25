import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A way out: a shape and its name. Chosen, the shape opens into a cookie and takes the accent; the styles with drawn
// corners keep theirs.
MouseArea {
    id: root

    property string icon
    property string label
    property bool chosen: false
    signal pointed()

    readonly property bool expressive: !Appearance.zzzEverywhere && !Appearance.regaliaEverywhere && !Appearance.inirEverywhere
        && !Appearance.angelEverywhere && !Appearance.editorialEverywhere
    readonly property color face: root.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
    readonly property color ink: root.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer

    implicitHeight: plate.height + 10 + words.height
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    onPositionChanged: root.pointed()

    Item {
        id: plate
        anchors.horizontalCenter: parent.horizontalCenter
        width: 88
        height: 88
        scale: root.pressed ? 0.94 : 1
        Behavior on scale {
            enabled: Appearance.animationsEnabled
            NumberAnimation { duration: Appearance.animation.clickBounce.duration; easing.type: Appearance.animation.clickBounce.type; easing.bezierCurve: Appearance.animation.clickBounce.bezierCurve }
        }
        Loader {
            anchors.fill: parent
            active: root.expressive
            sourceComponent: MaterialShape {
                shape: root.chosen ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Square
                color: root.face
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: !root.expressive
            radius: Appearance.angelEverywhere ? Appearance.angel.roundingNormal : Appearance.rounding.normal
            color: root.face
            Behavior on color { enabled: Appearance.colourFades; ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve } }
        }
    }
    MaterialSymbol {
        anchors.centerIn: plate
        text: root.icon
        iconSize: 34
        fill: root.chosen ? 1 : 0
        color: root.ink
    }
    StyledText {
        id: words
        anchors.top: plate.bottom
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width + 6
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: root.chosen ? Font.DemiBold : Font.Medium
        color: Appearance.colors.colOnLayer1
    }
}
