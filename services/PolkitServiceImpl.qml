pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// Internal implementation - loaded dynamically by PolkitService.qml
// Do NOT use directly, use PolkitService singleton instead
Scope {
    id: root
    property alias agent: polkitAgent
    property alias active: polkitAgent.isActive
    property alias flow: polkitAgent.flow
    readonly property bool interactionAvailable: root.flow?.isResponseRequired ?? false

    function cancel(): void {
        root.flow?.cancelAuthenticationRequest()
    }

    function submit(response: string): void {
        if (root.interactionAvailable)
            root.flow.submit(response)
    }

    PolkitAgent {
        id: polkitAgent
        onAuthenticationRequestStarted: {
            // Polkit orders identities according to policy, not necessarily the login user.
            // Prefer the login account only if the authority actually offered it.
            const users = root.flow.identities.filter(identity => !identity.isGroup)
            const username = Quickshell.env("USER") || Quickshell.env("LOGNAME")
            const preferred = users.find(identity => identity.string === username) ?? users[0]
            if (preferred && root.flow.selectedIdentity !== preferred)
                root.flow.selectedIdentity = preferred
        }
    }
}
