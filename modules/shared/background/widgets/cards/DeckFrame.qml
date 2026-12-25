pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.shared.background.widgets
import qs.modules.shared.background.widgets.instrument

// Keep the deck (and its current selection) alive when only the family's plate changes.
Item {
    id: frame
    required property var widget
    anchors.fill: parent
    z: 1
    readonly property bool original: widget.widgetDesign === "original"
    readonly property var face: widget.familyFaced ? widget.faceView : null
    opacity: widget.familyFaced ? (face?.opacity ?? 0) : 1
    readonly property real topInset: face?.deckInset ?? 0
    readonly property real unit: Math.max(0.4, Math.min(width / (widget.isSmall ? 176 : 368),
        (height - topInset) / (widget.isSmall || widget.sizeClass === "medium" ? 176 : 368)))
    readonly property color ink: original ? FamilyStyle.onMedia : face?.ink ?? face?.foreground ?? widget.widgetInk
    readonly property color secondary: original ? FamilyStyle.onMediaSecondary : face?.inkSecondary ?? face?.foregroundSecondary ?? widget.widgetInkMuted
    readonly property color accent: original ? Qt.tint(FamilyStyle.onMedia, Qt.alpha(FamilyStyle.accent, 0.74)) : face?.accent ?? widget.widgetAccentVisible
    readonly property color fill: original ? Qt.alpha(FamilyStyle.inkOnLight, 0.62) : Qt.alpha(ink, 0.13)
    readonly property bool instrument: widget._readConfigKey("style") === "instrument"
    readonly property bool readout: widget._readConfigKey("style") === "readout"
    readonly property string typeface: readout || instrument ? Appearance.font.family.monospace : (face?.fontMain ?? Appearance.font.family.main)
    // A face with corners of its own cuts the cards to them.
    readonly property real corner: (original ? null : face?.deckCorner) ?? Number(widget._readConfigKey("rounding") ?? 26)
    readonly property bool coverEffects: original || (!widget.familyFaced && widget.widgetHasSurface && !instrument && !readout)

    Rectangle {
        visible: frame.readout && frame.widget.sizeClass === "large"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 256 * frame.unit
        width: 224 * frame.unit
        height: 1
        color: frame.fill
    }

    WidgetSurface {
        z: -1
        anchors.fill: parent
        widget: frame.widget
        visible: !frame.original && !frame.widget.familyFaced
    }

    InstrumentBrackets {
        anchors.fill: parent
        anchors.margins: 12 * frame.unit
        visible: frame.instrument
        color: frame.accent
        length: 12 * frame.unit
    }
}
