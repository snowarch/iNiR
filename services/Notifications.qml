pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.services

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root

    readonly property string _previewDir: FileUtils.trimFileProtocol(Directories.genericCache) + "/inir/window-previews/"

    function _isPreviewNotice(notification): bool {
        // Niri may deliver a localized notice after the capture process exits.
        const icon = String(notification.appIcon ?? "")
        const image = String(notification.image ?? "")
        if (FileUtils.trimFileProtocol(icon).startsWith(_previewDir)
                || FileUtils.trimFileProtocol(image).startsWith(_previewDir)) return true
        // Older senders omit the path. Never hide a real screenshot with its own file.
        if (!GlobalStates.windowPreviewCaptureActive || /^(file:|\/)/.test(icon) || /^(file:|\/)/.test(image)) return false
        return String(notification.summary ?? "").toLowerCase().includes("screenshot captured")
            && String(notification.body ?? "").toLowerCase().includes("paste the image from the clipboard")
    }

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    property bool _initialized: false
    // Guard against re-entrant discardNotification calls (server dismiss → onNotificationChanged → discard again)
    property var _discardingIds: new Set()

    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        property bool popup: false
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: root.appIconOf(notification)
        property string appName: notification?.appName ?? ""
        // The sender's desktop entry (the protocol's desktop-entry hint), when it gives one: the app's identity.
        property string desktopEntry: notification?.desktopEntry ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        // The sender takes a typed answer in place (a chat app's Reply): `replyTo` sends it.
        readonly property bool canReply: notification?.hasInlineReply ?? false
        readonly property string replyHint: notification?.inlineReplyPlaceholder ?? ""
        property double time
        property int urgency: notification?.urgency ?? NotificationUrgency.Normal
        property Timer timer

        onNotificationChanged: {
            if (notification === null) {
                root.discardNotification(notificationId);
            }
        }
    }

    function notifToJSON(notif) {
        if (!notif) {
            console.warn("[Notifications] notifToJSON called with null notification")
            return null
        }
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "desktopEntry": notif.desktopEntry,
            "body": notif.body,
            // Pixels an app sends are a file only while its notification lives: the history keeps the icon.
            "image": String(notif.image ?? "").includes("/qs-rs/notifications-") ? "" : notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        const json = notifToJSON(notif)
        return json ? JSON.stringify(json, null, 2) : "{}"
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif.notificationId === notificationId);
            if (index === -1) {
                console.warn("[Notifications] Timer triggered for non-existent notification ID: " + notificationId);
                destroy()
                return
            }
            const notifObject = root.list[index];
            root._log("[Notifications] Timer triggered for ID: " + notificationId + ", transient: " + notifObject.isTransient);
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    // Estado de silencio / "No molestar" - synced with config
    property bool silent: false

    function toggleSilent(): void {
        silent = !silent
    }

    // Options is a stable QObject: a leaf write does not replace it. Follow the actual property,
    // so Settings, every family and an external config reload agree with the notification policy.
    readonly property bool configuredSilent: Config.options?.notifications?.silent ?? false
    onConfiguredSilentChanged: if (root.silent !== root.configuredSilent) root.silent = root.configuredSilent

    onSilentChanged: {
        if (Config.ready) {
            const configSilent = Config.options?.notifications?.silent ?? false
            if (configSilent !== silent) {
                Config.setNestedValue("notifications.silent", silent)
            }
        }
    }

    // Unread count: computed from popupList (new) or manual counter (legacy)
    property int _manualUnreadCounter: 0
    readonly property int unread: (Config.options?.notifications?.useLegacyCounter ?? false)
                                    ? _manualUnreadCounter
                                    : popupList.length

    property var filePath: Directories.notificationsPath
    // Use the stable QtObject base type here. Inline component type identities
    // are regenerated by QML hot reload; list<Notif> can reject otherwise valid
    // wrappers that survive across the handoff between engine generations.
    property list<QtObject> list: []
    // Cached lists - updated via debounce timer
    property var popupList: []
    property var _cachedGroupsByAppName: ({})
    property var _cachedPopupGroupsByAppName: ({})
    property var _cachedAppNameList: []
    property var _cachedPopupAppNameList: []
    property bool _groupsDirty: true

    // Quiet hours: suppress popups inside a daily window. Notifications still
    // arrive and land in the history, they just don't pop up.
    function _parseHourMinute(value): int {
        const parts = String(value ?? "").match(/^(\d{1,2}):(\d{2})$/)
        if (!parts) return -1
        const hours = parseInt(parts[1], 10)
        const minutes = parseInt(parts[2], 10)
        if (hours > 23 || minutes > 59) return -1
        return hours * 60 + minutes
    }

    readonly property bool quietHoursActive: {
        if (!(Config.options?.notifications?.quietHours?.enable ?? false)) return false
        const start = root._parseHourMinute(Config.options?.notifications?.quietHours?.start ?? "22:00")
        const end = root._parseHourMinute(Config.options?.notifications?.quietHours?.end ?? "08:00")
        if (start < 0 || end < 0 || start === end) return false
        const now = DateTime.clock.date
        const minutes = now.getHours() * 60 + now.getMinutes()
        // A window whose end is before its start wraps past midnight.
        return start < end
            ? (minutes >= start && minutes < end)
            : (minutes >= start || minutes < end)
    }

    // Keep the reasons separate. Manual DND is persisted user intent; quiet
    // hours and GameMode are derived policy; an open notification surface is
    // presentation state. Callers can explain the real cause without making a
    // temporary game suppression look like DND was switched on.
    readonly property bool manualDndActive: silent
    readonly property bool gameModeSuppressionActive:
        (GameMode?.active ?? false) && (GameMode?.suppressNotifications ?? false)
    readonly property bool notificationSurfaceOpen:
        (GlobalStates?.sidebarRightOpen ?? false)
        || (GlobalStates?.familyNotificationsOpen ?? false)
    readonly property bool notificationPolicyActive:
        manualDndActive || quietHoursActive || gameModeSuppressionActive
    readonly property string notificationPolicyReason: manualDndActive ? "dnd"
        : quietHoursActive ? "quietHours"
        : gameModeSuppressionActive ? "gameMode"
        : ""
    readonly property bool popupInhibited:
        notificationSurfaceOpen || notificationPolicyActive
    property var latestTimeForApp: ({})

    // Entering any quiet policy dismisses popups already on screen. The
    // notifications stay in history; opening the history itself is deliberately
    // excluded because it is presentation state, not a policy change.
    onNotificationPolicyActiveChanged: {
        if (notificationPolicyActive)
            root.timeoutAll()
    }
    // Debounce timer for group updates - 100ms is sufficient for responsive UI
    Timer {
        id: groupUpdateTimer
        interval: 100
        onTriggered: root._updateGroups()
    }
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(
            list.map((notif) => notifToJSON(notif)).filter(json => json !== null), 
            null, 
            2
        )
    }

    onListChanged: {
        root._groupsDirty = true
        groupUpdateTimer.restart()
    }

    function _updateGroups() {
        if (!_groupsDirty) return
        _groupsDirty = false

        // Update popupList
        root.popupList = root.list.filter((notif) => notif.popup)

        // Update latest time for each app
        const newLatestTime = {}
        root.list.forEach((notif) => {
            if (!newLatestTime[notif.appName] || notif.time > newLatestTime[notif.appName]) {
                newLatestTime[notif.appName] = notif.time
            }
        })
        root.latestTimeForApp = newLatestTime

        // Update groups
        root._cachedGroupsByAppName = _groupsForListOptimized(root.list)
        root._cachedPopupGroupsByAppName = _groupsForListOptimized(root.popupList)
        root._cachedAppNameList = _appNameListForGroups(root._cachedGroupsByAppName)
        root._cachedPopupAppNameList = _appNameListForGroups(root._cachedPopupGroupsByAppName)
    }

    function _groupsForListOptimized(list) {
        const groups = {}
        for (let i = 0; i < list.length; i++) {
            const notif = list[i]
            const appName = notif.appName
            if (!groups[appName]) {
                groups[appName] = {
                    appName: appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0,
                    hasCritical: false  // Pre-calculate hasCritical
                }
            }
            groups[appName].notifications.push(notif)
            groups[appName].time = root.latestTimeForApp[appName] || notif.time
            if (notif.urgency === NotificationUrgency.Critical) {
                groups[appName].hasCritical = true
            }
        }
        return groups
    }

    function _appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => groups[b].time - groups[a].time)
    }

    // Notification appName ("Spotify") and compositor appId ("spotify-launcher")
    // rarely match verbatim; compare on alphanumerics only.
    function _normalizeAppKey(name): string {
        return String(name ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
    }

    // One app, one key, whatever name it sends today: its desktop entry when it gives one, else the entry its name
    // resolves to, else the name itself. "Firefox" and "firefox", or a client that renames itself, stay one app.
    function appKey(source): string {
        const hinted = String(source?.desktopEntry ?? "").replace(/\.desktop$/, "")
        if (hinted.length > 0)
            return root._normalizeAppKey(DesktopEntries.byId(hinted)?.id ?? hinted)
        const name = String(source?.appName ?? "")
        const found = name.length > 0 ? DesktopEntries.heuristicLookup(name) : null
        return root._normalizeAppKey(found?.id ?? (name.length > 0 ? name : source?.appIcon))
    }

    function appIconOf(source): string {
        const own = String(source?.appIcon ?? "")
        if (own.length > 0 || String(source?.image ?? "").startsWith("image://icon/"))
            return own
        const hinted = String(source?.desktopEntry ?? "").replace(/\.desktop$/, "")
        const name = String(source?.appName ?? "")
        const entry = (hinted.length > 0 ? DesktopEntries.byId(hinted) : null)
            ?? (name.length > 0 ? AppSearch.lookupDesktopEntry(name) : null)
        return String(entry?.icon ?? "")
    }

    // Delivered quietly (Apple's term): into the history, with no banner, sound, unread mark or reaction.
    function _notificationQuiet(notification): bool {
        const quiet = Config.options?.notifications?.silentApps ?? []
        return quiet.length > 0 && quiet.includes(root.appKey(notification))
    }

    function _notificationBlocked(notification): bool {
        const blocked = Config.options?.notifications?.blockedApps ?? []
        if (!blocked || blocked.length === 0)
            return false
        // Settings writes an app's key; a token typed by hand (Waffle) still matches the name as before.
        if (blocked.includes(root.appKey(notification)))
            return true

        const appName = root._normalizeAppKey(notification?.appName)
        // appName is the notification protocol's application identity. Fall
        // back to appIcon only for senders that omit it; matching icon paths in
        // addition to a valid name would make generic tokens overly broad.
        const candidates = appName.length > 0
            ? [appName]
            : [root._normalizeAppKey(notification?.appIcon)].filter(value => value.length > 0)
        if (candidates.length === 0)
            return false

        return blocked.some(value => {
            const token = root._normalizeAppKey(value)
            return token.length > 0 && candidates.some(candidate => candidate.includes(token))
        })
    }

    // App names whose group has at least one notification matching the query,
    // in the same order as appNameList. Empty query returns everything.
    function appNamesMatching(query): var {
        const needle = String(query ?? "").trim().toLowerCase()
        if (needle.length === 0) return root.appNameList
        const groups = root.groupsByAppName
        return root.appNameList.filter(appName => {
            if (appName.toLowerCase().includes(needle)) return true
            const notifications = groups[appName]?.notifications ?? []
            return notifications.some(notif =>
                (notif.summary ?? "").toLowerCase().includes(needle)
                || (notif.body ?? "").toLowerCase().includes(needle))
        })
    }

    // Unread notifications held for an app. Counts only popup (unread)
    // notifications, so the dock badge clears when the popup expires or
    // when the user activates the app via markReadForApp.
    function countForApp(identifiers): int {
        const keys = (identifiers ?? []).map(root._normalizeAppKey).filter(k => k.length > 0)
        if (keys.length === 0) return 0
        const groups = root.popupGroupsByAppName
        for (const appName in groups) {
            if (keys.indexOf(root._normalizeAppKey(appName)) !== -1)
                return groups[appName].notifications?.length ?? 0
        }
        return 0
    }

    function markReadForApp(identifiers) {
        const keys = (identifiers ?? []).map(root._normalizeAppKey).filter(k => k.length > 0)
        if (keys.length === 0) return
        let changed = false
        root.list.forEach((notif) => {
            if (notif.popup && keys.indexOf(root._normalizeAppKey(notif.appName)) !== -1) {
                cancelTimeout(notif.notificationId)
                notif.popup = false
                changed = true
            }
        })
        if (changed) triggerListChange()
    }

    // Public API - use cached values
    property var groupsByAppName: _cachedGroupsByAppName
    property var popupGroupsByAppName: _cachedPopupGroupsByAppName
    property var appNameList: _cachedAppNameList
    property var popupAppNameList: _cachedPopupAppNameList

    // Rate limiting sencillo para evitar spam de notificaciones
    property double _lastIngressSec: 0
    property int _ingressCountThisSec: 0
    property int maxIngressPerSecond: 20

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    // `notify` announces a notification that arrived; it shows nothing. Post one with `send`.
    signal notify(notification: var);
    function send(summary: string, body: string, urgency: string, timeoutMs: int): void {
        Quickshell.execDetached(["notify-send", "-a", "iNiR", "-u", urgency.length > 0 ? urgency : "normal",
            "-t", String(timeoutMs > 0 ? timeoutMs : 10000), "--", summary, body])
    }
    signal discard(id: int);
    signal discardAll();
    signal timeout(id: var);

    function _nowSec() {
        return Date.now() / 1000.0;
    }

    function _ingressAllowed(notification) {
        const t = _nowSec();
        if (t - _lastIngressSec >= 1.0) {
            _lastIngressSec = t;
            _ingressCountThisSec = 0;
        }
        _ingressCountThisSec += 1;

        if (notification.urgency === NotificationUrgency.Critical)
            return true;

        return _ingressCountThisSec <= maxIngressPerSecond;
    }

    function _timeoutForNotification(notification) {
        const ignoreApp = Config.options?.notifications?.ignoreAppTimeout ?? false;
        // Max popup lifetime: even "persistent" notifications leave the popup after this.
        // 0 = no cap (honor app's request to stay forever). Default 30s.
        const maxLifetime = Config.options?.notifications?.maxPopupLifetime ?? 30000;

        // 1) App defines an explicit timeout (> 0): respect it unless ignoring
        if (!ignoreApp && notification.expireTimeout > 0) {
            return notification.expireTimeout;
        }

        // 2) expireTimeout == 0 => "never expire" per freedesktop spec
        if (!ignoreApp && notification.expireTimeout === 0) {
            return maxLifetime;
        }

        // 3) Defaults by urgency (use enum comparison, not fragile toString).
        // A family with banners of its own (setting `bannerDuration`, iRiS) times low and normal itself.
        const familyDuration = Number(Plugins.setting(Plugins.active, "bannerDuration", 0));
        if (familyDuration > 0 && notification.urgency !== NotificationUrgency.Critical)
            return Math.max(1000, familyDuration);
        if (notification.urgency === NotificationUrgency.Low) {
            return Config.options?.notifications?.timeoutLow ?? 5000;
        } else if (notification.urgency === NotificationUrgency.Critical) {
            const critTimeout = Config.options?.notifications?.timeoutCritical ?? 0;
            return (critTimeout === 0 && maxLifetime > 0) ? maxLifetime : critTimeout;
        }

        // Normal / unknown
        return Config.options?.notifications?.timeoutNormal ?? 7000;
    }

    // The server lives in the shell alone: the Settings window (its own process) reads this service too, and a
    // second server there waited on the bus name and took every notification while the shell restarted.
    readonly property NotificationServer notifServer: serverLoader.item
    LazyLoader {
        id: serverLoader
        active: !Config.isSettingsProcess
        component: NotificationServer {
            // actionIconsSupported: true
            actionsSupported: true
            bodyHyperlinksSupported: true
            bodyImagesSupported: true
            bodyMarkupSupported: true
            bodySupported: true
            imageSupported: true
            inlineReplySupported: true
            keepOnReload: false
            persistenceSupported: true

            onNotification: (notification) => {
                if (root._isPreviewNotice(notification)) return

                // User app filters are an ingress policy: blocked notifications never
                // enter history, unread state, sound playback or popup presentation.
                if (root._notificationBlocked(notification))
                    return

                if (!_ingressAllowed(notification)) {
                    return;
                }

                notification.tracked = true
                const newNotifObject = notifComponent.createObject(root, {
                    "notificationId": notification.id + root.idOffset,
                    "notification": notification,
                    "time": Date.now(),
                });
                if (!newNotifObject) {
                    console.warn("[Notifications] Failed to create notification wrapper")
                    return
                }
                const job = LiveActivities.follow(notification, newNotifObject.notificationId)
                // One job keeps one entry: a progress notice re-sent under the same synchronous tag replaces the last one.
                const syncTag = LiveActivities.syncTag(notification)
                if (syncTag.length > 0) {
                    for (const old of root.list.filter(n => n.notification && n.notification !== notification
                            && n.appName === newNotifObject.appName && LiveActivities.syncTag(n.notification) === syncTag))
                        root.discardNotification(old.notificationId)
                }
                root.list = [...root.list, newNotifObject];

                // A family that shows jobs live (flag `liveJobs`, iRiS's Island) keeps their notice in the list, without a popup.
                if (job && Plugins.flag(Plugins.active, "liveJobs")) {
                    notifFileView.setText(stringifyList(root.list));
                    return
                }

                if (root._notificationQuiet(notification)) {
                    notifFileView.setText(stringifyList(root.list));
                    return
                }

                // Optional notification sound
                if ((Config.options?.sounds?.notifications ?? false) && !root.silent) {
                    Audio.playEvent(notification.urgency === NotificationUrgency.Critical
                        ? "notificationCritical" : "notification");
                }

                // Popup
                if (!root.popupInhibited) {
                    newNotifObject.popup = true;

                    const timeout = _timeoutForNotification(notification);
                    if (timeout !== 0) {
                        newNotifObject.timer = notifTimerComponent.createObject(root, {
                            "notificationId": newNotifObject.notificationId,
                            "interval": timeout,
                        });
                    }

                    // Legacy mode: increment manual counter
                    if (Config.options?.notifications?.useLegacyCounter ?? false) {
                        root._manualUnreadCounter++;
                    }
                }
                root.notify(newNotifObject);
                // console.log(notifToString(newNotifObject));
                notifFileView.setText(stringifyList(root.list));
            }
        }
    }

    function markAllRead() {
        if (Config.options?.notifications?.useLegacyCounter ?? false) {
            // Legacy mode: just reset the manual counter
            root._manualUnreadCounter = 0;
        } else {
            // New mode: mark all popup notifications as read by removing popup flag
            root.list.forEach((notif) => {
                if (notif.popup) {
                    notif.popup = false;
                }
            });
            triggerListChange();
        }
    }

    function discardNotification(id) {
        // Guard against re-entrant calls (server dismiss → onNotificationChanged → discard again)
        if (root._discardingIds.has(id)) return;
        root._discardingIds.add(id);

        root._log("[Notifications] Discarding notification with ID: " + id);
        const sender = root._sender(id);
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (index !== -1) {
            const notif = root.list[index];
            // Cancel and destroy the timer to prevent orphaned timer fires
            if (notif.timer) {
                notif.timer.stop();
                notif.timer.destroy();
                notif.timer = null;
            }
            root.list.splice(index, 1);
            notifFileView.setText(stringifyList(root.list));
            triggerListChange();
            // Destroy the Notif QML object to prevent memory leak
            notif.destroy();
        }
        if (sender?.tracked) sender.dismiss();
        root.discard(id); // Emit signal

        // Remove from re-entrancy guard after dismiss chain completes
        Qt.callLater(() => root._discardingIds.delete(id));
    }

    function discardNotificationsForApp(appName) {
        const doomed = root.list.filter(notif => notif.appName === appName)
        if (doomed.length === 0)
            return
        for (const notif of doomed) {
            if (notif.timer) {
                notif.timer.stop();
                notif.timer.destroy();
                notif.timer = null;
            }
        }
        root.list = root.list.filter(notif => notif.appName !== appName)
        triggerListChange();
        notifFileView.setText(stringifyList(root.list));
        for (const notif of doomed) {
            const id = notif.notificationId
            root._discardingIds.add(id);
            if (notif.notification?.tracked) notif.notification.dismiss();
            root.discard(id);
            notif.destroy();
            Qt.callLater(() => root._discardingIds.delete(id));
        }
    }

    // What the last "clear all" took, so it can be undone (without actions, as after a restart).
    property var lastCleared: []
    function restoreCleared(): void {
        if (root.lastCleared.length === 0) return
        const back = root.lastCleared.map(n => notifComponent.createObject(root, {
            "notificationId": n.notificationId,
            "actions": [],
            "appIcon": root.appIconOf(n),
            "appName": n.appName,
            "desktopEntry": n.desktopEntry ?? "",
            "body": n.body,
            "image": n.image,
            "summary": n.summary,
            "time": n.time,
            "urgency": n.urgency,
        })).filter(n => n !== null)
        root.lastCleared = []
        root.list = [...back, ...root.list].sort((a, b) => a.time - b.time)
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
    }

    function discardAllNotifications() {
        root.lastCleared = root.list.map(notif => notifToJSON(notif)).filter(json => json !== null)
        // Cancel and destroy all active timers before clearing the list
        for (const notif of root.list) {
            if (notif.timer) {
                notif.timer.stop();
                notif.timer.destroy();
                notif.timer = null;
            }
            notif.destroy();
        }
        root.list = []
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
        Array.from(root.notifServer?.trackedNotifications.values ?? []).forEach(notif => notif.dismiss())
        root.discardAll();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (index !== -1 && root.list[index] != null && root.list[index].timer != null) {
            root.list[index].timer.stop();
            root.list[index].timer.destroy();
            root.list[index].timer = null;
        }
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].popup = false;
        triggerListChange();
        root.timeout(id);
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
        triggerListChange();
    }

    function _isViewLikeAction(text): bool {
        const t = String(text ?? "").toLowerCase();
        return t === "view" || t === "open" || t === "show" || t === "go" ||
               t === "ver" || t === "abrir" || t === "mostrar" || t === "ir" ||
               t.includes("view") || t.includes("open") || t.includes("show") ||
               t.includes("abrir") || t.includes("ver") || t.includes("mostrar");
    }

    function _sender(id) {
        return root.list.find(notif => notif.notificationId === id)?.notification ?? null
    }

    function _focusSender(sender, launch: bool): void {
        if (!sender || sender.appName === "iNiR") return
        const lower = text => String(text ?? "").toLowerCase()
        const keys = [sender.desktopEntry, sender.appIcon, sender.appName].map(lower)
            .filter(key => key.length > 0 && !key.includes("/"))
        const name = lower(sender.appName)
        const windows = CompositorService.isNiri
            ? (NiriService.windows ?? []).map(w => ({ appId: w.app_id, title: w.title, raise: () => NiriService.focusWindow(w.id) }))
            : (ToplevelManager.toplevels?.values ?? []).map(tl => ({ appId: tl.appId, title: tl.title, raise: () => tl.activate() }))
        const window = windows.find(w => keys.some(key => lower(w.appId).includes(key)))
            ?? (name.length > 0 ? windows.find(w => lower(w.title).includes(name)) : undefined)
        if (window) {
            window.raise()
            return
        }
        if (!launch) return
        const entry = keys.map(key => AppSearch.lookupDesktopEntry(key)).find(found => !!found)
        if (entry) AppSearch.launchEntry(entry)
    }

    function open(id): void {
        const sender = root._sender(id)
        if ((sender?.actions ?? []).some(action => action.identifier === "default")) {
            root.attemptInvokeAction(id, "default")
            return
        }
        root._focusSender(sender ?? root.list.find(notif => notif.notificationId === id), true)
        root.timeoutNotification(id)
    }

    // A typed answer to a notification that takes one; the sender closes it or sends a new one.
    function replyTo(id, text) {
        const reply = String(text ?? "").trim()
        if (reply.length === 0) return false
        const notif = root._sender(id)
        if (!notif?.hasInlineReply) return false
        notif.sendInlineReply(reply)
        return true
    }

    function attemptInvokeAction(id, notifIdentifier) {
        const sender = root._sender(id)
        const action = sender?.actions?.find(action => action.identifier === notifIdentifier)
        if (action) {
            action.invoke()
            const viewing = root._isViewLikeAction(action.text)
            if (viewing || action.identifier === "default")
                root._focusSender(sender, viewing)
        } else if (sender) {
            console.warn("[Notifications] " + (sender.appName || "A sender") + " offers no action " + notifIdentifier)
        }
        root.discardNotification(id);
    }

    function triggerListChange() {
        root._groupsDirty = true
        root._updateGroups()
    }

    function refresh() {
        notifFileView.reload()
    }

    function ensureInitialized(): void {
        if (root._initialized)
            return;
        root._initialized = true;
        root.refresh()
    }

    // Enviar algunas notificaciones de prueba para previsualizar posición/sonido
    function sendTestNotifications() {
        const tests = [
            {
                summary: "Notification Position Test",
                body: "ii test notification 1 of 3 ~ Hi there!",
                icon: "preferences-system"
            },
            {
                summary: "Second Test",
                body: "ii notification 2 of 3 ~ Check it out!",
                icon: "applications-graphics"
            },
            {
                summary: "Third Test",
                body: "ii notification 3 of 3 ~ Enjoy!",
                icon: "face-smile"
            }
        ];

        for (let i = 0; i < tests.length; ++i) {
            const t = tests[i];
            Quickshell.execDetached([
                "notify-send",
                "-h", "int:transient:1",
                "-a", "Quickshell ii",
                "-i", t.icon,
                t.summary,
                t.body,
            ]);
        }
    }

    /// Notification management.
    IpcHandler {
        target: "notifications"

        /// Send test notifications
        function test(): void {
            root.sendTestNotifications()
        }

        /// Dismiss all notifications
        function clearAll(): void {
            root.discardAllNotifications()
        }

        /// Toggle Do Not Disturb mode
        function toggleSilent(): void {
            root.silent = !root.silent
        }

        /// Press a button on the newest notification that has it, as a click would (e.g. `open` on a new iNiR notice)
        function invokeAction(identifier: string): string {
            const notif = root.list.slice().reverse().find(n => (n.actions ?? []).some(a => a.identifier === identifier))
            if (!notif) return "No notification offers " + identifier
            root.attemptInvokeAction(notif.notificationId, identifier)
            return notif.summary
        }
    }

    Component.onCompleted: {
        // Lazy: load persistent notifications only when a UI needs them.
        // Initialize silent from config
        silent = Config.options?.notifications?.silent ?? false
    }

    function _urgencyOf(value): int {
        const said = String(value ?? "").toLowerCase()
        const at = Math.max(["0", "1", "2"].indexOf(said), ["low", "normal", "critical"].indexOf(said))
        return at >= 0 ? at : NotificationUrgency.Normal
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            const fileContents = notifFileView.text()
            root.list = JSON.parse(fileContents).map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    "actions": [], // Notification actions are meaningless if they're not tracked by the server or the sender is dead
                    "appIcon": root.appIconOf(notif),
                    "appName": notif.appName,
                    "desktopEntry": notif.desktopEntry ?? "",
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": root._urgencyOf(notif.urgency),
                });
            }).filter(notif => notif !== null);
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })

            _log("[Notifications] File loaded")
            root.idOffset = maxId
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                // Ensure parent directory exists
                const parentDir = root.filePath.substring(0, root.filePath.lastIndexOf('/'))
                Quickshell.execDetached(["mkdir", "-p", parentDir])
                root.list = []
                // later: stock Quickshell forgets a write started inside its own load signal
                Qt.callLater(() => notifFileView.setText(stringifyList(root.list)))
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }
}
