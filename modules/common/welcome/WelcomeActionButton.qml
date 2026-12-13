import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// One action of the wizard. The family draws it (`button` of its welcome part); the base draws Material's.
Item {
    id: keyed
    readonly property var root: WelcomeHost.wizard
    property string label: ""
    property string materialIcon: ""
    property bool primary: false
    property bool compact: false
    signal clicked()

    implicitWidth: face.item?.implicitWidth ?? 0
    implicitHeight: face.item?.implicitHeight ?? 0

    Loader {
        id: face
        readonly property var spec: keyed
        anchors.fill: parent
        sourceComponent: keyed.root.familyWelcome?.button ?? base
    }
    Component {
        id: base
        RippleButton {
            implicitWidth: words.implicitWidth + (keyed.compact ? 24 : 44)
            implicitHeight: keyed.compact ? 38 : 48
            buttonRadius: height / 2
            buttonRadiusPressed: 14
            colBackground: keyed.primary ? keyed.root.welcomeAccent : keyed.root.welcomeSecondaryContainer
            colBackgroundHover: keyed.primary ? ColorUtils.mix(keyed.root.welcomeAccent, keyed.root.welcomeOnAccent, 0.9)
                : ColorUtils.mix(keyed.root.welcomeSecondaryContainer, keyed.root.welcomeOnSurface, 0.92)
            colRipple: ColorUtils.applyAlpha(keyed.primary ? keyed.root.welcomeOnAccent : keyed.root.welcomeOnSurface, 0.16)
            Accessible.name: keyed.label
            Keys.onReturnPressed: click()
            Keys.onEnterPressed: click()
            onClicked: keyed.clicked()
            contentItem: Item {
                WelcomeText {
                    id: words
                    anchors.centerIn: parent
                    text: keyed.label
                    font.family: keyed.root.welcomeFontTitle
                    font.pixelSize: keyed.compact ? keyed.root.welcomeFontMeta : keyed.root.welcomeFontBody
                    font.weight: Font.DemiBold
                    color: keyed.primary ? keyed.root.welcomeOnAccent : keyed.root.welcomeOnSecondaryContainer
                }
            }
        }
    }
}
