.pragma library

function usable(bytes) {
    return bytes.length >= 128 && bytes[0] === 0 && bytes[7] === 0 && [1, 2, 3, 4, 5, 6].every(at => bytes[at] === 0xff)
}

function vendorOf(bytes, at) {
    return bytes[at + 1] | (bytes[at + 2] << 8) | (bytes[at + 3] << 16)
}

function readForum(said, bytes, at, length) {
    if (length < 10) return
    const min = bytes[at + 9] & 0x3f
    const max = ((bytes[at + 9] & 0xc0) << 2) | bytes[at + 10]
    if (min > 0) said.hdmi = { name: "HDMI VRR", min: min, max: max }
}

function readVendor(said, bytes, at, length) {
    const vendor = vendorOf(bytes, at)
    if (vendor === 0x00001a && length >= 8) {
        const version = bytes[at + 4]
        if (version < 1 || (bytes[at + 5] & 1) === 0) return
        let max = bytes[at + 7]
        if (version === 3 && length >= 15) {
            max = bytes[at + 14] | ((bytes[at + 15] & 3) << 8)
            if (length >= 21) max |= (bytes[at + 21] & 3) << 10
        }
        said.freesync = { name: "FreeSync", min: bytes[at + 6], max: max }
    } else if (vendor === 0xc45dd8) readForum(said, bytes, at, length)
    else if (vendor === 0x000c03 && length >= 6) {
        const deep = bytes[at + 6]
        said.deep = Math.max(said.deep, deep & 0x40 ? 16 : deep & 0x20 ? 12 : deep & 0x10 ? 10 : 8)
    }
}

function readExtended(said, bytes, at, length) {
    if (bytes[at + 1] === 0x79) readForum(said, bytes, at, length)
    if (bytes[at + 1] !== 0x06 || length < 2) return
    said.pq = (bytes[at + 2] & 4) !== 0
    said.hlg = (bytes[at + 2] & 8) !== 0
    if (length >= 4 && bytes[at + 4] > 0) said.peak = Math.round(50 * Math.pow(2, bytes[at + 4] / 32))
}

function readCta(said, bytes, base) {
    const end = Math.min(bytes[base + 2], 127)
    for (let at = base + 4; at < base + end;) {
        const tag = bytes[at] >> 5, length = bytes[at] & 0x1f
        if (at + length >= base + 127) return
        if (tag === 3 && length >= 3) readVendor(said, bytes, at, length)
        else if (tag === 7 && length >= 1) readExtended(said, bytes, at, length)
        at += length + 1
    }
}

function rangeOf(bytes) {
    for (const at of [54, 72, 90, 108]) {
        if (bytes[at] !== 0 || bytes[at + 1] !== 0 || bytes[at + 3] !== 0xfd) continue
        const more = bytes[at + 4]
        const min = bytes[at + 5] + ((more & 3) === 3 ? 255 : 0)
        const max = bytes[at + 6] + ((more & 2) !== 0 ? 255 : 0)
        return max > min ? { name: "", min: min, max: max } : null
    }
    return null
}

function parse(buffer) {
    const bytes = new Uint8Array(buffer ?? new ArrayBuffer(0))
    if (!usable(bytes)) return null
    const said = { freesync: null, hdmi: null, pq: false, hlg: false, peak: 0, deep: 8 }
    for (let base = 128; base + 128 <= bytes.length; base += 128)
        if (bytes[base] === 0x02 && bytes[base + 1] >= 3 && bytes[base + 2] >= 4) readCta(said, bytes, base)
    const coded = bytes[18] === 1 && bytes[19] >= 4 && (bytes[20] & 0x80) !== 0 ? (bytes[20] >> 4) & 7 : 0
    const range = rangeOf(bytes)
    const vrr = said.freesync ?? said.hdmi
    if (vrr && vrr.max === 0) vrr.max = range?.max ?? 0
    return { vrr: vrr, range: range, hdr: said.pq, hlg: said.hlg, peak: said.peak, depth: Math.max(said.deep, coded > 0 ? 4 + 2 * coded : 0) }
}
