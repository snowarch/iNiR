pragma ComponentBehavior: Bound

/**
 * Lets a surface come apart where the pointer goes: it loses focus, its light sheds grains that drift with the hand, and it
 * gathers again once the hand rests.
 *
 * Lay it over anything: `GlyphField { anchors.fill: cover; source: cover; radius: cover.radius }`. `source` is a sibling,
 * never an ancestor. Without a source it is a ground: an empty surface that lights a few grains under the pointer.
 * Nothing is captured or drawn until it is touched, only the part the wake reaches is drawn, and it stops at rest.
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
    property string surface: "pictures"
    /// A translucent source on a light surface sheds ink where it thins.
    property bool paper: false
    /// type, dash, coin, tile, dust; empty follows the family.
    property string hand: ""
    property real radius: 0
    property real reach: Math.max(30, Math.min(170, Math.min(root.width, root.height) * 0.42)) * Glyph.strength
    /// How much of the theme's tones the grains take; discs wear them most.
    property real colour: ({ coin: 0.5, tile: 0.25 })[root.worn] ?? 0.1
    property color tint: Appearance.colors.colPrimary
    property color warmth: Appearance.colors.colTertiary
    property color pale: ColorUtils.atTone(root.tint, 88)
    /// How strongly an empty ground answers.
    property real ground: 0.7
    /// The item whose hover is followed. By default the one that holds this, so a button laid over the picture does not
    /// hide the pointer from it; name the card when the button is further out.
    property Item tracker: root.parent
    /// 0 whole, 1 gone: the surface leaves in glyphs from `origin` (0..1 of the box).
    property real veil: 0
    property point origin: Qt.point(0.5, 0.5)
    /// A frozen picture of its own, in place of capturing `source`.
    property var picture: null

    readonly property string worn: Glyph.hands.includes(root.hand) ? root.hand : Glyph.hand
    readonly property bool allowed: root.active && root.visible && Glyph.allows(root.surface) && root.width > 8 && root.height > 8
    readonly property bool near: root.pointer.x > -root.reach * 0.7 && root.pointer.y > -root.reach * 0.7
        && root.pointer.x < root.width + root.reach * 0.7 && root.pointer.y < root.height + root.reach * 0.7
    readonly property bool touched: root.allowed && hover.hovered && root.near
    readonly property bool engaged: (root.allowed && ticker.running) || root.veil > 0

    // A lit drawing can answer the same stroke without another hover handler or clock.
    readonly property real impulse: root.engaged ? root._powerA.x : 0

    HoverHandler {
        id: hover
        parent: root.tracker ?? root
        enabled: root.allowed
    }
    readonly property point pointer: root.mapFromItem(root.tracker ?? root, hover.point.position.x, hover.point.position.y)

    // The wake: the head follows the hand with a little weight and leaves points behind. Each point pushes its matter the
    // way the hand was going; as it fades the push goes back to nothing, so every grain returns to its place.
    property var _wake: []
    // A matrix starts as the identity: a point at full strength in the corner.
    readonly property matrix4x4 _still: Qt.matrix4x4(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    property matrix4x4 _a: root._still
    property matrix4x4 _b: root._still
    property vector4d _powerA: Qt.vector4d(0, 0, 0, 0)
    property vector4d _powerB: Qt.vector4d(0, 0, 0, 0)
    property rect _drawn: Qt.rect(0, 0, 0, 0)
    readonly property int _points: 8
    onTouchedChanged: {
        if (!root.touched) {
            if (!ticker.running) root._wake = []
            return
        }
        if (root._wake.length === 0)
            root._wake = [{ x: root.pointer.x, y: root.pointer.y, s: 0, vx: 0, vy: 0 }]
        ticker.start()
    }
    onPointerChanged: if (root.touched && !ticker.running) ticker.start()
    onAllowedChanged: if (!root.allowed) { ticker.stop(); root._wake = []; root._publish() }

    function _publish(): void {
        const w = root._wake, none = { x: 0, y: 0, s: 0, vx: 0, vy: 0 }
        const p = i => w[i] ?? none
        const sheet = k => Qt.matrix4x4(p(k).x, p(k + 1).x, p(k + 2).x, p(k + 3).x, p(k).y, p(k + 1).y, p(k + 2).y, p(k + 3).y,
            p(k).vx, p(k + 1).vx, p(k + 2).vx, p(k + 3).vx, p(k).vy, p(k + 1).vy, p(k + 2).vy, p(k + 3).vy)
        let x0 = root.width, y0 = root.height, x1 = 0, y1 = 0
        for (const point of w) {
            const far = root.reach * 1.75
            x0 = Math.min(x0, point.x - far); y0 = Math.min(y0, point.y - far)
            x1 = Math.max(x1, point.x + far); y1 = Math.max(y1, point.y + far)
        }
        x0 = Math.max(0, Math.floor(x0)); y0 = Math.max(0, Math.floor(y0))
        x1 = Math.min(root.width, Math.ceil(x1)); y1 = Math.min(root.height, Math.ceil(y1))
        root._drawn = Qt.rect(x0, y0, Math.max(0, x1 - x0), Math.max(0, y1 - y0))
        root._a = sheet(0)
        root._b = sheet(4)
        root._powerA = Qt.vector4d(p(0).s, p(1).s, p(2).s, p(3).s)
        root._powerB = Qt.vector4d(p(4).s, p(5).s, p(6).s, p(7).s)
    }
    FrameAnimation {
        id: ticker
        onTriggered: {
            const dt = Math.min(0.05, frameTime)
            const wake = root._wake
            const head = wake[0]
            if (!head) { stop(); return }
            const pull = root.touched ? 1 - Math.exp(-dt * 11) : 0
            const dx = (root.pointer.x - head.x) * pull, dy = (root.pointer.y - head.y) * pull
            head.x += dx
            head.y += dy
            const pace = Math.hypot(dx, dy) / Math.max(dt, 0.001) / root.reach
            // A slow pass still lifts the grains. With the hand still, release the texture completely.
            const aim = root.touched ? Math.min(1, Glyph.intensity * 0.96 * Math.min(1, pace * 0.64)) : 0
            head.s += (aim - head.s) * (1 - Math.exp(-dt * (aim > head.s ? 11 : 3.2 / Glyph.trail)))
            const push = Math.min(0.95, Math.min(0.8, pace * 0.3) * Glyph.intensity) * root.reach, long = Math.max(0.001, Math.hypot(dx, dy))
            const lean = 1 - Math.exp(-dt * (pace > 0.1 ? 8 : 3))
            head.vx += ((pace > 0.04 ? dx / long * push : 0) - head.vx) * lean
            head.vy += ((pace > 0.04 ? dy / long * push : 0) - head.vy) * lean
            const last = wake[1]
            if (root.touched && head.s > 0.3 && (!last || Math.hypot(head.x - last.x, head.y - last.y) > root.reach * 0.5))
                wake.splice(1, 0, { x: head.x, y: head.y, s: head.s * 0.8, vx: head.vx, vy: head.vy })
            let stir = pace > 0.01 || Math.abs(aim - head.s) > 0.004 || Math.hypot(head.vx, head.vy) > 0.4
            const fade = Math.exp(-dt * 2.35 / Glyph.trail), back = Math.exp(-dt * 1.8 / Glyph.trail)
            for (let i = wake.length - 1; i >= 1; i--) {
                const point = wake[i]
                point.s *= fade
                point.vx *= back
                point.vy *= back
                if (point.s < 0.02 || i >= root._points) wake.splice(i, 1)
                else stir = true
            }
            root._publish()
            if (!stir) {
                stop()
                if (!root.touched) root._wake = []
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
                live: root.moving
                mipmap: true
                smooth: true
            }
            ShaderEffect {
                readonly property rect part: root.veil > 0 ? Qt.rect(0, 0, root.width, root.height) : root._drawn
                x: part.x
                y: part.y
                width: part.width
                height: part.height
                supportsAtlasTextures: false
                readonly property var picture: root.picture ?? shot
                readonly property bool pictured: root.source !== null || root.picture !== null
                readonly property real fine: Math.max(0.8, Math.min(1.5, root.reach / 90))
                readonly property vector4d box: Qt.vector4d(root.width, root.height, root.radius, Glyph.pitch(root.worn) * fine * (root.veil > 0 ? 1 : Glyph.size))
                readonly property vector4d frame: Qt.vector4d(part.x, part.y, part.width, part.height)
                readonly property vector4d hand: Qt.vector4d(Math.max(0, Glyph.hands.indexOf(root.worn)), root.paper ? 1 : 0, pictured ? 1 : 0, Math.max(8, root.reach))
                readonly property vector4d veil: Qt.vector4d(root.veil, root.origin.x, root.origin.y, root.colour)
                readonly property color a_: ColorUtils.glow(root.tint)
                readonly property color b_: ColorUtils.glow(root.warmth)
                readonly property vector4d inkA: Qt.vector4d(a_.r, a_.g, a_.b, root.ground)
                readonly property vector4d inkB: Qt.vector4d(b_.r, b_.g, b_.b, 1)
                readonly property vector4d inkC: Qt.vector4d(root.pale.r, root.pale.g, root.pale.b, 1)
                readonly property matrix4x4 wakeA: root._a
                readonly property matrix4x4 wakeB: root._b
                readonly property vector4d powerA: root._powerA
                readonly property vector4d powerB: root._powerB
                fragmentShader: Qt.resolvedUrl("GlyphField.frag.qsb")
            }
        }
    }
}
