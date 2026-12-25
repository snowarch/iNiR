pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Flickable {
    id: welcomeFlickable
    readonly property var root: WelcomeHost.wizard
    // At high scale, keep the family choices and accessibility controls above the fold.
    // Preview still reveals the full desktop even when there is no room for a miniature.
    readonly property bool shortView: height < 385 && width >= 490
    readonly property bool split: !shortView && width >= 760 && width > height * 1.5
    readonly property bool narrow: split || (!shortView && width < 650)
    readonly property int gap: welcomeFlickable.root.compact ? 12 : 16
    readonly property int room: Math.max(154, height - topMargin - bottomMargin - tools.implicitHeight - gap)
    readonly property int rows: Math.max(1, Math.ceil(Plugins.families.length / families.columns))
    readonly property int tileHeight: split ? Math.floor((room - gap * (rows - 1)) / rows)
        : shortView ? Math.min(172, Math.max(86, Math.floor((room - legend.implicitHeight) / rows - gap)))
        : narrow ? 108 : Math.min(176, Math.max(110, Math.round(room * 0.28)))
    width: welcomeFlickable.root.stepWidth
    contentHeight: welcomeColumn.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight + topMargin + bottomMargin > height
    topMargin: welcomeFlickable.root.compact ? 8 : 12
    bottomMargin: 8

    ColumnLayout {
        id: welcomeColumn
        width: welcomeFlickable.width
        spacing: welcomeFlickable.gap

        GridLayout {
            Layout.fillWidth: true
            columns: welcomeFlickable.split ? 2 : 1
            columnSpacing: welcomeFlickable.gap * 2
            rowSpacing: welcomeFlickable.gap

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                spacing: welcomeFlickable.gap
                Loader {
                    active: !welcomeFlickable.shortView
                    visible: active
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(152, welcomeFlickable.room - legend.implicitHeight
                        - welcomeFlickable.gap - (welcomeFlickable.split ? 0 : families.implicitHeight + welcomeFlickable.gap))
                    sourceComponent: welcomeFlickable.root.familyWelcome?.screenPreview ?? desktop
                    Component {
                        id: desktop
                        WelcomeDesk {
                            inset: 0
                            radius: welcomeFlickable.root.welcomePlateRadius
                        }
                    }
                }
                RowLayout {
                    id: legend
                    Layout.fillWidth: true
                    spacing: 14
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        WelcomeText {
                            Layout.fillWidth: true
                            text: welcomeFlickable.root.familyTitle
                            font.family: welcomeFlickable.root.welcomeFontTitle
                            font.pixelSize: welcomeFlickable.root.welcomeFontSection + 5
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        WelcomeText {
                            Layout.fillWidth: true
                            text: Translation.tr(String(Plugins.manifests[welcomeFlickable.root.family]?.tagline ?? ""))
                            color: welcomeFlickable.root.welcomeSecondaryText
                            font.pixelSize: welcomeFlickable.root.welcomeFontCaption
                            wrapMode: Text.WordWrap
                        }
                    }
                    WelcomeActionButton {
                        label: Translation.tr("Preview")
                        onClicked: welcomeFlickable.root.previewing = true
                    }
                }
            }

            GridLayout {
                id: families
                Layout.fillWidth: true
                Layout.preferredWidth: 2
                columns: welcomeFlickable.narrow ? 2 : Math.max(1, Plugins.families.length)
                columnSpacing: welcomeFlickable.gap
                rowSpacing: welcomeFlickable.gap
                uniformCellWidths: true
                Repeater {
                    id: cards
                    model: Plugins.families
                    WelcomePoster {
                        id: poster
                        required property int index
                        required property string modelData
                        readonly property var manifest: Plugins.manifests[modelData] ?? ({})
                        Layout.preferredHeight: welcomeFlickable.tileHeight
                        Layout.preferredWidth: 1
                        // Two to a row, an odd last one takes the whole row.
                        Layout.columnSpan: families.columns === 2 && index === cards.count - 1 && index % 2 === 0 ? 2 : 1
                        title: String(manifest.name ?? modelData)
                        form: String(manifest.art ?? "bloom")
                        selected: welcomeFlickable.root.family === modelData
                        Accessible.description: Translation.tr(String(manifest.tagline ?? ""))
                        focusPolicy: selected ? Qt.TabFocus : Qt.NoFocus
                        onClicked: welcomeFlickable.root.chooseFamily(modelData, poster)
                        function moveTo(i: int): void {
                            if (i >= 0 && i < cards.count)
                                cards.itemAt(i).forceActiveFocus(Qt.TabFocusReason)
                        }
                        Keys.onLeftPressed: moveTo(index - 1)
                        Keys.onRightPressed: moveTo(index + 1)
                        Keys.onUpPressed: moveTo(index - families.columns)
                        Keys.onDownPressed: moveTo(index + families.columns)
                    }
                }
            }
        }

        RowLayout {
            id: tools
            Layout.fillWidth: true
            spacing: welcomeFlickable.gap
            RippleButton {
                id: language
                Layout.maximumWidth: Math.max(110, (welcomeFlickable.width - 2 * tools.spacing) / 2)
                implicitWidth: languageName.implicitWidth + 80
                implicitHeight: 42
                buttonRadius: welcomeFlickable.root.welcomeControlRadius
                colBackground: welcomeFlickable.root.welcomeSurfaceHighest
                colBackgroundHover: welcomeFlickable.root.welcomeAccentHover
                Accessible.name: Translation.tr("Language") + " · " + languageName.text
                focusRingInward: true
                onClicked: languages.open()
                Keys.onReturnPressed: languages.open()
                Keys.onEnterPressed: languages.open()
                contentItem: RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8
                    WelcomeIcon { text: "language"; iconSize: 20 }
                    WelcomeText {
                        id: languageName
                        Layout.fillWidth: true
                        text: Translation.languageDisplayName(Translation.catalogLocale)
                        font.pixelSize: welcomeFlickable.root.welcomeFontCaption
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    WelcomeIcon { text: "keyboard_arrow_down"; iconSize: 18; color: welcomeFlickable.root.welcomeSecondaryText }
                }
                Popup {
                    id: languages
                    focus: true
                    modal: true
                    dim: false
                    padding: 6
                    width: Math.min(320, welcomeFlickable.width)
                    height: Math.min(380, welcomeFlickable.height - language.height - 14, list.contentHeight + 2 * padding)
                    y: -height - 6
                    onOpened: {
                        list.currentIndex = Math.max(0, list.model.indexOf(Config.options.language.ui))
                        list.positionViewAtIndex(list.currentIndex, ListView.Contain)
                        list.forceActiveFocus(Qt.TabFocusReason)
                    }
                    onClosed: language.forceActiveFocus()
                    background: Rectangle {
                        color: welcomeFlickable.root.welcomeSurfaceRaised
                        radius: welcomeFlickable.root.welcomePlateRadius
                    }
                    contentItem: ListView {
                        id: list
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: ["auto"].concat(Translation.allAvailableLanguages)
                        ScrollBar.vertical: StyledScrollBar {}
                        function choose(code: string): void {
                            languages.close()
                            Config.setNestedValue("language.ui", code)
                        }
                        Keys.onReturnPressed: choose(model[currentIndex])
                        Keys.onEnterPressed: choose(model[currentIndex])
                        Keys.onSpacePressed: choose(model[currentIndex])
                        delegate: WelcomeChoiceRow {
                            required property int index
                            required property string modelData
                            width: list.width
                            compactRow: true
                            title: modelData === "auto" ? Translation.tr("Automatic") : Translation.languageDisplayName(modelData)
                            symbol: "language"
                            selected: Config.options.language.ui === modelData
                            Accessible.name: title
                            activeFocusOnTab: false
                            focusRingInward: true
                            focusRingShown: list.activeFocus && list.currentIndex === index
                            onClicked: list.choose(modelData)
                        }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            RippleButton {
                id: motion
                readonly property bool reduced: Config.options.performance.reduceAnimations
                implicitHeight: 42
                implicitWidth: motionText.implicitWidth + 56
                Layout.maximumWidth: Math.max(96, (welcomeFlickable.width - 2 * tools.spacing) / 2)
                buttonRadius: welcomeFlickable.root.welcomeControlRadius
                colBackground: reduced ? welcomeFlickable.root.welcomeAccentContainer : "transparent"
                colBackgroundHover: welcomeFlickable.root.welcomeAccentHover
                focusRingInward: true
                Accessible.role: Accessible.CheckBox
                Accessible.name: motionText.text
                Accessible.checked: reduced
                onClicked: Config.setNestedValue("performance.reduceAnimations", !reduced)
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                contentItem: RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8
                    WelcomeIcon { text: motion.reduced ? "check" : "speed"; iconSize: 20; color: motionText.color }
                    WelcomeText {
                        id: motionText
                        Layout.fillWidth: true
                        text: Translation.tr("Reduce animations")
                        font.pixelSize: welcomeFlickable.root.welcomeFontCaption
                        font.weight: Font.Medium
                        color: motion.reduced ? welcomeFlickable.root.welcomeOnAccentContainer : welcomeFlickable.root.welcomeSecondaryText
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
