import QtQuick
import qs.modules.common
import qs.services

/**
 * What an 802.1X network (WPA2/WPA3-Enterprise) asks for before it lets somebody in. Families draw `fields` with their
 * own controls, writing each `value`; Network.signIn sends them. It outlives the row that shows it, so a scan or a
 * failed try loses nothing typed.
 */
QtObject {
    id: root

    component Field: QtObject {
        // text, secret, choice (one of `options`) or file (a path, with a chooser: Network.chooseSignInFile)
        property string kind: "text"
        property string label
        // For a control that shows no label beside it.
        property string placeholder: label
        property var options: []
        property bool shown: true
        // Behind "More options".
        property bool extra: false
        property string value
    }

    property bool more: false
    property string error: ""
    // The profile NetworkManager already has. Its password stays unless another is typed.
    property bool saved: false
    // The settings as they were in that profile: only what differs from them is written.
    property var _kept: ({})

    readonly property bool tls: method.value === "tls"
    // The saved password is the one this method asks for.
    readonly property bool remembered: root.saved && root.tls === (root._kept["802-1x.eap"] === "tls")
    readonly property bool tunnelled: method.value === "peap" || method.value === "ttls"

    readonly property Field identity: Field { label: Translation.tr("Username or email") }
    readonly property Field key: Field { label: Translation.tr("Your certificate (.p12 or .pem)"); kind: "file"; shown: root.tls }
    readonly property Field password: Field {
        kind: "secret"
        label: root.tls ? Translation.tr("Certificate password") : Translation.tr("Password")
        placeholder: root.remembered ? Translation.tr("Saved password") : label
    }
    readonly property Field method: Field {
        kind: "choice"; extra: true; value: "peap"
        label: Translation.tr("Authentication")
        options: [{ value: "peap", label: "PEAP" }, { value: "ttls", label: "TTLS" }, { value: "tls", label: "TLS" }]
        onValueChanged: if (root.tunnelled && !root.inner.options.some(option => option.value === root.inner.value)) root.inner.value = root.inner.options[0].value
    }
    readonly property Field inner: Field {
        kind: "choice"; extra: true; value: "mschapv2"; shown: root.tunnelled
        label: Translation.tr("Inner authentication")
        options: root.method.value === "ttls"
            ? [{ value: "pap", label: "PAP" }, { value: "mschapv2", label: "MSCHAPv2" }, { value: "gtc", label: "GTC" }]
            : [{ value: "mschapv2", label: "MSCHAPv2" }, { value: "gtc", label: "GTC" }]
    }
    readonly property Field certificate: Field {
        kind: "choice"; extra: true; value: "system"
        label: Translation.tr("Server certificate")
        options: [{ value: "system", label: Translation.tr("Known") }, { value: "file", label: Translation.tr("File") }, { value: "none", label: Translation.tr("Don't check") }]
    }
    readonly property Field authority: Field {
        kind: "file"; extra: true; shown: root.certificate.value === "file"
        label: Translation.tr("Certificate file")
    }
    readonly property Field domain: Field {
        extra: true; shown: root.certificate.value !== "none"
        label: Translation.tr("Server domain")
        placeholder: Translation.tr("%1 (optional)").arg(label)
    }
    readonly property Field anonymous: Field {
        extra: true; shown: root.tunnelled
        label: Translation.tr("Anonymous identity")
        placeholder: Translation.tr("%1 (optional)").arg(label)
    }
    // Where the cursor starts: after a refusal, on the password.
    readonly property Field first: identity.value.length > 0 ? password : identity
    readonly property var fields: [identity, key, password, certificate, authority, domain, method, inner, anonymous]
    readonly property var basics: root.fields.filter(field => !field.extra)
    readonly property var extras: root.fields.filter(field => field.extra)

    readonly property bool ready: identity.value.trim().length > 0
        && (root.tls ? root._path(key, "802-1x.private-key").length > 0 : root.remembered || password.value.length > 0)
        && (!authority.shown || root._path(authority, "802-1x.ca-cert").length > 0)
        && !root.fields.some(field => /[\r\n]/.test(field.value))

    // Left empty, the file the profile has.
    function _path(field: Field, name: string): string {
        return Directories.expandHome(field.value.trim()) || (root._kept[name] ?? "")
    }

    // nmcli's names for what the fields say.
    function _settings(): var {
        const eapInner = method.value === "ttls" && inner.value === "gtc"
        return {
            "802-1x.eap": method.value,
            "802-1x.identity": identity.value.trim(),
            "802-1x.anonymous-identity": anonymous.shown ? anonymous.value.trim() : "",
            "802-1x.phase2-auth": inner.shown && !eapInner ? inner.value : "",
            "802-1x.phase2-autheap": eapInner ? inner.value : "",
            "802-1x.system-ca-certs": certificate.value === "system" ? "yes" : "no",
            "802-1x.ca-cert": authority.shown ? root._path(authority, "802-1x.ca-cert") : "",
            "802-1x.domain-suffix-match": domain.shown ? domain.value.trim() : "",
            "802-1x.client-cert": root.tls ? root._path(key, "802-1x.private-key") : "",
            "802-1x.private-key": root.tls ? root._path(key, "802-1x.private-key") : ""
        }
    }
    /// The properties to write, as nmcli takes them.
    function changes(): var {
        const now = root._settings()
        const list = []
        for (const name in now)
            if (now[name] !== (root.saved ? root._kept[name] : "")) list.push(name, now[name])
        // A key without a password says so (4, not required), or NetworkManager waits for one.
        if (root.tls && !root.remembered && password.value.length === 0) list.push("802-1x.private-key-password-flags", "4")
        return list
    }
    /// What NetworkManager will ask for, for wifi-sign-in.sh.
    function secrets(): string {
        if (password.value.length === 0) return ""
        return Network.secretLine("802-1x.identity", identity.value.trim()) + "\n"
            + Network.secretLine(root.tls ? "802-1x.private-key-password" : "802-1x.password", password.value)
    }

    /// Starts from a saved profile (NMSettings.read()).
    function load(profile: var): void {
        const from = profile?.["802-1x"]
        if (!from) return
        // A certificate is kept as "file://PATH" and a closing nought, or whole.
        const path = bytes => {
            const text = Array.isArray(bytes) ? bytes.map(byte => String.fromCharCode(byte)).join("") : ""
            return text.startsWith("file://") ? decodeURIComponent(escape(text.slice(7).replace(/\0$/, ""))) : ""
        }
        identity.value = from.identity ?? ""
        method.value = from.eap?.[0] ?? "peap"
        inner.value = from["phase2-auth"] || from["phase2-autheap"] || inner.value
        certificate.value = from["system-ca-certs"] ? "system" : from["ca-cert"] ? "file" : "none"
        authority.value = path(from["ca-cert"])
        domain.value = from["domain-suffix-match"] ?? ""
        anonymous.value = from["anonymous-identity"] ?? ""
        key.value = path(from["private-key"])
        const kept = root._settings()
        // One written whole in the profile has no path to show.
        if (from["ca-cert"] && !authority.value) kept["802-1x.ca-cert"] = "kept"
        if (from["private-key"] && !key.value) kept["802-1x.client-cert"] = kept["802-1x.private-key"] = "kept"
        root._kept = kept
        root.saved = true
    }
}
