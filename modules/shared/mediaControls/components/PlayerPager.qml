pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Mpris
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services

Item {
    id: root
    property color color: Appearance.colors.colOnLayer0
    property real dot: 6
    property string tipPosition: "top"
    readonly property list<MprisPlayer> players: MprisController.selectablePlayers
    readonly property bool shown: root.players.length > 1
    readonly property real gap: Math.round(root.dot * 0.75)
    readonly property real cell: Math.max(Math.round(root.dot * 3), 16)

    visible: root.shown
    implicitWidth: root.shown ? row.implicitWidth : 0
    implicitHeight: root.shown ? root.cell : 0

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: root.players

            delegate: Item {
                id: page
                required property MprisPlayer modelData
                required property int index
                readonly property bool current: page.modelData === MprisController.activePlayer
                readonly property bool hovered: pageHover.hovered
                width: pill.width + (page.index < root.players.length - 1 ? root.gap : 0)
                height: root.cell

                Rectangle {
                    id: pill
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.current ? Math.round(root.dot * 2.5) : root.dot
                    height: root.dot
                    radius: root.dot / 2
                    color: page.current ? root.color
                        : ColorUtils.applyAlpha(root.color, page.hovered ? 0.6 : 0.36)
                    Behavior on width {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }
                    Behavior on color {
                        enabled: Appearance.animationsEnabled
                        ColorAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }
                }

                HoverHandler {
                    id: pageHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: MprisController.setActivePlayer(page.modelData)
                }
                StyledToolTip {
                    position: root.tipPosition
                    text: [MprisController.titleOf(page.modelData), MprisController.playerDisplayName(page.modelData)].filter(part => part.length > 0).join(" · ")
                }
            }
        }
    }
}
