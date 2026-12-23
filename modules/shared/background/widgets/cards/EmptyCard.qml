pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

Item {
    id: card
    required property real rounding
    Rectangle {
        anchors.fill: parent
        visible: card.surface.original
        radius: card.rounding * card.unit
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(FamilyStyle.inkOnLight, Qt.alpha(card.tint, 0.22)) }
            GradientStop { position: 1; color: FamilyStyle.inkOnLight }
        }
    }
    required property bool music
    required property string size
    required property real unit
    required property DeckFrame surface
    readonly property bool wide: size === "medium"
    readonly property bool large: size === "large"
    readonly property color tint: surface.accent
    implicitWidth: Math.round((large ? 248 : wide ? 332 : music ? 152 : 160) * unit)
    implicitHeight: Math.round((large ? 348 : music ? 160 : 164) * unit)
    Loader {
        id: art
        width: (card.large ? 184 : card.wide ? 114 : 82) * card.unit
        height: width
        x: card.wide ? 20 * card.unit : (card.width - width) / 2
        y: card.wide ? (card.height - height) / 2 : (card.height - height - label.height - gap) / 2
        readonly property real gap: (card.large ? 26 : 10) * card.unit
        sourceComponent: card.surface.readout ? glyph : card.music ? record : folder
    }

    Component {
        id: glyph
        MaterialSymbol {
            text: card.music ? "music_note" : "folder_open"
            color: card.surface.secondary
            iconSize: art.width * 0.54
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    StyledText {
        id: label
        x: card.wide ? art.x + art.width + 12 * card.unit : 10 * card.unit
        width: card.width - x - (card.wide ? 20 : 10) * card.unit
        y: card.wide ? (card.height - height) / 2 : art.y + art.height + art.gap
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: card.music ? Translation.tr("Nothing playing") : Translation.tr("Nothing here yet")
        textFormat: Text.PlainText
        color: card.surface.ink
        font.family: card.surface.typeface
        font.pixelSize: (card.large ? FamilyStyle.typeTitle : card.wide ? FamilyStyle.typeLabel : FamilyStyle.typeMeta) * card.unit
        font.weight: Font.DemiBold
    }

    Component {
        id: record
        Rectangle {
            id: disc
            radius: width / 2
            rotation: -32
            gradient: Gradient {
                GradientStop { position: 0; color: FamilyStyle.inkOnLight }
                GradientStop { position: 0.32; color: Qt.tint(FamilyStyle.inkOnLight, Qt.alpha(card.tint, 0.25)) }
                GradientStop { position: 0.48; color: FamilyStyle.inkOnLight }
                GradientStop { position: 0.75; color: Qt.tint(FamilyStyle.inkOnLight, Qt.alpha(card.tint, 0.16)) }
                GradientStop { position: 1; color: FamilyStyle.inkOnLight }
            }
            Repeater {
                model: 8
                Rectangle {
                    required property int index
                    anchors.centerIn: parent
                    width: disc.width * (0.96 - index * 0.073)
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: Qt.alpha(card.tint, 0.15)
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: disc.width * 0.38
                height: width
                radius: width / 2
                color: card.tint
                Rectangle {
                    anchors.centerIn: parent
                    width: disc.width * 0.07
                    height: width
                    radius: width / 2
                    color: FamilyStyle.inkOnLight
                }
            }
        }
    }

    Component {
        id: folder
        Item {
            id: papers
            readonly property real u: width / 100
            Rectangle {
                x: 5 * papers.u; y: 22 * papers.u
                width: 90 * papers.u; height: 62 * papers.u
                radius: 9 * papers.u
                color: Qt.darker(card.tint, 1.55)
            }
            Rectangle {
                x: 14 * papers.u; y: 15 * papers.u
                width: 62 * papers.u; height: 52 * papers.u
                radius: 5 * papers.u
                rotation: -10
                color: card.tint
            }
            Rectangle {
                x: 25 * papers.u; y: 18 * papers.u
                width: 60 * papers.u; height: 48 * papers.u
                radius: 5 * papers.u
                rotation: 9
                color: FamilyStyle.onMedia
                Repeater {
                    model: 2
                    Rectangle {
                        required property int index
                        x: 8 * papers.u; y: (9 + 7 * index) * papers.u
                        width: (36 - index * 12) * papers.u; height: 3 * papers.u
                        radius: height / 2
                        color: Qt.alpha(FamilyStyle.inkOnLight, 0.32)
                    }
                }
            }
            Rectangle {
                x: 5 * papers.u; y: 38 * papers.u
                width: 90 * papers.u; height: 48 * papers.u
                radius: 9 * papers.u
                gradient: Gradient {
                    GradientStop { position: 0; color: card.tint }
                    GradientStop { position: 1; color: Qt.darker(card.tint, 1.24) }
                }
            }
        }
    }
}
