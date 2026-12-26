import QtQuick
import Quickshell.Io

// A sum worked out by qalc while it is being written: units, currencies and percentages too. `answer` is empty until
// there is one, and `worked` says each one with the words it answers.
Item {
    id: root

    property string words: ""
    readonly property string answer: root.of === root.words ? root.is : ""
    property string of: ""
    property string is: ""
    // qalc (libqalculate) is not on this computer.
    property bool lacking: false
    signal worked(string of, string is)

    visible: false
    onWordsChanged: if (root.words.length > 0) wait.restart(); else wait.stop()
    Timer {
        id: wait
        interval: 90
        // Signs as people write them, and as the keys of a calculator show them.
        onTriggered: { run.asked = root.words; run.exec(["qalc", "-t", root.words.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-")]) }
    }
    Process {
        id: run
        property string asked: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim().split("\n").pop()
                if (run.asked !== root.words || found.length === 0) return
                root.is = found
                root.of = run.asked
                root.worked(run.asked, found)
            }
        }
        onExited: code => { if (code === 127 || code === 255) root.lacking = true }
    }

    // Whether words typed in a search are a sum: figures with a sign between them, or an amount in another unit.
    function isSum(text: string): bool {
        return /\d/.test(text) && (/[+*\/^%()×÷−]/.test(text) || /\d\s*-\s*[\d.(]/.test(text) || /\d\s*[^\s\d]+\s+(to|in|a|en|of|de)\s+\S/i.test(text))
    }
}
