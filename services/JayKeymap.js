.pragma library

// Jay's `keymap`: RMLVO names, or an XKB text whose symbols line names the layouts ("pc+us+ru(phonetic):2+inet(evdev)").
function read(keymap, env) {
    if (typeof keymap === "string") {
        const symbols = (keymap.match(/xkb_symbols[^{]*\{[^}]*?include\s+"([^"]+)"/) || [])[1] || ""
        const layouts = symbols.split("+").filter(part => !/^(pc|inet|level\d|group|capslock|ctrl|altwin|compose|terminate|shift|keypad|kpdl|eurosign|nbsp|lv\d)\b/.test(part))
            .map(part => part.match(/^([\w-]+)(?:\(([\w-]+)\))?/)).filter(Boolean).map(m => ({ layout: m[1], variant: m[2] || "" }))
        return { layouts: layouts, options: "" }
    }
    const names = (keymap && keymap.rmlvo) || {}
    const variants = String(names.variants !== undefined ? names.variants : env("XKB_DEFAULT_VARIANTS")).split(",")
    return {
        layouts: String(names.layout || env("XKB_DEFAULT_LAYOUT") || "us").split(",").map(l => l.trim()).filter(Boolean)
            .map((layout, i) => ({ layout: layout, variant: (variants[i] || "").trim() })),
        options: String(names.options !== undefined ? names.options : env("XKB_DEFAULT_OPTIONS"))
    }
}

// base.lst: "  us              English (US)" under `! layout`, "  dvorak          us: English (Dvorak)" under `! variant`.
function names(text) {
    const found = {}
    let section = ""
    for (const line of text.split("\n")) {
        if (line.startsWith("!")) { section = line.slice(1).trim(); continue }
        const m = line.match(/^\s+(\S+)\s+(.+)$/)
        if (!m) continue
        if (section === "layout") found[m[1]] = m[2]
        else if (section === "variant") {
            const v = m[2].match(/^(\S+):\s*(.+)$/)
            if (v) found[v[1] + "(" + m[1] + ")"] = v[2]
        }
    }
    return found
}
