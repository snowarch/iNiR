pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * A nice wrapper for date and time strings.
 */
Singleton {
    id: root

    property var clock: SystemClock {
        id: clock
        precision: {
            if ((Config.options?.time?.secondPrecision ?? false) || GlobalStates.screenLocked
                    || GlobalStates.clockShowsSeconds)
                return SystemClock.Seconds;
            return SystemClock.Minutes;
        }
    }
    property string time: Qt.locale().toString(clock.date, Config.options?.time.format ?? "hh:mm")
    // Like time, but appends :ss when secondPrecision is enabled — used by bar clocks
    property string timeDisplay: {
        const fmt = Config.options?.time?.format ?? "hh:mm";
        if (!(Config.options?.time?.secondPrecision ?? false) || fmt.includes("s"))
            return Qt.locale().toString(clock.date, fmt);
        const ap = fmt.indexOf(" AP");
        return Qt.locale().toString(clock.date, ap >= 0 ? fmt.slice(0, ap) + ":ss" + fmt.slice(ap) : fmt + ":ss");
    }
    // How every family greets, so two surfaces never disagree at one hour.
    readonly property string greeting: root.greetingAt(clock.date)
    function greetingAt(when: date): string {
        const hour = when.getHours()
        return hour < 5 ? Translation.tr("Good night") : hour < 12 ? Translation.tr("Good morning")
            : hour < 19 ? Translation.tr("Good afternoon") : Translation.tr("Good evening")
    }
    // Today written in another format, for the choices that show what each one gives.
    function said(format: string): string { return Translation.locale.toString(clock.date, format) }
    property string shortDate: Translation.locale.toString(clock.date, Config.options?.time.shortDateFormat ?? "dd/MM")
    property string date: Translation.locale.toString(clock.date, Config.options?.time.dateFormat ?? "dddd, dd/MM")
    property string collapsedCalendarFormat: Translation.locale.toString(clock.date, "dd MMMM yyyy")
    // Preserve the legacy machine-readable string for external widgets.
    property string uptime: "0h, 0m"
    property real uptimeSeconds: 0
    readonly property int uptimeDays: Math.floor(uptimeSeconds / 86400)
    readonly property int uptimeHours: Math.floor(uptimeSeconds % 86400 / 3600)
    readonly property int uptimeMinutes: Math.floor(uptimeSeconds % 3600 / 60)
    readonly property var uptimeDisplayParts: {
        const parts = []
        if (uptimeDays > 0) parts.push(uptimeDays.toLocaleString(Translation.locale, "f", 0) + Translation.tr("d"))
        if (uptimeHours > 0) parts.push(uptimeHours.toLocaleString(Translation.locale, "f", 0) + Translation.tr("h"))
        if (uptimeMinutes > 0 || !parts.length) parts.push(uptimeMinutes.toLocaleString(Translation.locale, "f", 0) + Translation.tr("min"))
        return parts
    }
    readonly property string uptimeDisplay: uptimeDisplayParts.join(", ")

    Timer {
        triggeredOnStart: true
        // Uptime doesn't change fast - 60s updates are sufficient and reduce I/O
        interval: 60000
        running: true
        repeat: true
        onTriggered: fileUptime.reload()
    }

    FileView {
        id: fileUptime

        path: "/proc/uptime"
        // reload() reads in the background: parsing right after it read nothing, so every start said 0 m for a minute.
        onLoaded: {
            const uptimeSeconds = Number(fileUptime.text().split(" ")[0] ?? 0);
            if (!Number.isFinite(uptimeSeconds) || uptimeSeconds < 0) return;
            root.uptimeSeconds = uptimeSeconds;

            // Convert seconds to days, hours, and minutes
            const days = Math.floor(uptimeSeconds / 86400);
            const hours = Math.floor((uptimeSeconds % 86400) / 3600);
            const minutes = Math.floor((uptimeSeconds % 3600) / 60);

            // Build the formatted uptime string
            let formatted = "";
            if (days > 0)
                formatted += `${days}d`;
            if (hours > 0)
                formatted += `${formatted ? ", " : ""}${hours}h`;
            if (minutes > 0 || !formatted)
                formatted += `${formatted ? ", " : ""}${minutes}m`;
            root.uptime = formatted;
        }
    }
}
