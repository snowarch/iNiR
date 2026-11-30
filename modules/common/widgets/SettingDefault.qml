import QtQuick
import qs.modules.common

// A settings control's way back to its factory value.
QtObject {
    id: root

    // The option's path in the config, or a list of them; for what lives elsewhere, { modified, restore }.
    property var setting: ""
    // The control's own way to take a value, so what its handler does beyond writing the option happens too.
    property var apply: null
    // The factory value as the control says it; "" when it has no short name.
    property var describe: null

    readonly property bool _own: root.setting !== null && typeof root.setting === "object" && root.setting.restore !== undefined
    readonly property var paths: root._own || !root.setting || root.setting.length === 0 ? []
        : typeof root.setting === "string" ? [root.setting] : Array.from(root.setting)
    readonly property bool modified: root._own ? root.setting.modified === true
        : root.paths.length > 0 && ConfigFactory.modified(root.paths)
    // Only a control that shows the option as it is stored can name or take the value.
    readonly property var factory: root.paths.length === 1 ? ConfigFactory.value(root.paths[0]) : undefined
    readonly property var stored: root.paths.length === 1 ? ConfigFactory.current(root.paths[0]) : undefined
    readonly property string said: root.modified && root.factory !== undefined && root.describe ? String(root.describe(root.factory) ?? "") : ""

    function restore(): void {
        if (root._own) {
            root.setting.restore()
            return
        }
        if (root.factory !== undefined && root.apply) root.apply(root.factory)
        ConfigFactory.restore(root.paths)
    }
}
