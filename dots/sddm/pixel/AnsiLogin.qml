// ANSi's login: a console that asks who you are, written over the wallpaper in cells. Everything stands on a grid of one
// letter. Plain rectangles and text: it looks the same on the software renderer and on any Qt 6 a distribution ships.
import QtQuick 2.15
import "."

LoginSurface {
    id: root
    field: entry.input
    clockBlock: clock
    accountBlock: pane
    editableParts: ({ date: day, avatar: face, name: who, password: line, controls: ways })

    // ── The grid ──
    readonly property string mono: {
        const asked = String(root.core.cfg("ansiFont", "JetBrains Mono"))
        const all = Qt.fontFamilies()
        const bare = name => String(name).toLowerCase().replace(/[^a-z0-9]/g, "")
        return all.includes(asked) ? asked : all.find(name => bare(name).startsWith(bare(asked)) && !/propo/i.test(name)) || "monospace"
    }
    readonly property int letter: Math.max(12, Math.round(16 * root.d))
    FontMetrics { id: metrics; font.family: root.mono; font.pixelSize: root.letter }
    readonly property real advance: metrics.advanceWidth("0000000000") / 10
    readonly property int cw: Math.max(6, Math.round(root.advance))
    readonly property int ch: Math.max(root.letter + 2, Math.round(metrics.height * 1.1))
    function snapX(v) { return Math.round(v / root.cw) * root.cw }
    function snapY(v) { return Math.round(v / root.ch) * root.ch }
    readonly property string letterCase: String(root.core.cfg("ansiCase", "lower"))
    function say(text) { const s = String(text || ""); return root.letterCase === "upper" ? s.toUpperCase() : root.letterCase === "asis" ? s : s.toLowerCase() }

    // ── The palette the family's apps wear, dark as a console is ──
    readonly property color ground: root.design.backgroundColor || root.core.cfg("surfaceColor", "#12131a")
    readonly property color ink: root.core.cfg("onSurfaceColor", "#cdd6f4")
    readonly property color hue: root.design.accent || root.core.cfg("primaryColor", "#a8c7fa")
    readonly property color danger: root.core.cfg("errorColor", "#f38ba8")
    function mix(a, b, share) { return Qt.rgba(a.r * share + b.r * (1 - share), a.g * share + b.g * (1 - share), a.b * share + b.b * (1 - share), 1) }
    readonly property color soft: root.mix(root.ink, root.ground, 0.8)
    readonly property color dim: root.mix(root.ink, root.ground, 0.62)
    readonly property color line: root.mix(root.ink, root.ground, 0.34)
    readonly property color inkOnHue: 0.299 * root.hue.r + 0.587 * root.hue.g + 0.114 * root.hue.b > 0.5 ? "#0b0b0e" : "#ffffff"
    readonly property color tone: root.core.failed ? root.danger : root.hue
    readonly property string frame: String(root.core.cfg("ansiFrame", "round"))
    readonly property string figures: String(root.core.cfg("ansiDigits", "block"))

    component Words: LoginText {
        property bool label: false
        property string say: ""
        text: label ? root.say(say) : say
        textFormat: Text.PlainText
        color: root.ink
        height: root.ch
        verticalAlignment: Text.AlignVCenter
        font.family: root.mono
        font.pixelSize: root.letter
        font.letterSpacing: root.cw - root.advance
    }
    // A picture in square cells: one pixel of a tiny copy for each. No shader, so any renderer draws it.
    component Cells: Item {
        id: cells
        property alias source: tiny.source
        property int size: root.cw
        property real zoom: 1
        property real focusX: 50
        property real focusY: 50
        readonly property bool ready: tiny.status === Image.Ready
        clip: true
        Image {
            id: tiny
            sourceSize: Qt.size(Math.max(1, Math.ceil(cells.width * cells.zoom / cells.size)), Math.max(1, Math.ceil(cells.height * cells.zoom / cells.size)))
            fillMode: Image.PreserveAspectCrop
            width: implicitWidth * cells.size
            height: implicitHeight * cells.size
            x: Math.round((cells.width - width) * cells.focusX / 100 / cells.size) * cells.size
            y: Math.round((cells.height - height) * cells.focusY / 100 / cells.size) * cells.size
            smooth: false
            mipmap: false
            asynchronous: true
            cache: false
        }
    }
    // A pane: its drawn line, and a title and a tag in it. `drawn` brings it row by row.
    component Pane: Item {
        id: box
        property string title: ""
        property string tag: ""
        property color stroke: root.line
        property real drawn: 1
        default property alias content: inside.data
        readonly property alias inside: inside
        readonly property int cols: Math.round(box.width / root.cw)
        readonly property int rows: Math.round(box.height / root.ch)
        readonly property bool typed: root.frame === "ascii"
        Item {
            width: box.width
            height: box.drawn >= 1 ? box.height : Math.ceil(box.rows * box.drawn) * root.ch
            clip: box.drawn < 1
            Rectangle { width: box.width; height: box.height; color: Qt.rgba(root.ground.r, root.ground.g, root.ground.b, 0.92) }
            Canvas {
                id: rule
                width: box.width
                height: box.height
                visible: !box.typed && root.frame !== "none"
                readonly property var watched: [box.stroke, box.title, box.tag, width, height, root.frame, root.cw, root.ch]
                onWatchedChanged: rule.requestPaint()
                onAvailableChanged: rule.requestPaint()
                onPaint: {
                    const ctx = rule.getContext("2d")
                    ctx.reset()
                    const thin = Math.max(1, Math.round(root.letter / 13))
                    const w = root.frame === "heavy" ? thin * 2 : root.frame === "block" ? root.cw : thin
                    const trace = (off, wide) => {
                        const x = Math.floor(root.cw / 2) + off + wide / 2, y = Math.floor(root.ch / 2) + off + wide / 2
                        const across = rule.width - x * 2, down = rule.height - y * 2
                        const r = root.frame === "round" ? Math.round(root.cw * 0.9) : 0
                        ctx.lineWidth = wide
                        ctx.strokeStyle = box.stroke
                        ctx.beginPath()
                        ctx.moveTo(x + r, y)
                        ctx.arcTo(x + across, y, x + across, y + down, r)
                        ctx.arcTo(x + across, y + down, x, y + down, r)
                        ctx.arcTo(x, y + down, x, y, r)
                        ctx.arcTo(x, y, x + across, y, r)
                        ctx.closePath()
                        ctx.stroke()
                    }
                    if (root.frame === "double") { trace(-thin * 1.5, thin); trace(thin * 1.5, thin) }
                    else trace(-Math.floor(w / 2), w)
                    if (box.title.length > 0) ctx.clearRect(root.cw * 1.5, 0, head.width + root.cw, root.ch)
                    if (box.tag.length > 0) ctx.clearRect(tail.x - root.cw * 0.5, 0, tail.width + root.cw, root.ch)
                }
            }
            Words { visible: box.typed; say: "+-" + " ".repeat(box.title.length) + "-".repeat(Math.max(0, box.cols - 4 - box.title.length - box.tag.length)) + " ".repeat(box.tag.length) + "-+"; color: box.stroke }
            Words { visible: box.typed; y: box.height - root.ch; say: "+" + "-".repeat(Math.max(0, box.cols - 2)) + "+"; color: box.stroke }
            Repeater {
                model: box.typed ? (box.rows - 2) * 2 : 0
                Words { required property int index; x: index % 2 ? box.width - root.cw : 0; y: (1 + Math.floor(index / 2)) * root.ch; say: "|"; color: box.stroke }
            }
            Words { id: head; x: root.cw * 2; label: true; say: box.title; color: box.stroke === root.line ? root.soft : box.stroke; font.bold: true }
            Words { id: tail; x: box.width - width - root.cw * 2; say: box.tag; color: root.dim }
            Item {
                id: inside
                x: root.cw * 3
                y: root.ch
                width: box.width - x * 2
                height: box.height - root.ch * 2
            }
        }
    }
    component Way: Item {
        id: way
        property string say: ""
        signal activated()
        width: said.width
        height: root.ch
        Rectangle { anchors.fill: parent; color: root.hue; visible: over.containsMouse }
        Words { id: said; label: true; say: "[ " + way.say + " ]"; color: over.containsMouse ? root.inkOnHue : root.soft }
        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: way.activated() }
    }

    // ── The desktop's picture ──
    Rectangle { anchors.fill: parent; color: root.ground }
    Cells {
        anchors.fill: parent
        source: root.background
        zoom: Math.max(1, Math.min(1.8, (root.design.zoom || 100) / 100))
        focusX: root.design.focusX === undefined ? 50 : root.design.focusX
        focusY: root.design.focusY === undefined ? 50 : root.design.focusY
        opacity: ready ? 1 - Math.max(0, Math.min(95, root.design.dim === undefined ? 45 : root.design.dim)) / 100 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }

    readonly property int cols: Math.min(60, Math.floor(root.width / root.cw) - 4)
    readonly property int stackX: root.snapX((root.width - root.cols * root.cw) / 2)
    readonly property int stackY: root.snapY((root.height - clock.height - pane.height - root.ch) / 2)
    // A shake in whole cells.
    readonly property int nudge: Math.round(root.shakeX / Math.max(1, 7 * root.d)) * root.cw

    Pane {
        id: clock
        width: root.cols * root.cw
        height: (Math.ceil(figure.height / root.ch) + (day.visible ? 5 : 4)) * root.ch
        x: root.place("cx", root.width, width, root.stackX)
        y: root.place("cy", root.height, height, root.stackY)
        drawn: Math.min(1, root.entrance * 2.2) * (1 - root.release)
        title: String(sddm.hostName || "iNiR")
        tag: "tty1"
        // Letters of five rows, as a terminal builds them.
        Item {
            id: figure
            readonly property var shapes: ({ "0": "####.##.##.####", "1": "##..#..#..#.###", "2": "###..#####..###", "3": "###..#.##..####", "4": "#.##.####..#..#", "5": "####..###..####",
                "6": "####..####.####", "7": "###..#..#..#..#", "8": "####.#####.####", "9": "####.####..####", ":": ".#.#." })
            readonly property string shown: root.core.hours + ":" + root.core.minutes
            readonly property int unit: Math.max(1, Math.min(Math.floor((root.cols - 8) / Math.max(1, figure.dots)), Math.round(2 * (root.design.size || 100) / 100)))
            readonly property int dots: Array.from(figure.shown).reduce((sum, c) => sum + (c === ":" ? 1 : 3) + 1, -1)
            readonly property var lit: {
                const list = []
                let at = 0
                for (const c of figure.shown) {
                    const shape = figure.shapes[c] || ""
                    const wide = c === ":" ? 1 : 3
                    for (let i = 0; i < shape.length; i++) if (shape[i] === "#") list.push({ x: at + i % wide, y: Math.floor(i / wide) })
                    at += wide + 1
                }
                return list
            }
            readonly property int wide: figure.unit * root.cw
            readonly property int tall: figure.unit * Math.round(root.ch / 2)
            y: root.ch
            anchors.horizontalCenter: parent.horizontalCenter
            width: figure.dots * figure.wide
            height: figure.tall * 5
            Repeater {
                model: figure.lit
                Rectangle {
                    required property var modelData
                    x: modelData.x * figure.wide
                    y: modelData.y * figure.tall
                    width: figure.wide
                    height: figure.tall
                    scale: root.figures === "dots" ? 0.76 : 1
                    radius: root.figures === "dots" ? Math.min(width, height) / 2 : 0
                    color: root.figures === "outline" ? "transparent" : root.tone
                    border.width: root.figures === "outline" ? 1 : 0
                    border.color: root.tone
                }
            }
        }
        Words {
            id: day
            transform: StudioOffset { part: day; canvas: root; design: root.design; key: "date" }
            visible: root.core.date.length > 0
            y: (Math.ceil(figure.height / root.ch) + 2) * root.ch
            anchors.horizontalCenter: parent.horizontalCenter
            label: true
            say: root.core.date + (root.core.meridiem.length > 0 ? "  " + root.core.meridiem : "")
            color: root.soft
        }
    }
    Pane {
        id: pane
        visible: root.primary
        width: root.cols * root.cw
        height: root.ch * 7
        x: root.place("ux", root.width, width, root.stackX) + root.nudge
        y: root.place("uy", root.height, height, root.stackY + clock.height)
        drawn: Math.max(0, Math.min(1, root.entrance * 2.2 - 0.5)) * (1 - root.release)
        stroke: root.tone
        title: root.core.text.login || "login"
        tag: root.core.manySessions ? root.core.sessionName : ""
        Cells {
            id: face
            transform: StudioOffset { part: face; canvas: root; design: root.design; key: "avatar" }
            visible: root.core.showAvatar && face.ready
            size: Math.max(3, Math.round(root.cw / 2))
            width: Math.round(root.ch * 5 / face.size) * face.size
            height: width
            source: config.rehearsal === true ? "" : faces.sources[faces.at] || ""
            QtObject {
                id: faces
                property int at: 0
                readonly property var sources: [root.core.userIcon, String(Qt.resolvedUrl("assets/user-face.png"))].filter(path => path.length > 0)
            }
        }
        // A face that is not there gives way to the next one, or to none.
        Image { visible: false; source: face.source; sourceSize: Qt.size(8, 8); asynchronous: true; onStatusChanged: if (status === Image.Error && faces.at + 1 < faces.sources.length) faces.at++ }
        Item {
            id: asks
            x: face.visible ? (Math.ceil(face.width / root.cw) + 2) * root.cw : 0
            y: root.ch
            width: parent.width - x
            height: root.ch * 4
            Row {
                id: who
                transform: StudioOffset { part: who; canvas: root; design: root.design; key: "name" }
                visible: root.core.showName
                Words { say: String(sddm.hostName || "iNiR") + " login: "; color: root.soft }
                Words { say: root.core.userLogin; font.bold: true }
                Words { visible: root.core.manyUsers; say: "  <>"; color: root.dim }
            }
            MouseArea { anchors.fill: who; enabled: root.core.manyUsers; cursorShape: Qt.PointingHandCursor; onClicked: root.core.nextUser() }
            Item {
                id: line
                transform: StudioOffset { part: line; canvas: root; design: root.design; key: "password" }
                y: root.ch
                width: parent.width
                height: root.ch
                Words { id: prompt; label: true; say: String(root.core.text.password || "Password") + ": "; color: root.soft }
                LoginEntry {
                    id: entry
                    x: prompt.width
                    width: parent.width - x
                    height: parent.height
                    d: root.d
                    busy: root.core.signingIn
                    markColour: root.tone
                    markSize: Math.round(root.cw * 0.8)
                    markGap: root.cw - markSize
                    markRadius: 0
                    caretColour: root.tone
                    caretWidth: root.cw
                    caretHeight: root.ch
                    placeholder: ""
                    fontFamily: root.mono
                    fontSize: root.letter
                    onSubmitted: root.core.signIn()
                    onEdited: root.core.typed()
                }
            }
            Words {
                visible: root.core.hint.length === 0 && root.core.signingIn && !root.core.succeeded
                y: root.ch * 3
                property int turn: 0
                say: "|/-\\"[turn]
                color: root.hue
                Timer { interval: 110; repeat: true; running: parent.visible; onTriggered: parent.turn = (parent.turn + 1) % 4 }
            }
            // What PAM answers, in its own words.
            Words {
                y: root.ch * 3
                visible: text.length > 0
                width: parent.width
                elide: Text.ElideRight
                say: root.core.hint
                color: root.core.hintIsWarning ? root.danger : root.soft
            }
        }
    }
    Rectangle {
        id: ways
        transform: StudioOffset { part: ways; canvas: root; design: root.design; key: "controls" }
        visible: root.primary
        width: run.width + root.cw * 2
        height: root.ch
        // Under the pane's right corner, or centred under it when they need more room than the pane has.
        x: width > (root.cols - 2) * root.cw ? root.snapX((root.width - width) / 2) : root.stackX + root.cols * root.cw - width - root.cw
        y: root.stackY + clock.height + pane.height
        color: Qt.rgba(root.ground.r, root.ground.g, root.ground.b, 0.92)
        opacity: root.entrance > 0.7 ? 1 - root.release : 0
        Row {
            id: run
            x: root.cw
            spacing: root.cw
            Way { visible: root.core.manySessions; say: root.core.sessionName; onActivated: root.core.nextSession() }
            Way { visible: root.core.manyLayouts; say: root.core.layoutName; onActivated: root.core.nextLayout() }
            Way { visible: sddm.canSuspend; say: root.core.text.suspend || "suspend"; onActivated: sddm.suspend() }
            Way { visible: sddm.canReboot; say: root.core.text.reboot || "reboot"; onActivated: sddm.reboot() }
            Way { visible: sddm.canPowerOff; say: root.core.text.shutdown || "shutdown"; onActivated: sddm.powerOff() }
        }
    }
}
