import QtQuick
import qs.modules.shared.overlay

SettingRow {
    id: root

    property var entry: null
    property var value: null
    signal edited(var value)

    label: root.entry ? String(root.entry.label ?? "") : ""
    interactive: true
    onActivated: root.edited(!(root.value === true))

    OverlaySwitch {
        checked: root.value === true
        name: root.label
        onToggled: root.edited(!(root.value === true))
    }
}
