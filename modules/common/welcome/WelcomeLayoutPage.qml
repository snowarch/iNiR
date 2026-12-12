import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

Flickable {
    id: page
    readonly property var root: WelcomeHost.wizard
    readonly property bool narrow: width < 760
    readonly property int gap: root.compact ? 12 : 14
    readonly property int rows: root.placementRows.length
    readonly property real rowHeight: (height - topMargin - bottomMargin - column.spacing * (rows - 1)) / Math.max(1, rows)
    width: root.stepWidth
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    ColumnLayout {
        id: column
        width: parent.width
        spacing: root.compact ? 14 : 18

        Repeater {
            model: page.rows
            ColumnLayout {
                id: group
                required property int index
                readonly property var row: page.root.placementRows[index] ?? ({ options: [] })
                Layout.fillWidth: true
                spacing: 8

                WelcomeText {
                    id: label
                    text: group.row.label ?? ""
                    font.pixelSize: page.root.welcomeFontBody
                    font.weight: Font.DemiBold
                    color: page.root.welcomeOnSurface
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: page.narrow ? 2 : Math.max(1, group.row.options.length)
                    columnSpacing: page.gap
                    rowSpacing: page.gap
                    uniformCellWidths: true

                    Repeater {
                        model: group.row.options
                        WelcomePoster {
                            id: option
                            required property var modelData
                            Layout.preferredHeight: page.narrow ? 170
                                : Math.max(160, Math.floor(page.rowHeight - label.implicitHeight - group.spacing))
                            title: modelData.displayName
                            selected: Config.getNestedValue(group.row.key, group.row.fallback) === modelData.value
                            onClicked: page.root.setProfileFeature(group.row.key, modelData.value)
                            art: Component {
                                WelcomeDesk {
                                    look: ({ [group.row.key]: option.modelData.value })
                                    awake: option.awake
                                    radius: option.buttonRadius
                                    head: option.wordsBottom + 12
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
