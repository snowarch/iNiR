import QtQuick
import QtQuick.Layouts
import qs.modules.common.widgets
import qs.modules.common.functions

RippleButton {
    readonly property var root: WelcomeHost.wizard
    id: listAction

    property string materialIcon: ""
    property string title: ""
    property string subtitle: ""
    property string value: ""
    property var shortcut: []
    Accessible.name: [title, value, subtitle, shortcut.join(" + ")].filter(Boolean).join(", ")
    focusRingInward: true
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()

    implicitHeight: 54
    buttonRadius: root.welcomeControlRadius
    rippleEnabled: true
    cookieMorphing: false
    colBackground: "transparent"
    colBackgroundHover: ColorUtils.applyAlpha(root.welcomeOnSurface, 0.07)
    colRipple: ColorUtils.applyAlpha(root.welcomeOnSurface, 0.12)

    contentItem: RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        WelcomeIcon {
            visible: listAction.materialIcon.length > 0
            text: listAction.materialIcon
            iconSize: 18
            color: root.welcomeAccent
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            WelcomeText {
                Layout.fillWidth: true
                text: listAction.title
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                font.family: root.welcomeFontTitle
                font.pixelSize: root.welcomeFontBody
                font.weight: Font.DemiBold
                color: root.welcomeOnSurface
                elide: Text.ElideRight
            }
            WelcomeText {
                Layout.fillWidth: true
                visible: listAction.subtitle.length > 0 && (listAction.shortcut.length === 0 || (listAction.height >= 68 && listAction.width > 385))
                text: listAction.subtitle
                font.pixelSize: root.welcomeFontMeta
                color: root.welcomeSecondaryText
                elide: Text.ElideRight
            }
        }

        WelcomeText {
            visible: text.length > 0
            Layout.maximumWidth: listAction.width * 0.43
            text: listAction.value
            font.pixelSize: listAction.root.welcomeFontCaption
            color: listAction.root.welcomeSecondaryText
            elide: Text.ElideRight
        }

        Row {
            visible: listAction.shortcut.length > 0
            spacing: 4
            Repeater {
                model: listAction.shortcut
                WelcomeKey { required property string modelData; key: modelData }
            }
        }

        WelcomeIcon {
            visible: listAction.shortcut.length === 0
            text: "arrow_forward"
            iconSize: 16
            color: root.welcomeSecondaryText
            opacity: 0.7
        }
    }
}
