import QtQuick
import qs
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.cards

AbstractBackgroundWidget {
    id: root
    configEntryName: "nowCards"
    widgetSurfaceEnabled: root.widgetDesign !== "original"
    visible: opacity > 0 && (GlobalStates.widgetEditMode || !_readConfigKey("hideEmpty") || deck.count > 0)
    resizeMinWidth: 150
    resizeMinHeight: 150
    implicitWidth: footprintWidth
    implicitHeight: footprintHeight

    DeckFrame {
        id: frame
        widget: root
        CardDeck {
            id: deck
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Math.round(frame.topInset / 2)
            size: root.sizeClass || "large"
            unit: frame.unit
            surface: frame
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
        }
    }
}
