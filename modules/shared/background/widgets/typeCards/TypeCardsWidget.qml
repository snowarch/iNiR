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

    // Only the roles the active look lets a person set; `current` is what is on screen now.
    readonly property var roles: [
        { label: Translation.tr("Text"), action: Translation.tr("Use for text"), path: FamilyStyle.fontKeys.text, current: FamilyStyle.fontMain },
        { label: Translation.tr("Titles"), action: Translation.tr("Use for titles"), path: FamilyStyle.fontKeys.title, current: FamilyStyle.fontTitle },
        { label: Translation.tr("Figures"), action: Translation.tr("Use for figures"), path: FamilyStyle.fontKeys.numbers, current: FamilyStyle.fontNumbers }
    ].filter(role => role.path)

    property var history: []
    readonly property bool canUndo: history.length > 0
    function assign(role: var, face: string): void {
        const writes = Object.assign({}, FamilyStyle.fontWear, { [role.path]: face })
        const before = {}
        for (const path in writes) before[path] = Config.getNestedValue(path, "")
        history = history.concat([before])
        for (const path in writes) Config.setNestedValue(path, writes[path])
    }
    function undo(): void {
        if (!history.length) return
        const last = history[history.length - 1]
        history = history.slice(0, -1)
        for (const path in last) Config.setNestedValue(path, last[path])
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
