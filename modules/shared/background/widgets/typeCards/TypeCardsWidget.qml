pragma ComponentBehavior: Bound

import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.cards

AbstractBackgroundWidget {
    id: root
    configEntryName: "typeCards"
    widgetSurfaceEnabled: root.widgetDesign !== "original"
    visible: opacity > 0
    resizeMinWidth: 150
    resizeMinHeight: 150
    implicitWidth: footprintWidth
    implicitHeight: footprintHeight

    readonly property string show: String(root._readConfigKey("show") ?? "picks")
    // Faces that read well on a desktop; only the installed ones are offered.
    readonly property var picks: ["Inter", "Geist", "Montserrat", "Rubik", "Roboto Flex", "Space Grotesk", "Readex Pro",
        "Gabarito", "Archivo", "Oxanium", "Noto Sans", "Google Sans Flex", "JetBrainsMono Nerd Font"]
    readonly property var entries: {
        const installed = FontSyncService.pickableFamilies()
        const names = root.show === "all" ? installed : root.picks.filter(face => installed.includes(face))
        return names.map(face => ({ family: face, picture: "" }))
    }

    // Each family keeps its faces under its own keys; `current` is what is on screen now.
    readonly property bool iris: Plugins.active === "iris"
    readonly property var roles: [
        { label: Translation.tr("Text"), action: Translation.tr("Use for text"),
            path: iris ? "iris.appearance.fontFamily" : "appearance.typography.mainFont", current: FamilyStyle.fontMain },
        { label: Translation.tr("Titles"), action: Translation.tr("Use for titles"),
            path: iris ? "iris.appearance.titleFontFamily" : "appearance.typography.titleFont", current: FamilyStyle.fontTitle }
    ].concat(iris ? [{ label: Translation.tr("Figures"), action: Translation.tr("Use for figures"),
        path: "iris.appearance.numbersFontFamily", current: FamilyStyle.fontNumbers }] : [])

    property var history: []
    readonly property bool canUndo: history.length > 0
    function assign(role: var, face: string): void {
        history = history.concat([{ path: role.path, value: String(Config.getNestedValue(role.path, "")) }])
        Config.setNestedValue(role.path, face)
    }
    function undo(): void {
        if (!history.length) return
        const last = history[history.length - 1]
        history = history.slice(0, -1)
        Config.setNestedValue(last.path, last.value)
    }

    DeckFrame {
        id: frame
        widget: root
        FanDeck {
            id: fan
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Math.round(frame.topInset / 2)
            surface: frame
            entries: root.entries
            glyph: "match_case"
            size: root.sizeClass || "large"
            unit: frame.unit
            animate: root.animationsActive
            sideCards: root._readConfigKey("sideCards") ?? true
            rounding: Number(root._readConfigKey("rounding") ?? 26)
            card: Component { TypeCard { deckState: root } }
        }
    }
}
