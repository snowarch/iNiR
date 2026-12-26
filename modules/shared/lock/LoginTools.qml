pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

// Commands shared by the lock inspector and the other family sheets.
ColumnLayout {
    id: root
    required property var editor
    spacing: 10
    component Action: SheetButton {
        id: button
        activeFocusOnTab: true
        Keys.onSpacePressed: button.clicked(null)
        Keys.onReturnPressed: button.clicked(null)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: FamilyStyle.radiusRow
            border.width: button.activeFocus ? 1 : 0
            border.color: FamilyStyle.accent
        }
    }
    component Line: Text {
        Layout.fillWidth: true
        font.family: FamilyStyle.fontMain
        font.pixelSize: FamilyStyle.typeMeta
        color: FamilyStyle.textSecondary
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
    }
    RowLayout {
        visible: root.editor.group === "Scene" && root.editor.draft.picture === 2
        Line { text: String(root.editor.draft.path || "").split("/").pop(); maximumLineCount: 1; elide: Text.ElideMiddle }
        Action { label: Translation.tr("Choose a file"); onClicked: root.editor.pickPicture() }
    }
    RowLayout {
        visible: root.editor.group === "Scene" && root.editor.draft.picture === 1
        Line { text: Translation.tr("Background color") }
        Rectangle { width: 22; height: width; radius: FamilyStyle.radiusRow > 0 ? width/2 : 0; color: root.editor.draft.backgroundColor || FamilyStyle.surface }
        Action { label: Translation.tr("Color"); onClicked: root.editor.pickBackground() }
        Action { label: Translation.tr("Auto"); onClicked: root.editor.set("backgroundColor","") }
    }
    RowLayout {
        visible: root.editor.group === "Scene"
        Line { text: Translation.tr("Accent") }
        Rectangle { width: 22; height: width; radius: FamilyStyle.radiusRow > 0 ? width/2 : 0; color: root.editor.draft.accent || FamilyStyle.accent }
        Action { label: Translation.tr("Color"); onClicked: root.editor.pickAccent() }
        Action { label: Translation.tr("Auto"); onClicked: root.editor.set("accent","") }
    }
    ColumnLayout {
        visible: root.editor.group === "Layouts"
        RowLayout {
            SheetField {
                id: field
                Layout.fillWidth: true
                Layout.minimumWidth: 50
                maximumLength: 50
                placeholderText: Translation.tr("Preset name")
                onAccepted: save.clicked(null)
            }
            Action {
                id: save
                label: Translation.tr("Save preset")
                enabled: !!field.text.trim() && root.editor.ready
                onClicked: { root.editor.store(field.text.trim()); field.clear() }
            }
        }
        Repeater {
            model: root.editor.presets
            delegate: RowLayout {
                id: preset
                required property var modelData
                Action {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 40
                    label: preset.modelData.name
                    clip: true
                    onClicked: { root.editor.use(preset.modelData); field.text = preset.modelData.name }
                }
                Action { glyph: "delete"; tip: Translation.tr("Remove"); onClicked: root.editor.remove(preset.modelData) }
            }
        }
        Action { label: Translation.tr("Restore original"); onClicked: root.editor.restore() }
    }
    Line { text: root.editor.experimentalNotice }
    Line { text: root.editor.notice; visible: !!text }
    RowLayout {
        Action { glyph: "undo"; tip: Translation.tr("Undo"); enabled: root.editor.history.length > 0; onClicked: root.editor.undo(false) }
        Action { glyph: "redo"; tip: Translation.tr("Redo"); enabled: root.editor.future.length > 0; onClicked: root.editor.undo(true) }
        Item { Layout.fillWidth: true }
        Action { label: Translation.tr("Cancel"); onClicked: root.editor.cancel() }
    }
}
