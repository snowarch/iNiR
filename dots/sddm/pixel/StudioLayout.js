// Both SDDM and its rehearsal load the family's actual login surface.
// Missing overrides preserve the original anchors and theme settings.
function file(look, style) {
    if (look === "iris")
        return ({cover:"LoginCover.qml", frame:"LoginFrame.qml", lens:"LoginLens.qml"})[style] || "LoginLens.qml"
    if (look === "waffle") return "WaffleLogin.qml"
    if (look === "nihil") return "NihilLogin.qml"
    if (look === "ansi") return "AnsiLogin.qml"
    return "ClassicLogin.qml"
}
function read(config) {
    if (config.rehearsal === true) return config.draft || {}
    const data = {}
    const parts = String(config.studioLayout || "").split("|")
    if (parts.shift() !== "v:1") return data
    for (const part of parts) {
        const [key, value] = part.split(":")
        if (["accent","backgroundColor"].includes(key) && /^[a-fA-F0-9]{6}$/.test(value)) data[key] = "#" + value
        else if (/^[a-zA-Z]+$/.test(key) && /^\d{1,3}$/.test(value)) data[key] = Number(value)
    }
    return data
}
function position(value, total, size, fallback) {
    if (value === undefined) return fallback
    return Math.round(Math.max(0, total - size) * Math.max(0, Math.min(100, value)) / 100)
}
function picture(options, config, original) {
    if (options.picture === 1) return ""
    if (options.picture === 2 && config.studioPicture) return config.studioPicture
    if (options.picture === 0) return config.background || ""
    return original
}
function face(options, fallback) {
    return [fallback, "Inter", "serif", "monospace"][options.type || 0] || fallback
}
function size(options, base, max) {
    return Math.round(Math.min(max, base * Math.max(55, Math.min(160, options.size || 100)) / 100))
}
