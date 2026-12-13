import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// One choice of a few, in the family's own segmented control (`segmented` of its welcome part); the base draws
// Material's connected buttons: the chosen one rounds into a pill, the rest share their corners.
Item {
    id: segmented
    readonly property var root: WelcomeHost.wizard
    property var options: []
    property var currentValue: null
    readonly property var choices: segmented.options.map(option => ({ value: option.value, label: option.displayName, glyph: option.icon ?? "" }))
    signal selected(var value)

    implicitWidth: face.item?.implicitWidth ?? 0
    implicitHeight: face.item?.implicitHeight ?? 0

    Loader {
        id: face
        readonly property var spec: segmented
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: segmented.root.familyWelcome?.segmented ?? base
    }
    Component {
        id: base
        RowLayout {
            spacing: 3
            Repeater {
                model: segmented.options
                RippleButton {
                    id: part
                    required property var modelData
                    required property int index
                    readonly property bool chosen: segmented.currentValue != null && segmented.currentValue == modelData.value
                    Layout.fillWidth: true
                    implicitHeight: 44
                    buttonRadius: part.chosen ? height / 2 : 10
                    cookieMorphing: false
                    colBackground: part.chosen ? segmented.root.welcomePrimary : segmented.root.welcomeSurfaceHighest
                    colBackgroundHover: part.chosen ? ColorUtils.mix(segmented.root.welcomePrimary, segmented.root.welcomeOnPrimary, 0.92)
                        : ColorUtils.mix(segmented.root.welcomeSurfaceHighest, segmented.root.welcomeOnSurface, 0.92)
                    colRipple: ColorUtils.applyAlpha(segmented.root.welcomeOnSurface, 0.12)
                    Accessible.name: modelData.displayName
                    Accessible.checked: part.chosen
                    Accessible.checkable: true
                    focusRingInward: true
                    Keys.onReturnPressed: part.click()
                    Keys.onEnterPressed: part.click()
                    onClicked: segmented.selected(modelData.value)
                    Behavior on buttonRadius { enabled: Appearance.animationsEnabled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            WelcomeIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: text.length > 0 && words.implicitWidth + 40 <= part.width
                                text: part.chosen ? "check" : String(part.modelData.icon ?? "")
                                iconSize: 18
                                color: words.color
                            }
                            WelcomeText {
                                id: words
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, part.width - 16)
                                text: part.modelData.displayName
                                font.family: segmented.root.welcomeFontTitle
                                font.pixelSize: segmented.root.welcomeFontCaption
                                font.weight: Font.DemiBold
                                color: part.chosen ? segmented.root.welcomeOnPrimary : segmented.root.welcomeSecondaryText
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
