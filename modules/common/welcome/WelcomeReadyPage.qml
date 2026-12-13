pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions

// The last step: the family lit, carrying what was chosen; beside it the keys to remember and three doors.
Flickable {
    id: page
    readonly property var root: WelcomeHost.wizard
    readonly property bool narrow: width < 620
    readonly property int gap: root.compact ? 12 : 14
    readonly property bool roomy: height > 575
    width: root.stepWidth
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    readonly property var summary: [
        root.welcomeProfiles ? { label: Translation.tr("Starting point"), value: root.familyWelcome?.startSummary ?? root.selectedProfileTitle } : null,
        root.welcomeStyles ? { label: Translation.tr("Style"), value: root.familyWelcome?.styleSummary
            ?? (root.effectiveStylePreset === "custom" ? Translation.tr("Custom") : root.currentStylePreset.name) } : null,
        { label: Translation.tr("Effects"), value: root.effectivePerformancePreset === "custom" ? Translation.tr("Custom") : root.currentPerformancePreset.name }
    ].filter(row => row !== null && String(row.value ?? "").length > 0)

    GridLayout {
        id: column
        width: parent.width
        columns: page.narrow ? 1 : 2
        columnSpacing: page.gap
        rowSpacing: page.gap

        WelcomePoster {
            id: poster
            Layout.preferredWidth: 10
            Layout.preferredHeight: page.narrow ? 260 : Math.max(side.implicitHeight, page.height - page.topMargin - page.bottomMargin)
            title: page.root.familyTitle
            detail: Translation.tr("You can change any of this later in Settings.")
            form: page.root.familyArt
            lit: true
            onClicked: page.root.finishWith(["ipc", "settings", "open"])
        }

        ColumnLayout {
            id: side
            Layout.fillWidth: true
            Layout.preferredWidth: 13
            Layout.alignment: Qt.AlignTop
            spacing: page.gap

            WelcomePlate {
                Layout.fillWidth: true
                padding: page.root.compact ? 16 : 20
                Row {
                    id: facts
                    width: parent.width
                    spacing: 18
                    Repeater {
                        model: page.summary
                        Column {
                            id: fact
                            required property var modelData
                            width: (facts.width - 18 * (page.summary.length - 1)) / Math.max(1, page.summary.length)
                            spacing: 3
                            WelcomeText {
                                width: parent.width
                                text: fact.modelData.label
                                font.pixelSize: page.root.welcomeFontMeta
                                color: page.root.welcomeSecondaryText
                                elide: Text.ElideRight
                            }
                            WelcomeText {
                                width: parent.width
                                text: fact.modelData.value
                                font.family: page.root.welcomeFontTitle
                                font.pixelSize: page.root.welcomeFontSection
                                font.weight: Font.DemiBold
                                color: page.root.welcomeOnSurface
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            WelcomePlate {
                Layout.fillWidth: true
                padding: page.root.compact ? 16 : 20
                Column {
                    width: parent.width
                    spacing: 12
                    WelcomeText {
                        text: Translation.tr("Keyboard")
                        font.family: page.root.welcomeFontTitle
                        font.pixelSize: page.root.welcomeFontSection
                        font.weight: Font.DemiBold
                        color: page.root.welcomeOnSurface
                    }
                    Grid {
                        width: parent.width
                        columns: 2
                        columnSpacing: 18
                        rowSpacing: page.roomy ? 20 : 12
                        Repeater {
                            model: [
                                { keys: "Super+Space", words: Translation.tr("App launcher") },
                                { keys: "Super+/", words: Translation.tr("All shortcuts") },
                                { keys: CompositorService.isJay ? "Super+S" : "Super+,", words: Translation.tr("Settings") },
                                { keys: "Super+V", words: Translation.tr("Clipboard history") }
                            ]
                            Column {
                                id: bind
                                required property var modelData
                                width: (parent.width - 18) / 2
                                spacing: 5
                                Row {
                                    spacing: 4
                                    Repeater {
                                        model: bind.modelData.keys.split("+")
                                        WelcomeKey { required property string modelData; key: modelData }
                                    }
                                }
                                WelcomeText {
                                    width: parent.width
                                    text: bind.modelData.words
                                    font.pixelSize: page.root.welcomeFontCaption
                                    color: page.root.welcomeSecondaryText
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            WelcomePlate {
                Layout.fillWidth: true
                padding: 6
                Column {
                    width: parent.width
                    Repeater {
                        model: [
                            { icon: "tune", label: Translation.tr("Open quick settings"), sub: Translation.tr("Network, audio and brightness"), target: "controlPanel" },
                            { icon: "wallpaper", label: Translation.tr("Pick a wallpaper"), sub: Translation.tr("Choose a background"), target: "wallpaperSelector" },
                            { icon: "keyboard", label: Translation.tr("Show all shortcuts"), sub: Translation.tr("Open the full shortcut list"), target: "cheatsheet" }
                        ]
                        WelcomeListAction {
                            required property var modelData
                            width: parent.width
                            implicitHeight: page.roomy ? 68 : 54
                            materialIcon: modelData.icon
                            title: modelData.label
                            subtitle: modelData.sub
                            onClicked: page.root.finishWith(["ipc", modelData.target, "open"])
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { label: Translation.tr("Docs"), icon: "menu_book", url: "https://inir.space/docs/" },
                        { label: Translation.tr("Troubleshoot"), icon: "open_in_new", url: "https://inir.space/docs/limitations/" },
                        { label: Translation.tr("Report"), icon: "bug_report", url: "https://github.com/snowarch/inir/issues" }
                    ]
                    WelcomeActionButton {
                        required property var modelData
                        label: modelData.label
                        materialIcon: modelData.icon
                        onClicked: Qt.openUrlExternally(modelData.url)
                    }
                }
            }
        }
    }
}
