pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

// The left side revisits a choice. The right side leaves setup and opens the
// corresponding surface, with the default key alongside it for next time.
Flickable {
    id: page
    readonly property var root: WelcomeHost.wizard
    readonly property bool narrow: width < 690
    readonly property int gap: root.compact ? 14 : 18
    readonly property int room: height - topMargin - bottomMargin
    width: root.stepWidth
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight + topMargin + bottomMargin > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    readonly property var summary: {
        const rows = []
        if (root.welcomeProfiles)
            rows.push({ label: Translation.tr("Starting point"), value: root.familyWelcome?.startSummary
                ?? (root.profileCustomized ? Translation.tr("Custom") : root.selectedProfileTitle), step: 1 })
        rows.push({ label: Translation.tr("Effects"), value: root.effectivePerformancePreset === "custom"
            ? Translation.tr("Custom") : root.currentPerformancePreset.name, step: 1 })
        if (root.welcomeStyles)
            rows.push({ label: Translation.tr("Style"), value: root.familyWelcome?.styleSummary
                ?? (root.effectiveStylePreset === "custom" ? Translation.tr("Custom") : root.currentStylePreset.name), step: 2 })
        for (const row of root.placementRows) {
            const current = Config.getNestedValue(row.key, row.fallback)
            const choice = row.options.find(option => option.value === current)
            rows.push({ label: row.label, value: choice?.displayName ?? Translation.tr("Custom"), step: 3 })
        }
        return rows
    }

    GridLayout {
        id: column
        width: page.width
        columns: page.narrow ? 1 : 2
        columnSpacing: page.gap
        rowSpacing: page.gap

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            spacing: page.gap

            WelcomeDesk {
                Layout.fillWidth: true
                visible: !page.narrow || page.height >= 355
                Layout.preferredHeight: page.narrow ? Math.min(220, Math.round(page.height * 0.32), Math.round(page.width / page.root.screenAspect))
                    : Math.max(150, page.room - caption.implicitHeight - facts.implicitHeight - 2 * page.gap)
                radius: page.root.welcomePlateRadius
                inset: 0
            }
            RowLayout {
                id: caption
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    WelcomeText {
                        Layout.fillWidth: true
                        text: page.root.familyTitle
                        font.family: page.root.welcomeFontTitle
                        font.pixelSize: page.root.welcomeFontSection + 5
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    WelcomeText {
                        Layout.fillWidth: true
                        text: Translation.tr("You can change any of this later in Settings.")
                        font.pixelSize: page.root.welcomeFontMeta
                        color: page.root.welcomeSecondaryText
                        wrapMode: Text.Wrap
                    }
                }
                WelcomeActionButton {
                    label: Translation.tr("Preview")
                    onClicked: page.root.previewing = true
                }
            }
            WelcomePlate {
                id: facts
                Layout.fillWidth: true
                padding: 6
                Column {
                    width: parent.width
                    Repeater {
                        model: page.summary
                        WelcomeListAction {
                            required property var modelData
                            width: parent.width
                            implicitHeight: page.root.compact ? 42 : 48
                            title: modelData.label
                            value: modelData.value
                            onClicked: Qt.callLater(page.root.go, modelData.step)
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            spacing: page.gap

            WelcomePlate {
                Layout.fillWidth: true
                padding: 6
                Column {
                    id: actions
                    width: parent.width
                    Repeater {
                        id: destinations
                        model: page.root.readyActions
                        WelcomeListAction {
                            required property var modelData
                            width: actions.width
                            implicitHeight: Math.max(58, Math.min(84, Math.floor((page.room - resources.implicitHeight - page.gap - 12)
                                / destinations.count)))
                            materialIcon: modelData.glyph
                            title: modelData.name
                            subtitle: modelData.line
                            shortcut: modelData.keys
                            onClicked: page.root.finishWith(modelData.verb)
                        }
                    }
                }
            }
            Flow {
                id: resources
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: page.root.readyLinks
                    WelcomeActionButton {
                        required property var modelData
                        label: modelData.label
                        compact: true
                        materialIcon: modelData.glyph
                        onClicked: page.root.finishWithUrl(modelData.url)
                    }
                }
            }
        }
    }
}
