import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

Flickable {
    id: welcomeFlickable
    readonly property var root: WelcomeHost.wizard
    readonly property bool narrow: width < 700
    readonly property int gap: root.compact ? 12 : 14
    width: root.stepWidth
    contentHeight: welcomeColumn.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    ColumnLayout {
        id: welcomeColumn
        width: parent.width
        spacing: root.compact ? 12 : 16

        GridLayout {
            id: families
            Layout.fillWidth: true
            columns: welcomeFlickable.narrow ? 2 : Math.max(1, Plugins.families.length)
            columnSpacing: welcomeFlickable.gap
            rowSpacing: welcomeFlickable.gap
            uniformCellWidths: true

            Repeater {
                model: Plugins.families
                WelcomePoster {
                    required property string modelData
                    readonly property var manifest: Plugins.manifests[modelData] ?? ({})
                    Layout.preferredHeight: welcomeFlickable.narrow ? 260
                        : Math.max(280, welcomeFlickable.height - welcomeFlickable.topMargin
                            - welcomeFlickable.bottomMargin - note.implicitHeight - welcomeColumn.spacing)
                    title: String(manifest.name ?? modelData)
                    detail: Translation.tr(String(manifest.tagline ?? ""))
                    form: String(manifest.art ?? "bloom")
                    selected: root.family === modelData
                    id: poster
                    onClicked: root.chooseFamily(modelData, poster)
                }
            }
        }

        WelcomeText {
            id: note
            Layout.fillWidth: true
            horizontalAlignment: root.familyWelcome?.centred ? Text.AlignHCenter : Text.AlignLeft
            text: Translation.tr("You can change this later in Settings.")
            font.pixelSize: root.welcomeFontCaption
            color: root.welcomeSecondaryText
            elide: Text.ElideRight
        }
    }
}
