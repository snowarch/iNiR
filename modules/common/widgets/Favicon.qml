import qs.modules.common
import Qt5Compat.GraphicalEffects
import QtQuick
import Quickshell.Io
import Quickshell.Widgets

IconImage {
    id: root
    property string url
    property string displayText

    property real size: 32
    property string downloadUserAgent: Config.options?.networking.userAgent ?? ""
    property string faviconDownloadPath: Directories.favicons
    // Only a DNS name belongs in a cache key or a remote lookup. Never send
    // credentials, query strings or arbitrary citation text to the icon service.
    readonly property string domainName: {
        const match = /^(?:https?:\/\/)?(?:www\.)?([^\s\/?#:]+)(?::\d{1,5})?(?:[\/?#]|$)/i.exec(url);
        if (!match) return "";
        const host = match[1].toLowerCase();
        const name = host.startsWith("vertexaisearch.") && displayText ? displayText.toLowerCase() : host;
        if (name.length > 251 || !/\.[a-z][a-z0-9-]*$/.test(name)) return "";
        return name.split(".").every(part => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(part)) ? name : "";
    }
    readonly property string faviconUrl: `https://www.google.com/s2/favicons?domain=${domainName}&sz=32`
    readonly property string fileName: domainName ? `${domainName}.ico` : ""
    readonly property string faviconFilePath: fileName ? `${faviconDownloadPath}/${fileName}` : ""
    property string urlToLoad

    // A new delegate owns each lookup, so a late result cannot replace a newer icon.
    Instantiator {
        model: root.faviconFilePath ? [root.faviconFilePath] : []
        delegate: Process {
            id: lookup
            required property string modelData
            property bool downloading: false
            command: ["test", "-s", modelData]
            Component.onCompleted: running = true
            onExited: (code, status) => {
                if (modelData !== root.faviconFilePath) return;
                if (code === 0) {
                    root.urlToLoad = modelData;
                } else if (code === 1 && !downloading) {
                    downloading = true;
                    // Don't leave HTTP error pages in the cache.
                    command = ["curl", "-q", "-fsL", "--proto", "=https", "--max-time", "10",
                               "--remove-on-error", "-o", modelData, "-A", root.downloadUserAgent, root.faviconUrl];
                    running = true;
                }
            }
        }
    }

    source: root.urlToLoad && root.urlToLoad === root.faviconFilePath ? Qt.resolvedUrl(root.urlToLoad) : ""
    implicitSize: root.size

    layer.enabled: true
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.implicitSize
            height: root.implicitSize
            radius: Appearance.rounding.full
        }
    }
}
