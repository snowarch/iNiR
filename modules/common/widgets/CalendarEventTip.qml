pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.services

// One plain-text detail view for local reminders and synced calendar entries.
Item {
    id: root
    required property var entry
    anchors.fill: parent
    enabled: !!entry && !GlobalStates.screenLocked
    readonly property bool hovered: pointer.hovered
    HoverHandler { id: pointer }

    function details(value: var): string {
        if (!value) return ""
        const start = new Date(value.dateTime ?? value.startDate)
        const end = new Date(value.endDate ?? NaN)
        const format = Config.options?.time?.format || "hh:mm"
        let when = ""
        if (Number.isFinite(start.getTime())) {
            when = start.toLocaleDateString(Translation.locale, "ddd d MMM yyyy") + "  ·  "
                + (value.allDay ? Translation.tr("All day") : Qt.formatTime(start, format))
            if (end > start && (!value.allDay || end.toDateString() !== start.toDateString())) {
                when += " – "
                if (end.toDateString() !== start.toDateString())
                    when += end.toLocaleDateString(Translation.locale, "ddd d MMM yyyy") + (value.allDay ? "" : " ")
                if (!value.allDay) when += Qt.formatTime(end, format)
            }
        }
        return [value.title || value.summary || Translation.tr("Event"), when, value.location, value.description]
            .map(line => String(line ?? "").trim()).filter(Boolean).join("\n")
    }

    PopupToolTip {
        id: tip
        enabled: root.enabled
        text: root.hovered ? root.details(root.entry) : ""
        contentComponent: StyledToolTipContent {
            anchors.centerIn: parent
            text: tip.text
            position: "top"
            plainText: true
            maxTextWidth: Math.max(120, Math.min(420 * Appearance.fontSizeScale,
                (root.QsWindow.window?.screen?.width ?? 600) - 64))
        }
    }
}
