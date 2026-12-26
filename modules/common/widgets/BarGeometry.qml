pragma Singleton

import QtQuick

// Place five runs on either axis. Centre the middle run unless a longer side needs room.
QtObject {
    function arrange(length: real, sizes: var, springs: var, gap: real): var {
        const room = Math.max(0, Math.floor(length))
        const widths = sizes.map(size => Math.max(0, Math.ceil(size)))
        const present = widths.map((size, i) => size > 0 || springs[i] > 0)
        const space = Math.min(Math.floor(room / 8), Math.ceil(gap))
        const margin = (a, b) => present[a] && present[b] ? space : 0
        const leftGap = margin(0, 1)
        const rightGap = margin(3, 4)
        const before = present[0] || present[1] ? space : 0
        const after = present[3] || present[4] ? space : 0
        const outer = widths[0] + widths[1] + widths[3] + widths[4]
        const free = Math.max(0, room - leftGap - rightGap - before - after)
        widths[2] = Math.min(widths[2], free)
        if (outer > free - widths[2]) {
            const ratio = (free - widths[2]) / outer
            for (const i of [0, 1, 3, 4]) widths[i] = Math.floor(widths[i] * ratio)
        }
        const first = widths[0] + widths[1] + leftGap + before
        const last = widths[3] + widths[4] + rightGap + after
        const spare = Math.max(0, room - first - last - widths[2])
        if (springs[2]) widths[2] += Math.floor(spare / 3)
        const mid = Math.max(first, Math.min(room - last - widths[2], Math.round((room - widths[2]) / 2)))
        const extra = [0, 0, Math.max(0, widths[2] - Math.ceil(sizes[2])), 0, 0]
        function stretch(a, b, slack) {
            const count = springs[a] + springs[b]
            if (!count) return
            extra[a] = Math.floor(slack * springs[a] / count)
            extra[b] = slack - extra[a]
            widths[a] += extra[a]
            widths[b] += extra[b]
        }
        stretch(0, 1, mid - first)
        stretch(3, 4, room - mid - widths[2] - last)
        const pos = [0, widths[0] + leftGap, mid, mid + widths[2] + after, room - widths[4]]
        pos[1] += Math.floor((mid - before - pos[1] - widths[1]) / 2)
        pos[3] += Math.floor((pos[4] - rightGap - pos[3] - widths[3]) / 2)
        return widths.map((size, i) => ({ pos: pos[i], size, extra: extra[i] }))
    }
}
