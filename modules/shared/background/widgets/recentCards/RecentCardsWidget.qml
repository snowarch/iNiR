import QtQuick
import qs
import qs.modules.shared.background.widgets

AbstractBackgroundWidget {
    id: root
    configEntryName: "recentCards"
    widgetSurfaceEnabled: false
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

    RecentDeck {
        anchors.centerIn: parent
        files: recent.files
        size: root.sizeClass || "large"
        unit: Math.max(0.4, Math.min(root.width / (root.isSmall ? 176 : 368), root.height / (root.isSmall || root.sizeClass === "medium" ? 176 : 368)))
        animate: root.animationsActive
        live: root.motionActive
        sideCards: root._readConfigKey("sideCards") ?? true
        rounding: Number(root._readConfigKey("rounding") ?? 26)
    }
}
