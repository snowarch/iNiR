pragma Singleton
pragma ComponentBehavior: Bound

// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)

import Quickshell
import Quickshell.Io
import Quickshell.Networking as NativeNetwork
import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import qs.services.network

/**
 * Native NetworkManager link state; nmcli remains the compatibility path and
 * handles interactive Wi-Fi operations.
 */
Singleton {
    id: root

    property bool wifi: true
    property bool ethernet: false
    // A Wi-Fi adapter is there, its radio on or off.
    property bool wifiDevice: true

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property bool wifiConnecting: connectProc.running
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: []
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property int _cachedStrength: 0
    readonly property bool _wifiConnected: wifiStatus === "connected" || wifiStatus === "limited"
    readonly property int networkStrength: !_wifiConnected ? 0
        : Number.isFinite(_smoothedDbm) ? signalQuality(_smoothedDbm) : _cachedStrength
    onNetworkNameChanged: {
        _smoothedDbm = NaN
        // A list somebody opened follows what joins or falls by itself.
        if (wifiNetworks.length > 0) refreshActiveNetworkDetails()
    }
    on_WifiConnectedChanged: if (!_wifiConnected) _smoothedDbm = NaN
    onSimulatedLinkChanged: _smoothedDbm = NaN

    // NetworkManager's own check: full | limited | portal | none | unknown. Unknown (no check
    // configured, NM absent, not read yet) counts as online so nothing is hidden on a guess.
    property string connectivity: "unknown"
    property string simulatedConnectivity: ""
    // `inir network simulateLink "wifi 40"` stands in for NetworkManager's link state (wifi strength, searching,
    // connecting, radio off, cable, no adapter) until `off` or a restart; the probes stop writing while it holds.
    property string simulatedLink: ""
    readonly property string effectiveConnectivity: simulatedConnectivity || connectivity
    readonly property bool online: effectiveConnectivity === "full" || effectiveConnectivity === "unknown"
    readonly property string offlineReason: online ? ""
        : effectiveConnectivity === "portal" ? Translation.tr("Sign in to the network to go online")
        : effectiveConnectivity === "limited" ? Translation.tr("Connected, but no internet")
        : Translation.tr("No internet connection")
    // Gated on being *connected*, not on the radio being powered. wifiStatus is
    // only ever "connecting"/"disconnected" while the radio is on — i.e. while
    // wifiEnabled is true — so keying the strength icons off wifiEnabled both
    // rendered a stale full-strength icon after disconnecting and left the
    // "not_connected"/"wifi_find" branches permanently unreachable.
    property string materialSymbol: root.ethernet
        ? "lan"
        : !root.wifiEnabled
            ? "signal_wifi_off"
            : (root.wifiStatus === "connected" || root.wifiStatus === "limited")
                ? (
                    root.networkStrength >= 80 ? "signal_wifi_4_bar" :
                    root.networkStrength >= 55 ? "network_wifi_3_bar" :
                    root.networkStrength >= 30 ? "network_wifi_2_bar" :
                    root.networkStrength >= 10 ? "network_wifi_1_bar" :
                    "signal_wifi_0_bar"
                )
                : (root.wifiStatus === "connecting")
                    ? "signal_wifi_statusbar_not_connected"
                    : (root.wifiStatus === "disconnected")
                        ? "wifi_find"
                        : (root.wifiStatus === "disabled")
                            ? "signal_wifi_off"
                            : "signal_wifi_bad"

    property real _smoothedDbm: NaN
    property bool _procWirelessUnavailable: false

    // Convert live RSSI (dBm) to 0-100% (-50 dBm = 100%, -100 dBm = 0%).
    function signalQuality(dbm: real): int {
        return Math.max(0, Math.min(100, Math.round(2 * (dbm + 100))))
    }

    // Control
    function enableWifi(enabled = true): void {
        const cmd = enabled ? "on" : "off";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        wifiScanning = true;
        getNetworks.running = true;
        rescanProcess.running = true;
    }

    // NetworkManager groups compatible profiles by SSID. A profile's display
    // name can differ from it and a second band can have the stronger AP.
    function _wifiProfile(ssid: string): string {
        return root._newestProfile(ssid)?.uuid ?? ""
    }
    function _newestProfile(ssid: string): var {
        let found = null
        let newest = -1
        for (const device of NativeNetwork.Networking.devices.values) {
            if (device.type !== NativeNetwork.DeviceType.Wifi) continue
            for (const network of device.networks.values) {
                if (network.name !== ssid) continue
                for (const profile of network.nmSettings) {
                    if (!profile?.uuid) continue
                    const stamp = Number(profile.read()?.connection?.timestamp ?? 0)
                    if (stamp > newest) {
                        found = profile
                        newest = stamp
                    }
                }
            }
        }
        return found
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        if (!accessPoint || connectProc.running) return
        accessPoint.profileUuid = root._wifiProfile(accessPoint.ssid)
        if (accessPoint.enterprise) {
            if (accessPoint.profileUuid) root._signIn(accessPoint, [], "")
            else root._askSignIn(accessPoint, "")
        }
        else if (accessPoint.profileUuid || !accessPoint.security.includes("WPA")) root._activate(accessPoint, "")
        else accessPoint.askingPassword = true
    }

    /// Joins an enterprise network with what its form holds.
    function signIn(accessPoint: WifiAccessPoint): void {
        const form = accessPoint?.signIn
        if (!form?.ready || connectProc.running) return
        root._signIn(accessPoint, form.changes(), form.secrets())
    }

    /// Puts away what a network was asking for.
    function cancelWifi(accessPoint: WifiAccessPoint): void {
        if (!accessPoint) return
        accessPoint.askingPassword = false
        const form = accessPoint.signIn
        accessPoint.signIn = null
        form?.destroy()
    }

    property var _fileField: null
    /// Chooses the file a field of the form takes.
    function chooseSignInFile(field: var): void {
        root._fileField = field
        certificateDialog.open()
    }

    function _askSignIn(accessPoint: WifiAccessPoint, error: string): void {
        if (!accessPoint.signIn) {
            accessPoint.signIn = signInComp.createObject(accessPoint)
            accessPoint.signIn.load(root._newestProfile(accessPoint.ssid)?.read())
        }
        accessPoint.signIn.error = error
        accessPoint.askingPassword = true
    }

    /// A line of nmcli's passwd-file. A backslash and the spaces at both ends are escaped, or nmcli takes them away.
    function secretLine(name: string, value: string): string {
        return name + ":" + value.replace(/\\/g, "\\\\").replace(/^\s+|\s+$/g, ends => ends.replace(/\s/g, c => "\\0" + c.charCodeAt(0).toString(8)))
    }

    function _signIn(accessPoint: WifiAccessPoint, changes: var, secrets: string): void {
        const kinds = accessPoint.security
        const security = accessPoint.profileUuid ? []
            : ["wifi-sec.key-mgmt", !accessPoint.enterprise ? (/WPA[12]/.test(kinds) ? "wpa-psk" : "sae")
                : kinds.includes("802.1X") ? "wpa-eap" : "wpa-eap-suite-b-192"]
        accessPoint.askingPassword = false
        root.wifiConnectTarget = accessPoint
        connectProc.needsSecret = false
        connectProc.said = []
        connectProc.stdinEnabled = secrets.length > 0
        connectProc.input = secrets
        connectProc.exec([Directories.scriptsPath + "/lib/wifi-sign-in.sh", accessPoint.ssid, accessPoint.profileUuid, ...security, ...changes])
    }

    // Why an enterprise network was not joined, from the word wifi-sign-in.sh ends with. Empty when it never got to ask.
    function _refusal(why: string): string {
        return why === "certificate" ? Translation.tr("This computer doesn't know the network's certificate. Choose its file, or Don't check.")
            : why === "domain" ? Translation.tr("The network's certificate is for another domain.")
            : why === "login" ? Translation.tr("Couldn't sign in. Check the username and the password.")
            : why === "unknown" ? Translation.tr("Couldn't sign in. Check the username, the password and the server certificate.")
            : ""
    }
    // What a person can mend is said in their language; the rest, in nmcli's own words.
    function _failure(error: string): string {
        return error.includes("could not be found") ? Translation.tr("This network is out of range.")
            : error.includes("Failed to open file") ? Translation.tr("The certificate file couldn't be opened.")
            : error || Translation.tr("Couldn't connect")
    }

    function _activate(accessPoint: WifiAccessPoint, password: string): void {
        const uuid = accessPoint.profileUuid
        const args = uuid ? ["connection", "up", "uuid", uuid] : ["device", "wifi", "connect", accessPoint.ssid]
        accessPoint.askingPassword = false
        root.wifiConnectTarget = accessPoint
        connectProc.needsSecret = false
        connectProc.said = []
        connectProc.stdinEnabled = password.length > 0
        connectProc.input = password
        connectProc.exec(["nmcli", ...(password ? ["--ask"] : []), ...args])
    }

    function disconnectWifiNetwork(): void {
        if (!active) return
        const uuid = root._wifiProfile(active.ssid)
        disconnectProc.exec(["nmcli", "connection", "down", ...(uuid ? ["uuid", uuid] : ["id", active.ssid])])
    }

    function refreshActiveNetworkDetails(): void {
        if (!getNetworks.running) {
            getNetworks.running = true;
        }
    }

    function openPublicWifiPortal() {
        ShellExec.execDetachedArgs(["xdg-open", "https://nmcheck.gnome.org/"], "Open network check") // From some StackExchange thread, seems to work
    }

    function accessPointDetails(accessPoint, includeBssid = false): string {
        if (!accessPoint) return "";
        const details = [];
        if (accessPoint.strength >= 0)
            details.push(`${accessPoint.strength}%`);
        if (accessPoint.bandLabel.length > 0) {
            details.push(accessPoint.frequency > 0
                ? `${accessPoint.bandLabel} (${accessPoint.frequency} MHz)`
                : accessPoint.bandLabel);
        }
        if (accessPoint.rate.length > 0)
            details.push(accessPoint.rate);
        if (includeBssid && accessPoint.bssid.length > 0)
            details.push(accessPoint.bssid);
        return details.join(" | ");
    }

    function connectionTooltip(includeBssid = false): string {
        if (!root.wifiEnabled) return Translation.tr("Wi-Fi is disabled");
        if (root.ethernet) return Translation.tr("Ethernet connected");
        if (!root.networkName) return Translation.tr("Not connected");
        const details = root.accessPointDetails(root.active, includeBssid);
        return details.length > 0 ? `${root.networkName} | ${details}` : root.networkName;
    }

    function changePassword(network: WifiAccessPoint, password: string): void {
        if (!network || connectProc.running || !password || /[\r\n]/.test(password)) return
        network.profileUuid = root._wifiProfile(network.ssid)
        if (network.security.includes("WPA")) root._signIn(network, [], root.secretLine("802-11-wireless-security.psk", password))
        else root._activate(network, password)
    }

    Process {
        id: enableWifiProc
    }

    Process {
        id: connectProc
        property bool needsSecret: false
        property var said: []
        property string input: ""
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        // Supply a retry through nmcli's prompt, never in argv or by editing
        // a possibly unrelated profile that happens to share this name.
        onStarted: {
            if (!input) return
            write(input + "\n")
            input = ""
            stdinEnabled = false
        }
        stderr: SplitParser {
            onRead: line => {
                connectProc.said.push(line)
                if (/secrets were required|no secrets|password .*not given|psk: property is missing|802\.1x|^refused: login/i.test(line))
                    connectProc.needsSecret = true
            }
        }
        onExited: (exitCode, exitStatus) => {
            input = ""
            const target = root.wifiConnectTarget
            root.wifiConnectTarget = null
            const refused = target?.enterprise ? said.find(line => line.startsWith("refused: "))?.slice(9) ?? (needsSecret ? "unknown" : "") : ""
            if (exitCode === 0) {
                root.cancelWifi(target)
                root.refreshActiveNetworkDetails()
            }
            else if (refused) {
                root._askSignIn(target, root._refusal(refused))
                // What to change is behind More options.
                if (refused !== "login") target.signIn.more = true
            }
            // It fell for another reason: said with the form still there.
            else if (target?.signIn) root._askSignIn(target, root._failure((said.find(line => line.startsWith("Error: ")) ?? "").slice(7)))
            else if (target && target.isSecure && needsSecret) target.askingPassword = true
            else if (target) Quickshell.execDetached(["notify-send", "-a", "iNiR", Translation.tr("Wi-Fi"), Translation.tr("Not connected")])
        }
    }

    Process {
        id: disconnectProc
        onExited: getNetworks.running = true
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        stdout: SplitParser {
            onRead: {
                wifiScanning = false;
                getNetworks.running = true;
            }
        }
    }

    // Debounce timer for network status updates
    Timer {
        id: _updateDebounce
        interval: 200
        repeat: false
        onTriggered: root._doUpdate()
    }

    // Status update (debounced — nmcli monitor can emit rapid bursts)
    function update() {
        _updateDebounce.restart();
    }

    signal networkChanged()

    readonly property bool _nativeStatus: SystemInfo.runtimeHas(["network-link-state"])
        && typeof NativeNetwork.Networking.linkState?.ethernet === "boolean"

    on_NativeStatusChanged: {
        if (root._destroying) return
        subscriber.running = !root._nativeStatus
        root.update()
    }

    function _applyNativeLink(): void {
        if (root._destroying || !root._nativeStatus || root.simulatedLink.length > 0) return
        const state = NativeNetwork.Networking.linkState
        root.ethernet = state.ethernet
        root.wifi = state.wifi
        root.wifiDevice = state.wifiDevice
        root.wifiEnabled = state.wifiEnabled
        root.wifiStatus = state.wifiStatus
        root.connectivity = state.connectivity
        root.networkName = state.name
        if (root._wifiConnected) {
            if (Number.isFinite(state.strength)) root._cachedStrength = state.strength
            else updateNetworkStrength.running = true
        } else root._cachedStrength = 0
    }

    Connections {
        target: root._nativeStatus ? NativeNetwork.Networking : null
        ignoreUnknownSignals: true
        function onLinkStateChanged() { root._applyNativeLink() }
        function onConnectionsChanged() { root.update() }
    }

    // Actual update logic
    function _doUpdate() {
        if (root.simulatedLink.length > 0)
            return;
        if (root._nativeStatus) {
            root._applyNativeLink()
            root.networkChanged()
            return
        }
        root.networkChanged();
        updateConnectionType.startCheck();
        wifiStatusProcess.running = true
        updateNetworkStrength.running = true
    }

    property bool _destroying: false

    Component.onCompleted: {
        if (!root._nativeStatus) subscriber.running = true
        // Prime initial state even when NetworkManager is unavailable.
        Qt.callLater(() => root.update())
    }

    Component.onDestruction: {
        root._destroying = true
        monitorRetry.stop()
        subscriber.running = false
    }

    // A missing or restarting NetworkManager must not cause a tight spawn loop.
    Timer {
        id: monitorRetry
        interval: 1500
        onTriggered: if (!root._destroying && !root._nativeStatus) subscriber.running = true
    }

    Process {
        id: subscriber
        running: false
        command: ShellExec.parentBoundArgs(["nmcli", "monitor"])
        onStarted: root.update()
        onRunningChanged: if (!running && !root._destroying && !root._nativeStatus) monitorRetry.restart()
        stdout: SplitParser {
            onRead: root.update()
        }
    }

    Process {
        id: updateConnectionType
        property string buffer
        // LANG=C: nmcli localizes device STATE ("connected" → "conectado" etc.), and the
        // parser below matches English keywords. Without this, wifi state detection silently
        // fails on non-English desktops — indicator shows disconnected while actually connected.
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE d status && nmcli -t -f CONNECTIVITY g; busctl --system get-property org.freedesktop.NetworkManager /org/freedesktop/NetworkManager org.freedesktop.NetworkManager PrimaryConnectionType 2>/dev/null || echo unknown"]
        running: false
        function startCheck() {
            buffer = "";
            updateConnectionType.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                updateConnectionType.buffer += data + "\n";
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (root._nativeStatus || root.simulatedLink.length > 0)
                return;
            const lines = updateConnectionType.buffer.trim().split('\n');
            const primary = (lines.pop() ?? "").split('"')[1] ?? ""
            const connectivity = (lines.pop() ?? "").trim()
            let hasEthernet = false;
            let hasWifi = false;
            let wifiStatus = "disconnected";
            lines.forEach(line => {
                if (line.startsWith("ethernet:") && line.slice(9) === "connected")
                    hasEthernet = true;
                else if (line.includes("wifi:")) {
                    if (line.includes("disconnected")) {
                        wifiStatus = "disconnected"
                    }
                    else if (line.includes("connected")) {
                        hasWifi = true;
                        wifiStatus = "connected"

                        if (connectivity === "limited") {
                            hasWifi = false;
                            wifiStatus = "limited"
                        }
                    }
                    else if (line.includes("connecting")) {
                        wifiStatus = "connecting"
                    }
                    else if (line.includes("unavailable")) {
                        wifiStatus = "disabled"
                    }
                }
            });
            root.connectivity = ["full", "limited", "portal", "none"].includes(connectivity) ? connectivity : "unknown";
            root.wifiStatus = wifiStatus;
            root.ethernet = hasEthernet && primary !== "802-11-wireless";
            updateNetworkName.primary = primary
            updateNetworkName.running = true
            root.wifi = hasWifi;
            root.wifiDevice = lines.some(line => line.startsWith("wifi:"));
            // No active AP means no signal line. Clear the last reading here.
            if (wifiStatus !== "connected" && wifiStatus !== "limited")
                root._cachedStrength = 0;
        }
    }

    Process {
        id: updateNetworkName
        property string primary
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "c", "show", "--active"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                // A VPN is an active connection too, and it often sorts first, which used
                // to make the bar show the VPN profile's name instead of the network's.
                const carriers = ["802-11-wireless", "802-3-ethernet"];
                const skipped = ["vpn", "wireguard", "tun", "tap", "bridge", "loopback"];
                let carrier = "";
                let fallback = "";
                for (const line of text.split("\n")) {
                    if (line.trim().length === 0) continue;
                    const parts = line.replace(/\\:/g, "\u0000").split(":").map(part => part.replace(/\u0000/g, ":"));
                    if (parts.length < 2) continue;
                    const name = parts[0];
                    const type = parts[parts.length - 1];
                    if (carriers.includes(type)) {
                        if (type === updateNetworkName.primary) { carrier = name; break; }
                        if (!carrier) carrier = name
                    }
                    if (fallback.length === 0 && !skipped.includes(type)) fallback = name;
                }
                if (!root._nativeStatus && root.simulatedLink.length === 0)
                    root.networkName = carrier || fallback;
            }
        }
    }

    Process {
        id: updateNetworkStrength
        running: false
        environment: ({ LC_ALL: "C" })
        command: ["nmcli", "-t", "-f", "ACTIVE,SIGNAL", "device", "wifi", "list", "--rescan", "no"]
        stdout: SplitParser {
            onRead: data => {
                if (root.simulatedLink.length === 0 && (!root._nativeStatus || !Number.isFinite(NativeNetwork.Networking.linkState.strength)) && /^yes:\d+$/.test(data))
                    root._cachedStrength = Number(data.slice(4))
            }
        }
    }

    // NetworkManager's nmcli strength comes from the last scan and lags behind;
    // /proc/net/wireless exposes the live connection RSSI.
    FileView {
        id: wirelessStrength
        path: root._wifiConnected && !root.simulatedLink && !root._procWirelessUnavailable ? "/proc/net/wireless" : ""
        preload: true
        onLoaded: {
            if (!path) return
            // With several radios we cannot reliably identify the active interface here.
            const rows = text().split("\n").filter(l => /^\s*\S+:\s+\S+\s+\S+\s+-\d/.test(l))
            const dbm = rows.length === 1 ? parseFloat(rows[0].trim().split(/\s+/)[3]) : NaN
            root._smoothedDbm = dbm < 0 && dbm >= -120
                ? (Number.isFinite(root._smoothedDbm) ? root._smoothedDbm * 0.65 + dbm * 0.35 : dbm)
                : NaN
        }
        onLoadFailed: {
            if (!path) return
            root._smoothedDbm = NaN
            root._procWirelessUnavailable = true
        }
    }

    Timer {
        interval: 4000
        running: wirelessStrength.path.length > 0
        repeat: true
        onTriggered: wirelessStrength.reload()
    }

    Process {
        id: wifiStatusProcess
        command: ["nmcli", "radio", "wifi"]
        Component.onCompleted: running = !root._nativeStatus
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._nativeStatus && root.simulatedLink.length === 0)
                    root.wifiEnabled = text.trim() === "enabled";
            }
        }
    }

    Process {
        id: getNetworks
        running: false
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY,RATE", "device", "wifi", "list", "--rescan", "no"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3]?.replace(rep2, ":"),
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] || "",
                        rate: net[6] || ""
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                // Group networks by SSID and prioritize connected ones
                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else {
                        // Prioritize active/connected networks
                        if (network.active && !existing.active) {
                            networkMap.set(network.ssid, network);
                        } else if (!network.active && !existing.active) {
                            // If both are inactive, keep the one with better signal
                            if (network.strength > existing.strength) {
                                networkMap.set(network.ssid, network);
                            }
                        }
                        // If existing is active and new is not, keep existing
                    }
                }

                const wifiNetworks = Array.from(networkMap.values());

                const rNetworks = root.wifiNetworks;

                // One entry per name: on a campus the strongest antenna changes at every scan, and the entry somebody is
                // typing in, or joining, stays through it.
                const destroyed = rNetworks.filter(rn => !rn.askingPassword && rn !== root.wifiConnectTarget && !wifiNetworks.find(n => n.ssid === rn.ssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.ssid === network.ssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }
            }
        }
    }

    Process {
        id: connectivityCheck
        command: ["nmcli", "networking", "connectivity", "check"]
        onExited: root.update()
    }

    /// Whether the shell can reach the internet, as NetworkManager sees it. Surfaces that show online content
    /// (wallpaper sources, news, anime, weather, calendars, lyrics) read this to say why they are empty instead of
    /// failing quietly.
    IpcHandler {
        target: "network"

        /// Print the state as JSON: `online`, `connectivity` (`full`, `limited`, `portal`, `none`, `unknown`),
        /// connection name
        function status(): string {
            return JSON.stringify({
                online: root.online,
                connectivity: root.effectiveConnectivity,
                simulated: root.simulatedConnectivity !== "",
                simulatedLink: root.simulatedLink,
                ethernet: root.ethernet,
                wifi: root.wifiStatus,
                name: root.networkName
            });
        }
        /// Ask NetworkManager to check connectivity again, for example after signing in to a captive portal
        function check(): void {
            connectivityCheck.running = true;
        }
        /// Pretend the connectivity is `none`, `limited`, `portal` or `full` until the shell restarts; any other
        /// value clears it. For testing
        function simulate(state: string): string {
            const s = (state ?? "").trim();
            root.simulatedConnectivity = ["full", "limited", "portal", "none"].includes(s) ? s : "";
            return root.effectiveConnectivity;
        }
        // "wifi 40", "searching", "connecting", "radio off", "ethernet", "none" (no adapter) or "off".
        /// Pretend the link is `"wifi 40"` (a signal strength), `searching`, `connecting`, `"radio off"`, `ethernet`
        /// or `none` (no adapter) until `off` or a restart. For testing
        function simulateLink(spec: string): string {
            const words = String(spec ?? "").trim().toLowerCase().split(/\s+/).filter(w => w.length > 0);
            const kind = words[0] ?? "off";
            if (!["wifi", "searching", "connecting", "radio", "ethernet", "none"].includes(kind)) {
                root.simulatedLink = "";
                root.update();
                return status();
            }
            root.simulatedLink = kind;
            root.ethernet = kind === "ethernet";
            root.wifiEnabled = kind === "wifi" || kind === "searching" || kind === "connecting";
            root.wifiStatus = kind === "wifi" ? "connected" : kind === "connecting" ? "connecting"
                : kind === "searching" ? "disconnected" : "disabled";
            root.wifi = kind === "wifi";
            root.wifiDevice = kind !== "none";
            root._cachedStrength = kind === "wifi" ? Math.max(0, Math.min(100, parseInt(words[1] ?? "80") || 0)) : 0;
            root.networkName = kind === "wifi" ? "Simulated Wi-Fi" : kind === "ethernet" ? "Simulated cable" : "";
            return status();
        }
    }

    Component {
        id: apComp

        WifiAccessPoint {}
    }

    Component {
        id: signInComp

        WifiSignIn {}
    }

    FilePickerDialog {
        id: certificateDialog
        title: Translation.tr("Choose a certificate")
        currentFolder: "file://" + Directories.homePath
        nameFilters: [Translation.tr("Certificates") + " (*.pem *.crt *.cer *.der *.p12 *.pfx)", Translation.tr("All files") + " (*)"]
        onAccepted: if (root._fileField) root._fileField.value = decodeURIComponent(String(selectedFile)).replace(/^file:\/\//, "")
    }
}
