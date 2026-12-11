pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * Emojis.
 */
Singleton {
    id: root
    readonly property string emojiDataPath: Quickshell.shellPath("defaults/emoji-data.txt")
    property list<var> list

    // Properties for fuzzy search (matching Cliphist.qml pattern)
    property bool sloppySearch: Config.options?.search?.sloppy ?? false
    property real scoreThreshold: 0.2

    readonly property var preparedEntries: list.map(a => ({
        name: Fuzzy.prepare(`${a}`),
        entry: a
    }))

    function fuzzyQuery(search: string): var {
        if (root.sloppySearch) {
            const results = root.list.slice(0, 100).map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, preparedEntries, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function load() {
        emojiFileView.reload()
    }

    function updateEmojis(fileContent) {
        root.list = fileContent.split("\n").map(line => line.trim()).filter(line => line !== "")
    }

    FileView { 
        id: emojiFileView
        path: Qt.resolvedUrl(root.emojiDataPath)
        onLoadedChanged: {
            const fileContent = emojiFileView.text()
            root.updateEmojis(fileContent)
        }
    }
}
