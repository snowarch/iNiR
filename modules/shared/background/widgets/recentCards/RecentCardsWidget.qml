import QtQuick
import qs
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.cards

AbstractBackgroundWidget {
    id: root
    configEntryName: "recentCards"
    widgetSurfaceEnabled: root.widgetDesign !== "original"
    visible: opacity > 0 && (GlobalStates.widgetEditMode || !_readConfigKey("hideEmpty") || recent.files.length > 0)
    resizeMinWidth: 150
    resizeMinHeight: 150
    implicitWidth: footprintWidth
    implicitHeight: footprintHeight

    RecentFiles {
        id: recent
        show: String(root._readConfigKey("show") ?? "all")
        shotsFolder: String(root._readConfigKey("shotsFolder") ?? "")
        downloadsFolder: String(root._readConfigKey("downloadsFolder") ?? "")
    }

    DeckFrame {
        id: frame
        widget: root
        RecentDeck {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Math.round(frame.topInset / 2)
            files: recent.files
            size: root.sizeClass || "large"
            unit: frame.unit
            surface: frame
            animate: root.animationsActive
            live: root.motionActive
            sideCards: root._readConfigKey("sideCards") ?? true
            rounding: Number(root._readConfigKey("rounding") ?? 26)
        }
    }
}
