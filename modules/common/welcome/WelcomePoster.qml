import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.glyph
import qs.modules.common.functions

RippleButton {
    id: poster
    readonly property var root: WelcomeHost.wizard

    property string title: ""
    property string detail: ""
    property string badge: ""
    property string form: "bloom"
    property bool selected: false
    property real presence: 1
    property Component art: null
    /// Lit with nobody on it.
    property bool lit: false
    readonly property color ground: "#050507"
    readonly property color words: shade.words
    readonly property color quiet: "#b9b9c3"
    readonly property bool awake: poster.lit || poster.selected || poster.hovered || poster.activeFocus
    readonly property bool wide: poster.width > poster.height * 1.15
    readonly property bool small: poster.width < 250 || poster.height < 190
    readonly property int pad: poster.width < 155 ? 9 : poster.small ? 15 : 20
    readonly property real wordsBottom: poster.pad + words.implicitHeight

    Layout.fillWidth: true
    buttonRadius: root.welcomePlateRadius
    colBackground: poster.ground
    colBackgroundHover: poster.ground
    colRipple: ColorUtils.applyAlpha(poster.words, 0.1)
    focusRingInward: true
    Accessible.checkable: true
    Accessible.checked: poster.selected
    Keys.onReturnPressed: poster.click()
    Keys.onEnterPressed: poster.click()
    Accessible.name: poster.title
    Accessible.description: poster.detail

    contentItem: Item {
        anchors.fill: parent

        Loader {
            anchors.fill: parent
            sourceComponent: poster.art ?? formArt
        }
        Component {
            id: formArt
            LightForm {
                readonly property int kind: Math.max(0, kinds.indexOf(poster.form))
                form: poster.form
                tint: poster.root.welcomeAccent
                warmth: poster.root.welcomeSecondary
                ground: poster.ground
                awake: poster.awake
                radius: poster.buttonRadius
                reach: [0.74, 0.78, 0.6, 0.64, 0.7][kind] * poster.presence
                angle: [0.5, 0, 0, -0.24, 0][kind]
                centre: poster.wide ? Qt.point(0.8, 0.66)
                    : Qt.point([0.66, 0.7, 0.72, 0.68, 0.66][kind], [0.76, 0.78, 0.76, 0.75, 0.74][kind])
                tracker: poster
            }
        }

        PosterShade {
            id: shade
            visible: !poster.art
            anchors.fill: parent
            radius: poster.buttonRadius
        }

        Rectangle {
            anchors.fill: parent
            visible: poster.root.familyWelcome?.chosenFrame === true && poster.selected
            radius: poster.buttonRadius
            color: "transparent"
            border.width: 2
            border.color: poster.root.welcomeAccent
        }

        ColumnLayout {
            id: words
            x: poster.pad
            y: poster.pad
            width: parent.width - 2 * poster.pad
            spacing: poster.small ? 2 : 4
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                WelcomeText {
                    Layout.fillWidth: true
                    text: poster.title
                    font.family: poster.root.welcomeFontTitle
                    font.pixelSize: poster.width < 155 ? 15 : poster.small ? 17 : 23
                    font.weight: Font.DemiBold
                    font.letterSpacing: poster.small ? -0.2 : -0.4
                    color: poster.words
                    elide: Text.ElideRight
                }
                WelcomeText {
                    visible: poster.badge.length > 0 && !poster.selected
                    text: poster.badge
                    font.pixelSize: poster.root.welcomeFontMeta
                    color: poster.quiet
                }
                Rectangle {
                    visible: opacity > 0
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    color: ColorUtils.glow(poster.root.welcomeAccent)
                    opacity: poster.selected ? 1 : 0
                    WelcomeIcon {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: 16
                        color: poster.ground
                    }
                    Behavior on opacity {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
            }
            WelcomeText {
                Layout.fillWidth: true
                Layout.maximumWidth: poster.wide && !poster.art ? words.width * 0.62 : words.width
                visible: text.length > 0
                text: poster.detail
                font.pixelSize: poster.small ? poster.root.welcomeFontMeta : poster.root.welcomeFontCaption
                color: poster.quiet
                wrapMode: Text.WordWrap
                maximumLineCount: poster.small ? 2 : 3
                elide: Text.ElideRight
            }
        }
    }
}
