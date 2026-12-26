pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay

// The shell's own segmented control, switch and scrubber resolve through the
// active family's kit, just like the other editable overlays.
Item {
    id: root
    readonly property var editor: parent.editor
    readonly property bool peeking: peek.pressed
    readonly property real d: FamilyStyle.density
    readonly property real pad: Math.round(20*d)
    readonly property bool onRight: editor.avoid.x < panel.width + pad*2 && editor.avoid.x + editor.avoid.width/2 < width/2
    component Caption: Text {
        textFormat: Text.PlainText
        font.family: FamilyStyle.fontMain
        font.pixelSize: FamilyStyle.typeLabel
        color: FamilyStyle.text
        elide: Text.ElideRight
    }
    Rectangle {
        id: panel
        width: Math.min(root.width-2*root.pad, Math.round(416*root.d))
        height: Math.min(root.height-2*root.pad, contents.implicitHeight+2*root.pad)
        anchors.verticalCenter: parent.verticalCenter
        x: root.onRight ? root.width-width-root.pad : root.pad
        radius: FamilyStyle.radiusPanel
        color: Qt.alpha(FamilyStyle.surface,0.97)
        border.color: FamilyStyle.fillHover
        opacity: root.peeking ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: FamilyStyle.feedbackDuration } }
        Behavior on x { NumberAnimation { duration: FamilyStyle.morphDuration; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: contents
            anchors.fill: parent
            anchors.margins: root.pad
            spacing: Math.round(14*root.d)
            RowLayout {
                Layout.fillWidth: true
                Caption {
                    Layout.fillWidth: true
                    text: Translation.tr("Login screen")
                    font.pixelSize: FamilyStyle.typeTitle
                    font.weight: Font.DemiBold
                }
                SheetButton { id: peek; glyph: "visibility"; tip: Translation.tr("Hold to preview") }
                SheetButton { strong: true; enabled: root.editor.ready; label: Translation.tr("Done"); onClicked: root.editor.apply() }
            }
            Caption {
                Layout.fillWidth: true
                text: Translation.tr("Drag the clock or account")
                color: FamilyStyle.textSecondary
                font.pixelSize: FamilyStyle.typeMeta
                wrapMode: Text.WordWrap
            }
            OverlaySegments {
                Layout.fillWidth: true
                options: root.editor.groups.map(value => ({label:value,value}))
                current: root.editor.group
                accessibleName: Translation.tr("Login screen")
                onPicked: value => root.editor.selectGroup(value)
            }
            Flickable {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                implicitHeight: rows.implicitHeight
                contentWidth: width
                contentHeight: rows.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Connections { target: root.editor; function onGroupChanged() { scroll.contentY = 0 } }
                ColumnLayout {
                    id: rows
                    width: scroll.width
                    spacing: Math.round(13*root.d)
                    Repeater {
                        model: root.editor.rows
                        delegate: ColumnLayout {
                            id: field
                            required property var modelData
                            readonly property var value: modelData.state()
                            readonly property real span: Math.max(1,modelData.max-modelData.min || 1)
                            Layout.fillWidth: true
                            spacing: Math.round(6*root.d)
                            RowLayout {
                                Layout.fillWidth: true
                                Caption {
                                    Layout.fillWidth: true
                                    text: Translation.tr(field.modelData.label)
                                    font.weight: Font.Medium
                                }
                                Caption {
                                    visible: field.modelData.kind === "range"
                                    color: FamilyStyle.textSecondary
                                    text: String(field.value)
                                }
                                OverlaySwitch {
                                    visible: field.modelData.kind === "switch"
                                    checked: !!field.value
                                    name: Translation.tr(field.modelData.label)
                                    onToggled: field.modelData.set(!checked)
                                }
                            }
                            OverlaySegments {
                                Layout.fillWidth: true
                                visible: field.modelData.kind === "choice"
                                options: field.modelData.choices ?? []
                                current: field.value
                                accessibleName: Translation.tr(field.modelData.label)
                                onPicked: value => field.modelData.set(value)
                            }
                            OverlaySlider {
                                Layout.fillWidth: true
                                visible: field.modelData.kind === "range"
                                stepSize: 1/field.span
                                value: visible ? (field.value-field.modelData.min)/field.span : 0
                                Accessible.name: Translation.tr(field.modelData.label)
                                function write(v) {
                                    const n = Math.round(field.modelData.min + v*field.span)
                                    if (field.value !== n) field.modelData.set(n)
                                }
                                onMoved: v => write(v)
                                onCommitted: v => write(v)
                            }
                        }
                    }
                    LoginTools { Layout.fillWidth: true; editor: root.editor }
                }
            }
        }
    }
}
