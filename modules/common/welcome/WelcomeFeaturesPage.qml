import QtQuick
import QtQuick.Layouts
import qs.services

Flickable {
    id: page
    readonly property var root: WelcomeHost.wizard
    readonly property bool narrow: width < 760
    readonly property int gap: root.compact ? 12 : 14
    readonly property bool profiles: root.profileChoices.length > 0
    property real head: 96
    width: root.stepWidth
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    function measure(): void {
        let most = 0
        for (let i = 0; i < choices.count; i++)
            most = Math.max(most, choices.itemAt(i)?.wordsBottom ?? 0)
        if (most > 0) page.head = Math.round(most + 18)
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: root.compact ? 12 : 16

        GridLayout {
            Layout.fillWidth: true
            columns: page.narrow ? 1 : 3
            columnSpacing: page.gap
            rowSpacing: page.gap
            uniformCellWidths: true

            Repeater {
                id: choices
                model: page.profiles ? root.profileChoices : root.performancePresets
                onItemAdded: page.measure()
                WelcomePoster {
                    id: choice
                    required property var modelData
                    required property int index
                    Layout.preferredHeight: page.narrow ? 250 : Math.max(280, page.height - page.topMargin
                        - page.bottomMargin - (page.profiles ? effects.implicitHeight : note.implicitHeight) - column.spacing)
                    title: modelData.name
                    detail: modelData.detail ?? modelData.description
                    badge: modelData.badge ?? ""
                    form: page.root.familyArt
                    presence: [0.48, 0.62, 0.76][index] ?? 0.76
                    selected: page.profiles ? !page.root.profileCustomized && page.root.selectedProfile === modelData.id
                        : page.root.effectivePerformancePreset === modelData.id
                    onClicked: page.profiles ? page.root.applyProfile(modelData.id) : page.root.applyPerformancePreset(modelData.id)
                    onWordsBottomChanged: page.measure()
                    art: page.profiles ? desk : null

                    Component {
                        id: desk
                        WelcomeDesk {
                            look: page.root.familyWelcome?.profileValues(choice.modelData.id) ?? ({})
                            awake: choice.awake
                            radius: choice.buttonRadius
                            head: page.head
                        }
                    }
                }
            }
        }

        RowLayout {
            id: effects
            visible: page.profiles
            Layout.fillWidth: true
            spacing: 16
            WelcomeText {
                text: Translation.tr("Effects")
                font.pixelSize: root.welcomeFontBody
                font.weight: Font.DemiBold
                color: root.welcomeOnSurface
            }
            WelcomeSegmentedControl {
                Layout.fillWidth: true
                currentValue: root.effectivePerformancePreset
                options: root.performancePresets.map(preset => ({
                    displayName: preset.name, icon: preset.icon, value: preset.id
                }))
                onSelected: value => root.applyPerformancePreset(value)
            }
        }

        WelcomeText {
            id: note
            visible: !page.profiles
            Layout.fillWidth: true
            text: root.effectivePerformancePreset === "custom" ? root.currentPerformancePresetDescription
                : Translation.tr("You can change this later in Settings.")
            font.pixelSize: root.welcomeFontCaption
            color: root.welcomeSecondaryText
            elide: Text.ElideRight
        }
    }
}
