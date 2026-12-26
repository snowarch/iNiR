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
    property var list: []           // not list<var>: reading one element of those copies them all

    // Properties for fuzzy search (matching Cliphist.qml pattern)
    property bool sloppySearch: Config.options?.search?.sloppy ?? false
    property real scoreThreshold: 0.2

    // Preparing them all takes a while: the first search pays for it, not whoever only shows the list.
    readonly property var _prepared: ({ made: null })   // an object: writing in it wakes no binding
    onListChanged: root._prepared.made = null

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

        if (!root._prepared.made) root._prepared.made = Array.from(root.list).map(a => ({ name: Fuzzy.prepare(`${a}`), entry: a }))
        return Fuzzy.go(search, root._prepared.made, {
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
