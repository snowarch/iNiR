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
                font.family: root.welcomeFontTitle
                font.pixelSize: root.welcomeFontBody
                font.weight: Font.DemiBold
                color: root.welcomeOnSurface
                elide: Text.ElideRight
            }
            WelcomeText {
                Layout.fillWidth: true
                text: listAction.subtitle
                font.pixelSize: root.welcomeFontCaption
                color: root.welcomeSecondaryText
                elide: Text.ElideRight
            }
        }

        WelcomeIcon {
            text: "arrow_forward"
            iconSize: 16
            color: root.welcomeSecondaryText
            opacity: 0.7
        }
    }
}
