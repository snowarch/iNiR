import QtQuick
import qs.modules.shared.background.widgets

AbstractBackgroundWidget {
    id: root
    configEntryName: "nowCards"
    widgetSurfaceEnabled: false
    resizeMinWidth: 150
    resizeMinHeight: 150
    implicitWidth: footprintWidth
    implicitHeight: footprintHeight

    CardDeck {
        id: deck
        anchors.centerIn: parent
        size: root.sizeClass || "large"
        // Each size is drawn on its own cell and scales with the box.
        unit: Math.max(0.4, Math.min(root.width / (root.isSmall ? 176 : 368), root.height / (root.isSmall || root.sizeClass === "medium" ? 176 : 368)))
        animate: root.animationsActive
        live: root.motionActive
        sideCards: root._readConfigKey("sideCards") ?? true
        showRail: root._readConfigKey("showRail") ?? true
        showProgress: root._readConfigKey("showProgress") ?? true
        showDots: root._readConfigKey("showDots") ?? true
        followPlaying: root._readConfigKey("followPlaying") ?? true
        backdrop: root._readConfigKey("backdrop") ?? "cover"
        showGlow: root._readConfigKey("showGlow") ?? true
        rounding: Number(root._readConfigKey("rounding") ?? 26)
        tilt: Number(root._readConfigKey("tilt") ?? 46)
        opacity: (root._readConfigKey("hideEmpty") ?? false) && players.length === 0 ? 0 : 1
        visible: opacity > 0
    }
}
