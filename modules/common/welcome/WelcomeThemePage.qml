import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.glyph

Flickable {
    id: page
    readonly property var root: WelcomeHost.wizard
    readonly property int columns: width < 560 ? 2 : width < 760 ? 4 : 5
    readonly property int gap: root.compact ? 8 : 10
    readonly property bool styled: root.stylePresets.length > 0
    readonly property int rows: page.styled ? Math.ceil((root.stylePresets.length + 1) / page.columns) : 0
    readonly property real stripHeight: page.styled ? (root.compact ? 88 : 104)
        : Math.max(180, height - topMargin - bottomMargin - header.implicitHeight - column.spacing)
    width: root.stepWidth
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight + topMargin + bottomMargin > height
    topMargin: root.compact ? 8 : 12
    bottomMargin: 8

    Popup {
        id: picker
        parent: Overlay.overlay
        width: parent?.width ?? 0
        height: parent?.height ?? 0
        padding: 0
        modal: true
        dim: false
        focus: true
        background: Item {}
        contentItem: Loader {
            active: picker.visible
            focus: true
            sourceComponent: FilePickerSheet {
                title: Translation.tr("Pick a wallpaper")
                startFolder: Directories.picturesPath
                nameFilters: [Translation.tr("Wallpapers") + " (" + Wallpapers.extensions.map(ext => "*." + ext).join(" ") + ")"]
                onChosen: path => {
                    picker.close()
                    Wallpapers.applySelectionTarget(path, Wallpapers.familyTarget(), Appearance.m3colors.darkmode, "")
                }
                onCancelled: picker.close()
            }
        }
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: root.compact ? 10 : 14

        GridLayout {
            id: styles
            visible: page.styled
            Layout.fillWidth: true
            columns: page.columns
            columnSpacing: page.gap
            rowSpacing: page.gap
            readonly property real cell: (page.width - page.gap * (page.columns - 1)) / page.columns

            Repeater {
                model: page.root.stylePresets
                WelcomePoster {
                    id: preset
                    required property var modelData
                    required property int index
                    readonly property bool broad: index === 0
                    Layout.fillWidth: false
                    Layout.columnSpan: preset.broad ? 2 : 1
                    Layout.preferredWidth: preset.broad ? 2 * styles.cell + page.gap : styles.cell
                    Layout.preferredHeight: page.columns < 5 ? 160 : Math.max(136, Math.floor((page.height - page.topMargin
                        - page.bottomMargin - page.stripHeight - header.implicitHeight - 2 * column.spacing
                        - page.gap * (page.rows - 1)) / page.rows))
                    title: modelData.name
                    detail: page.root.familyWelcome?.styleLine(modelData.id) ?? ""
                    badge: preset.broad ? Translation.tr("Recommended") : ""
                    selected: page.root.effectiveStylePreset === modelData.id
                    onClicked: page.root.applyStylePreset(modelData.id)
                    art: Component {
                        Loader {
                            readonly property string look: preset.modelData.globalStyle
                            readonly property real head: preset.wordsBottom + 10
                            readonly property real radius: preset.buttonRadius
                            sourceComponent: page.root.familyWelcome?.styleArt ?? null
                        }
                    }
                }
            }
        }

        RowLayout {
            id: header
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                visible: page.width >= 660
                spacing: 0
                WelcomeText {
                    Layout.fillWidth: true
                    text: Translation.tr("Wallpaper")
                    font.pixelSize: root.welcomeFontBody
                    font.weight: Font.DemiBold
                    color: root.welcomeOnSurface
                    elide: Text.ElideRight
                }
                WelcomeText {
                    Layout.fillWidth: true
                    text: Translation.tr("Colors update automatically")
                    font.pixelSize: root.welcomeFontMeta
                    color: root.welcomeSecondaryText
                    elide: Text.ElideRight
                }
            }
            WelcomeActionButton {
                label: Translation.tr("Choose file")
                compact: true
                onClicked: picker.open()
            }
            WelcomeSegmentedControl {
                Layout.fillWidth: page.width < 660
                Layout.preferredWidth: 280
                Layout.maximumWidth: page.width * 0.6
                currentValue: (root.familyLook?.welcomeDark ?? Appearance.m3colors.darkmode) ? "dark" : "light"
                options: [
                    { displayName: Translation.tr("Light"), icon: "light_mode", value: "light" },
                    { displayName: Translation.tr("Dark"), icon: "dark_mode", value: "dark" }
                ]
                onSelected: value => MaterialThemeLoader.setDarkMode(value === "dark")
            }
        }

        ListView {
            id: strip
            property list<string> found: []
            readonly property real cell: Math.round(page.stripHeight * (page.styled ? 1.7 : 0.86))
            readonly property int full: Math.max(1, Math.ceil((strip.width - strip.cell * 0.35) / (strip.cell + page.gap)))
            readonly property real cardWidth: count > strip.full
                ? Math.floor((strip.width - strip.full * page.gap) / (strip.full + 0.35))
                : (strip.width - (count - 1) * page.gap) / Math.max(1, count)
            Layout.fillWidth: true
            Layout.preferredHeight: page.stripHeight
            orientation: ListView.Horizontal
            spacing: page.gap
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // The installed or personally selected picture can live outside the gallery.
            model: {
                const current = Wallpapers.effectiveWallpaperPath
                const files = Array.from(strip.found)
                return current && !files.includes(current) ? [current, ...files] : files
            }

            Process {
                running: true
                command: ["/usr/bin/env", "find", Directories.wallpapersPath, "-maxdepth", "1", "-type", "f",
                    "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp",
                    "-o", "-iname", "*.avif", ")", "-printf", "%C@\t%p\n"]
                stdout: StdioCollector {
                    onStreamFinished: strip.found = text.split("\n").filter(line => line.length > 0)
                        .sort((a, b) => parseFloat(b) - parseFloat(a)).map(line => line.slice(line.indexOf("\t") + 1))
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                    strip.contentX = Math.max(0, Math.min(Math.max(0, strip.contentWidth - strip.width), strip.contentX - delta))
                }
            }

            delegate: RippleButton {
                id: picture
                required property string modelData
                readonly property bool worn: (Config.options?.background?.wallpaperPath ?? "") === picture.modelData
                width: strip.cardWidth
                height: page.stripHeight
                buttonRadius: root.welcomePlateRadius
                focusRingInward: true
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                Accessible.checkable: true
                Accessible.checked: picture.worn
                colBackground: root.welcomeSurfaceHigh
                colBackgroundHover: root.welcomeSurfaceHigh
                Accessible.name: picture.modelData.slice(picture.modelData.lastIndexOf("/") + 1)
                onClicked: Wallpapers.select(picture.modelData)

                contentItem: ClippingRectangle {
                    anchors.fill: parent
                    radius: picture.buttonRadius
                    color: "transparent"
                    Image {
                        id: still
                        anchors.fill: parent
                        source: `file://${picture.modelData}`
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.height: Math.round(page.stripHeight * 1.5)
                        scale: picture.hovered || picture.activeFocus ? 1.04 : 1
                        Behavior on scale { enabled: Appearance.animationsEnabled; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    }
                    GlyphField {
                        surface: "settings"
                        anchors.fill: parent
                        source: still
                        tracker: picture
                        active: still.status === Image.Ready
                        tint: root.welcomeAccent
                        warmth: root.welcomeSecondary
                    }
                    Rectangle {
                        anchors { right: parent.right; top: parent.top; margins: 9 }
                        visible: picture.worn
                        width: 24
                        height: 24
                        radius: 12
                        color: root.welcomeAccent
                        WelcomeIcon {
                            anchors.centerIn: parent
                            text: "check"
                            iconSize: 15
                            color: root.welcomeOnAccent
                        }
                    }
                }
            }

            WelcomeText {
                anchors.centerIn: parent
                visible: strip.count === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("No wallpapers found in ~/Pictures/Wallpapers").replace("~/Pictures/Wallpapers", Directories.shortHomePath(Directories.wallpapersPath))
                color: root.welcomeSecondaryText
                font.pixelSize: root.welcomeFontMeta
                elide: Text.ElideRight
            }
        }
    }
}
