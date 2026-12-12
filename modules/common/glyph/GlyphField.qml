pragma ComponentBehavior: Bound

/**
 * Takes a surface apart into glyphs where the pointer goes, and puts it back together behind it.
 *
 * Lay it over anything: `GlyphField { anchors.fill: cover; source: cover; radius: cover.radius }`. `source` is a sibling,
 * never an ancestor. Without a source it is a ground: an empty surface that shows a faint print of glyphs under the pointer.
 * Nothing is captured or drawn until it is touched, and it stops drawing while the pointer rests.
 */

import QtQuick
import qs.modules.common
import qs.modules.common.functions

Item {
    id: root
    /// What comes apart. Any item: an image, a drawing, a whole card.
    property Item source: null
    /// The source redraws by itself (a video, an animation): read it every frame while touched.
    property bool moving: false
    property bool active: true
    /// type, dash, coin, tile, dust; empty follows the family.
    property string hand: ""
    property real radius: 0
    property real reach: Math.max(36, Math.min(150, Math.min(root.width, root.height) * 0.36)) * Glyph.strength
    /// Glyphs that stand at the edge of the light with nobody touching it, 0..1.
    property real rest: 0
    /// How much of the theme's tones the pointer brings out; discs wear them most.
    property real colour: ({ coin: 0.85, tile: 0.5, dash: 0.35 })[root.worn] ?? 0.12
    property color tint: Appearance.colors.colPrimary
    property color warmth: Appearance.colors.colTertiary
    property color pale: ColorUtils.atTone(root.tint, 88)
    /// How strongly an empty ground answers.
    property real ground: root.source ? 0.8 : 0.5
    /// The item whose hover is followed. By default the one that holds this, so a button laid over the picture does not
    /// hide the pointer from it; name the card when the button is further out.
    property Item tracker: root.parent
    /// 0 whole, 1 gone: the surface leaves in glyphs from `origin` (0..1 of the box).
    property real veil: 0
    property point origin: Qt.point(0.5, 0.5)
    /// A frozen picture of its own, in place of capturing `source`.
    property var picture: null

    readonly property string worn: Glyph.hands.includes(root.hand) ? root.hand : Glyph.hand
    readonly property bool allowed: root.active && root.visible && Glyph.enabled && root.width > 8 && root.height > 8
    readonly property bool near: root.pointer.x > -root.reach * 0.7 && root.pointer.y > -root.reach * 0.7
        && root.pointer.x < root.width + root.reach * 0.7 && root.pointer.y < root.height + root.reach * 0.7
    readonly property bool touched: root.allowed && hover.hovered && root.near
    readonly property bool engaged: root.allowed && (root.touched || root._alive || root.rest > 0) || root.veil > 0
    property bool _alive: false

    HoverHandler {
        id: hover
        parent: root.tracker ?? root
        enabled: root.allowed
    }
    readonly property point pointer: root.mapFromItem(root.tracker ?? root, hover.point.position.x, hover.point.position.y)

    // The wake: the head follows the hand with a little weight and leaves points behind; each unwinds as it fades.
    property var _wake: []
    // A matrix starts as the identity: a point at full strength in the corner.
    readonly property matrix4x4 _still: Qt.matrix4x4(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    property matrix4x4 _a: root._still
    property matrix4x4 _b: root._still
    property matrix4x4 _c: root._still
    onTouchedChanged: {
        if (!root.touched) return
        if (!root._alive || root._wake.length === 0)
            root._wake = [{ x: root.pointer.x, y: root.pointer.y, s: 0, t: 0 }]
        root._alive = true
        ticker.start()
    }
    onPointerChanged: if (root.touched && !ticker.running) ticker.start()
    onAllowedChanged: if (!root.allowed) { ticker.stop(); root._alive = false; root._wake = []; root._publish() }

    function _publish(): void {
        const w = root._wake
        const sheet = from => {
            const p = i => w[from + i] ?? ({ x: 0, y: 0, s: 0, t: 0 })
            const [a, b, c, d] = [p(0), p(1), p(2), p(3)]
            return Qt.matrix4x4(a.x, b.x, c.x, d.x, a.y, b.y, c.y, d.y, a.s, b.s, c.s, d.s, a.t * a.s, b.t * b.s, c.t * c.s, d.t * d.s)
        }
        root._a = sheet(0)
        root._b = sheet(4)
        root._c = sheet(8)
    }
    FrameAnimation {
        id: ticker
        onTriggered: {
            const dt = Math.min(0.05, frameTime)
            const wake = root._wake
            const head = wake[0]
            if (!head) { stop(); return }
            const pull = 1 - Math.exp(-dt * 15)
            const dx = (root.pointer.x - head.x) * (root.touched ? pull : 0), dy = (root.pointer.y - head.y) * (root.touched ? pull : 0)
            head.x += dx
            head.y += dy
            const speed = Math.hypot(dx, dy) / Math.max(dt, 0.001) / root.reach
            const side = dx * 0.7 - dy > 0 ? 1 : -1
            const aim = root.touched ? (speed > 0.15 ? side * Math.min(3.4, 1.1 + speed * 0.42) : head.t * 0.999) : 0
            head.t += (aim - head.t) * (1 - Math.exp(-dt * (speed > 0.15 ? 4.5 : 1.6)))
            const rest = root.touched ? 1 : 0
            head.s += (rest - head.s) * (1 - Math.exp(-dt * (rest ? 7 : 3.4)))
            const last = wake[1]
            if (root.touched && (!last || Math.hypot(head.x - last.x, head.y - last.y) > root.reach * 0.42) && head.s > 0.3)
                wake.splice(1, 0, { x: head.x, y: head.y, s: head.s * 0.86, t: head.t * 0.55 })
            let stir = speed > 0.02 || Math.abs(rest - head.s) > 0.004
            for (let i = wake.length - 1; i >= 1; i--) {
                wake[i].s *= Math.exp(-dt * 2.3)
                if (wake[i].s < 0.015 || i > 11) wake.splice(i, 1)
                else stir = true
            }
            root._publish()
            if (!stir) {
                stop()
                if (!root.touched) { root._alive = false; root._wake = [] }
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: root.engaged
        sourceComponent: Item {
            ShaderEffectSource {
                id: shot
                anchors.fill: parent
                visible: false
                sourceItem: root.picture ? null : root.source
                live: root.moving || root.rest > 0
                mipmap: true
                smooth: true
            }
            ShaderEffect {
                anchors.fill: parent
                supportsAtlasTextures: false
                readonly property var picture: root.picture ?? shot
                readonly property real fine: root.source ? Math.max(0.78, Math.min(1.12, Math.min(width, height) / 240)) : 1
                readonly property vector4d box: Qt.vector4d(width, height, root.radius, Math.max(3, Math.round(Glyph.pitch(root.worn) * fine * 2) / 2))
                readonly property vector4d hand: Qt.vector4d(Math.max(0, Glyph.hands.indexOf(root.worn)), root.rest, root.source || root.picture ? 1 : 0, Math.max(8, root.reach))
                readonly property vector4d veil: Qt.vector4d(root.veil, root.origin.x, root.origin.y, root.colour)
                readonly property color a_: ColorUtils.glow(root.tint)
                readonly property color b_: ColorUtils.glow(root.warmth)
                readonly property vector4d inkA: Qt.vector4d(a_.r, a_.g, a_.b, root.ground)
                readonly property vector4d inkB: Qt.vector4d(b_.r, b_.g, b_.b, 1)
                readonly property vector4d inkC: Qt.vector4d(root.pale.r, root.pale.g, root.pale.b, 1)
                readonly property matrix4x4 wakeA: root._a
                readonly property matrix4x4 wakeB: root._b
                readonly property matrix4x4 wakeC: root._c
                fragmentShader: Qt.resolvedUrl("GlyphField.frag.qsb")
            }
        }
    }
}
