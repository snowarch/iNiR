pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.background.edit as Edit

// An online catalog's wallpapers in full rows, every picture as wide as its own shape asks, so a tall one is never cut
// to a wide frame. A family gives the gaps, the corners and what marks the chosen one (`mark`, a component that reads
// `parent.tile`); rows far from sight hold no pictures.
FocusScope {
    id: root

    required property var images
    property int current: 0
    property bool loading: false
    property real rowHeight: 170
    property real gap: 8
    property real radius: FamilyStyle.radiusTile
    // How far the chosen picture draws in, and its corners then.
    property real inset: 0
    property real chosenRadius: root.radius
    property color ground: FamilyStyle.fillQuiet
    // Room before the first row for a head that floats over the list, and how much of the head is over it now.
    property real lead: 0
    property real cover: 0
    // Room after the last row for what floats over the list's foot.
    property real tail: 0
    // A picker where the pointer marks and one press takes.
    property bool quick: false
    property Component mark: null
    property Component foot: null
    readonly property alias contentY: flick.contentY
    signal picked(int index)
    signal opened(int index)
    signal ended()

    readonly property bool ghostly: root.images.length === 0 && root.loading
    readonly property var ghosts: [1.78, 1.5, 0.72, 1.78, 1.6, 2.1, 1.78, 0.72, 1.5, 1.78, 1.6, 1.78, 2.1, 1.5].map(ratio => ({ width: ratio * 100, height: 100 }))
    readonly property var rows: root.lay(root.ghostly ? root.ghosts : root.images, flick.width, root.rowHeight, root.gap, root.lead)
    readonly property real end: root.rows.length > 0 ? root.rows[root.rows.length - 1].y + root.rows[root.rows.length - 1].h : root.lead

    function ratioOf(entry: var): real {
        const w = Number(entry?.width || 0), h = Number(entry?.height || 0)
        return w > 0 && h > 0 ? Math.max(0.7, Math.min(2.4, w / h)) : 16 / 9
    }
    function lay(items: var, wide: real, tall: real, gap: real, lead: real): var {
        const out = []
        if (wide <= 0) return out
        let line = [], sum = 0, y = lead
        const close = (h, full) => {
            let x = 0
            const cells = line.map((cell, k) => {
                const w = full && k === line.length - 1 ? wide - x : Math.round(h * cell.ratio)
                const placed = { entry: cell.entry, at: cell.at, x: x, w: w }
                x += w + gap
                return placed
            })
            out.push({ y: y, h: h, cells: cells })
            y += h + gap
            line = []
            sum = 0
        }
        items.forEach((entry, at) => {
            const ratio = root.ratioOf(entry)
            line.push({ entry: entry, at: at, ratio: ratio })
            sum += ratio
            const h = (wide - gap * (line.length - 1)) / sum
            if (h <= tall * 1.12) close(Math.round(h), true)
        })
        if (line.length > 0) close(Math.round(tall), false)
        return out
    }

    function toStart(): void { flick.contentY = 0 }
    function reveal(index: int): void {
        const at = root.rows.findIndex(row => row.cells.some(cell => cell.at === index))
        const row = root.rows[at]
        if (!row) return
        const top = at === 0 ? 0 : row.y - root.cover - root.gap * 2
        const bottom = Math.min(flick.contentHeight, row.y + row.h + root.gap * 3 + root.tail) - flick.height
        const now = flick.contentY
        if (now > top) flick.contentY = Math.max(0, top)
        else if (now < bottom) flick.contentY = bottom
        if (at >= root.rows.length - 2) root.ended()
    }
    // The picture above or below is the one whose middle is nearest.
    function beside(by: int): int {
        const at = root.rows.findIndex(row => row.cells.some(cell => cell.at === root.current))
        const from = root.rows[at]?.cells.find(cell => cell.at === root.current)
        const row = root.rows[Math.max(0, Math.min(root.rows.length - 1, at + by))]
        if (!from || !row || at + by < 0 || at + by >= root.rows.length) return root.current
        const middle = from.x + from.w / 2
        return row.cells.reduce((best, cell) => Math.abs(cell.x + cell.w / 2 - middle) < Math.abs(best.x + best.w / 2 - middle) ? cell : best).at
    }
    function go(index: int): void {
        if (root.images.length === 0) return
        const to = Math.max(0, Math.min(root.images.length - 1, index))
        root.picked(to)
        root.reveal(to)
    }
    function key(event: var): bool {
        const mirror = event.modifiers & (Qt.ControlModifier | Qt.AltModifier)
        if (mirror) return false
        if (event.key === Qt.Key_Right) root.go(root.current + 1)
        else if (event.key === Qt.Key_Left) root.go(root.current - 1)
        else if (event.key === Qt.Key_Down) root.go(root.beside(1))
        else if (event.key === Qt.Key_Up) root.go(root.beside(-1))
        else if (event.key === Qt.Key_PageDown) root.go(root.beside(3) === root.current ? root.images.length - 1 : root.beside(3))
        else if (event.key === Qt.Key_PageUp) root.go(root.beside(-3) === root.current ? 0 : root.beside(-3))
        else if (event.key === Qt.Key_Home) root.go(0)
        else if (event.key === Qt.Key_End) root.go(root.images.length - 1)
        else return false
        return true
    }

    StyledFlickable {
        id: flick
        anchors.fill: parent
        focus: true
        activeFocusOnTab: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: root.end + footer.height + root.gap + root.tail
        Keys.onPressed: event => { if (root.key(event)) event.accepted = true }
        Accessible.role: Accessible.List
        Accessible.name: Translation.tr("Online wallpapers")
        onContentYChanged: if (flick.contentY > 0 && flick.contentY + flick.height * 1.6 > flick.contentHeight) root.ended()
        layer.enabled: edge.active
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: edge.mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        Repeater {
            model: root.rows.length
            delegate: Loader {
                id: line
                required property int index
                readonly property var row: root.rows[line.index] ?? null
                y: line.row?.y ?? 0
                width: flick.width
                height: line.row?.h ?? 0
                active: line.row !== null && line.y + line.height > flick.contentY - flick.height * 0.6
                    && line.y < flick.contentY + flick.height * 1.6
                sourceComponent: Item {
                    Repeater {
                        model: line.row?.cells.length ?? 0
                        delegate: Tile { row: line.row }
                    }
                }
            }
        }
        Loader {
            id: footer
            y: root.end + (item ? root.gap : 0)
            width: flick.width
            active: root.foot !== null && root.images.length > 0
            height: item?.implicitHeight ?? 0
            sourceComponent: root.foot
        }
    }
    Edit.ScrollEdgeFade {
        id: edge
        anchors.fill: flick
        flick: flick
        blurs: false
        reach: Math.round(44 * FamilyStyle.density)
        headReach: root.cover + root.gap * 2
        headInset: root.cover
    }

    component Tile: Item {
        id: tile
        required property int index
        property var row: null
        readonly property var cell: tile.row?.cells[tile.index] ?? null
        readonly property var entry: tile.cell?.entry ?? null
        readonly property int at: tile.cell?.at ?? -1
        readonly property bool chosen: !root.ghostly && tile.at === root.current
        readonly property bool hovered: hit.containsMouse
        // The ring is the keyboard's: a click marks with the family's fill alone.
        readonly property bool focused: tile.chosen && flick.activeFocus
        readonly property string caption: String(tile.entry?.title || (tile.entry?.width ? tile.entry.width + " × " + tile.entry.height : ""))
        property real drawn: tile.chosen ? 1 : 0
        Behavior on drawn { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.moveDuration; easing.type: Easing.OutCubic } }
        x: tile.cell?.x ?? 0
        width: tile.cell?.w ?? 0
        height: tile.row?.h ?? 0

        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: root.inset * tile.drawn
            radius: root.radius + (root.chosenRadius - root.radius) * tile.drawn
            // Until it arrives a picture is a patch of its own colour, where the catalog tells it.
            color: root.ghostly ? Qt.alpha(root.ground, root.ground.a * Math.max(0.2, 1 - tile.at * 0.07))
                : tile.entry?.colors?.length > 0 ? tile.entry.colors[0] : root.ground
            StyledImage {
                id: picture
                anchors.fill: parent
                CatalogImageSource { id: thumb; remote: root.ghostly ? "" : String(tile.entry?.thumb_url || tile.entry?.preview_url || ""); status: picture.status }
                source: thumb.resolved
                fallbacks: tile.entry?.sample_url && !Wallhaven.catalogNeedsAgent(tile.entry.sample_url) ? [tile.entry.sample_url] : []
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.height: Math.round(root.rowHeight * 2)
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.revealDuration * 2 } }
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Math.min(parent.height, name.height + Math.round(30 * FamilyStyle.density))
                visible: opacity > 0
                opacity: (tile.hovered || (root.quick && tile.chosen)) && tile.caption.length > 0 ? 1 : 0
                Behavior on opacity { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.feedbackDuration } }
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.66) }
                }
                StyledText {
                    id: name
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Math.round(10 * FamilyStyle.density) }
                    text: tile.caption
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: FamilyStyle.onMedia
                    font.family: FamilyStyle.fontMain
                    font.pixelSize: FamilyStyle.typeMeta
                }
            }
        }
        Loader {
            readonly property Item tile: tile
            anchors.fill: parent
            active: root.mark !== null && !root.ghostly
            sourceComponent: root.mark
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            enabled: !root.ghostly
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: tile.caption
            // Only a pointer that moves marks: rows passing under a still one do not.
            onPositionChanged: if (root.quick && !tile.chosen) root.picked(tile.at)
            onClicked: {
                if (root.quick) { root.picked(tile.at); root.opened(tile.at); return }
                flick.forceActiveFocus(Qt.MouseFocusReason)
                if (tile.chosen) root.opened(tile.at)
                else root.picked(tile.at)
            }
        }
    }
}
