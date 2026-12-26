pragma Singleton

import qs.modules.common
import qs.services
import qs.services.deferred
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland

Singleton {
    id: root

    property bool _xembedProxyStartRequested: false
    property bool _xembedProxyCheckedOnce: false
    readonly property string _xembedServicePath: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/service/inir-xembedsniproxy`
    property bool smartTray: Config.options?.tray?.filterPassive ?? true
    
    // Apps that don't implement DBus Activate properly (libappindicator issue)
    // These apps need workarounds: gtk-launch or window focus
    // matches: array of substrings to match in tray id/title OR window app_id/title
    // focusOnly: true = only focus, don't minimize (for apps that crash when minimized)
    readonly property var problematicApps: [
        { matches: ["spotify"], launch: "spotify-launcher" },
        { matches: ["discord canary", "canary"], launch: "discord-canary", focusOnly: true, fixedIcon: "discord-canary" },
        { matches: ["discord ptb", "ptb"], launch: "discord-ptb", focusOnly: true, fixedIcon: "discord-ptb" },
        { matches: ["discord", "com.discordapp.discord"], launch: "discord", focusOnly: true, fixedIcon: "discord" },
        { matches: ["vesktop", "Vesktop"], launch: "vesktop" },
        { matches: ["armcord", "ArmCord"], launch: "armcord" },
        { matches: ["slack", "Slack"], launch: "slack" },
        { matches: ["teams", "Teams"], launch: "teams-for-linux" },
        { matches: ["telegram", "Telegram", "org.telegram"], launch: "org.telegram.desktop" },
        { matches: ["signal", "Signal"], launch: "signal-desktop" },
        { matches: ["element", "Element"], launch: "element-desktop" },
        { matches: ["steam", "Steam"], launch: "steam" },
        { matches: ["skype", "Skype"], launch: "skypeforlinux" },
        { matches: ["viber", "Viber"], launch: "viber" },
        { matches: ["zoom", "Zoom"], launch: "zoom" },
        { matches: ["easyeffects", "EasyEffects", "com.github.wwmm.easyeffects"], launch: "easyeffects" },
    ]
    
    // Check if an item is a problematic app
    function getProblematicAppInfo(item): var {
        if (!item) return null;
        const id = (item.id ?? "").toLowerCase();
        const title = (item.title ?? "").toLowerCase();
        const tooltipTitle = (item.tooltipTitle ?? "").toLowerCase();

        // Console log for debugging
        root._log(`[TrayService] Checking problematic app: ID='${id}' Title='${title}' Tooltip='${tooltipTitle}'`);

        for (const app of problematicApps) {
            for (const pattern of app.matches) {
                const p = pattern.toLowerCase();
                if (id.includes(p) || title.includes(p) || tooltipTitle.includes(p)) {
                    return app;
                }
            }
        }
        return null;
    }
    
    // Check if a string matches any pattern from an app's matches array
    function matchesApp(str, app): bool {
        if (!str || !app?.matches) return false;
        const s = str.toLowerCase();
        for (const pattern of app.matches) {
            if (s.includes(pattern.toLowerCase())) return true;
        }
        return false;
    }
    
    // An item's own window, by its app id. A title only speaks for a window without one (any browser tab can name an
    // app), and the games Steam starts, steam_app_N, are not Steam.
    function _windowOf(item, app): var {
        const id = String(item.id ?? "").toLowerCase();
        return Array.from(ToplevelManager.toplevels.values).find(tl => {
            const appId = String(tl.appId ?? "").toLowerCase();
            if (appId.length === 0) return app ? matchesApp(tl.title, app) : String(tl.title ?? "").toLowerCase().includes(id);
            if (appId.startsWith("steam_app_")) return false;
            return app ? matchesApp(appId, app) : appId.includes(id) || appId.length > 2 && id.includes(appId);
        }) ?? null;
    }

    // A click on an item: its window comes up, or an app that answers no Activate is opened again.
    // False leaves it to item.activate().
    function smartToggle(item): bool {
        if (!item) return false;
        const app = getProblematicAppInfo(item);
        const toplevel = root._windowOf(item, app);
        if (toplevel) {
            const window = CompositorService.isNiri ? NiriService.findNiriWindow(toplevel)?.niriWindow : null;
            if (window) MinimizedWindows.reach(window.id);
            else toplevel.activate();
            return true;
        }
        if (!app || app.focusOnly) return false;
        const entry = [app.launch].concat(app.matches).map(name => AppSearch.lookupDesktopEntry(name)).find(found => !!found);
        return entry ? AppSearch.launchEntry(entry) : false;
    }

    // Filter out invalid items (null or missing id)
    function isValidItem(item) {
        return item && item.id;
    }
    
    property var _pinnedItems: Config.options?.tray?.pinnedItems ?? []
    property list<var> itemsInUserList: SystemTray.items.values.filter(i => (isValidItem(i) && _pinnedItems.includes(i.id)))
    property list<var> itemsNotInUserList: SystemTray.items.values.filter(i => (isValidItem(i) && !_pinnedItems.includes(i.id) && (!smartTray || i.status !== Status.Passive)))

    property bool invertPins: Config.options?.tray?.invertPinnedItems ?? false
    property list<var> pinnedItems: invertPins ? itemsNotInUserList : itemsInUserList
    property list<var> unpinnedItems: invertPins ? itemsInUserList : itemsNotInUserList

    function getSafeIcon(item): string {
        if (!item) return "";
        // An XEmbed client without an icon of its own reaches us as the proxy's name, which no theme has.
        if (item.icon && !/(^|[\/])xembedsniproxy(\?|$)/.test(String(item.icon))) return item.icon;
        if (item.icon) return Quickshell.iconPath("application-x-executable", true);
        const app = getProblematicAppInfo(item);
        return app?.fixedIcon ? Quickshell.iconPath(app.fixedIcon, true) : "";
    }

    function getTooltipForItem(item) {
        if (!item) return "";
        const tooltipTitle = item.tooltipTitle ?? "";
        const title = item.title ?? "";
        const id = item.id ?? "";
        const tooltipDescription = item.tooltipDescription ?? "";
        
        var result = tooltipTitle.length > 0 ? tooltipTitle
                : (title.length > 0 ? title : id);
        if (tooltipDescription.length > 0) result += " • " + tooltipDescription;
        if (Config.options?.tray?.showItemId) result += "\n[" + id + "]";
        return result;
    }

    // Pinning
    function pin(itemId) {
        var pins = Config.options?.tray?.pinnedItems ?? [];
        if (pins.includes(itemId)) return;
        pins.push(itemId);
        Config.setNestedValue("tray.pinnedItems", pins);
    }
    function unpin(itemId) {
        var pins = Config.options?.tray?.pinnedItems ?? [];
        Config.setNestedValue("tray.pinnedItems", pins.filter(id => id !== itemId));
    }
    function togglePin(itemId) {
        var pins = Config.options?.tray?.pinnedItems ?? [];
        if (pins.includes(itemId)) {
            unpin(itemId)
        } else {
            pin(itemId)
        }
    }

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    function requestXembedProxyIfNeeded(): void {
        if (!CompositorService.isNiri)
            return;
        root.ensureXembedSniProxy();
    }

    function ensureXembedSniProxy(): void {
        if (!CompositorService.isNiri)
            return;
        if (root._xembedProxyStartRequested)
            return;
        root._xembedProxyStartRequested = true;
        xembedProxyDelayedStartTimer.restart();
    }

    Timer {
        id: xembedProxyDelayedStartTimer
        // Legacy XEmbed tray apps can publish before the proxy owns the tray
        // selection and do not necessarily register again. Keep this
        // asynchronous, but start on the next event-loop turn instead of
        // leaving a 600 ms race window.
        interval: 0
        repeat: false
        onTriggered: {
            xembedProxyCheckProc.running = false;
            xembedProxyCheckProc.running = true;
        }
    }

    Process {
        id: xembedProxyCheckProc
        command: ["pgrep", "-x", "xembedsniproxy"]
        onExited: (exitCode, exitStatus) => {
            root._xembedProxyCheckedOnce = true;
            if (exitCode !== 0) {
                xembedProxyStartProc.running = false;
                xembedProxyStartProc.running = true;
            }
        }
    }

    Process {
        id: xembedProxyStartProc
        stdout: SplitParser {
            onRead: (line) => root._log("[xembedsniproxy]", line)
        }
        stderr: SplitParser {
            onRead: (line) => root._log("[xembedsniproxy]", line)
        }
        command: [Directories.inir, "__xembed-proxy", root._xembedServicePath]
        onExited: (exitCode, exitStatus) => {
            root._log("[xembedsniproxy] exited", exitCode, exitStatus)
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) {
                // Core behavior: start on Niri, but defer via timer to keep startup smooth.
                root.requestXembedProxyIfNeeded();
            }
        }
    }

    Connections {
        target: CompositorService
        function onIsNiriChanged() {
            root.requestXembedProxyIfNeeded();
        }
    }

}
