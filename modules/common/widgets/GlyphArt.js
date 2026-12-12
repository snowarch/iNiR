.pragma library
.import "../glyph/GlyphArt.js" as G

// The glyph module moved to qs.modules.common.glyph. Published widgets and families still read this path.
var OPTIONS = G.OPTIONS, GROUPS = G.GROUPS, LOOKS = G.LOOKS, DEMOS = G.DEMOS, INKS = G.INKS, PALETTES = G.PALETTES, WALLPAPER = G.WALLPAPER
function cellGeometry(w, h, requested, scale) { return G.cellGeometry(w, h, requested, scale) }
function charset(name, counts) { return G.charset(name, counts) }
function inks(name, theme, own) { return G.inks(name, theme, own) }
function wallpaperPalette(options, samples) { return G.wallpaperPalette(options, samples) }
function representativeAccent(samples, transformed) { return G.representativeAccent(samples, transformed) }
function wallpaperFallback(spec) { return G.wallpaperFallback(spec) }
function option(key) { return G.option(key) }
function shown(spec, read) { return G.shown(spec, read) }
function lookNames() { return G.lookNames() }
function lookValues(name) { return G.lookValues(name) }
function settings(read) { return G.settings(read) }
function lookSettings(name) { return G.lookSettings(name) }
function demo(name) { return G.demo(name) }
function defaults(prefix) { return G.defaults(prefix) }
function changed(read) { return G.changed(read) }
function lookWrites(prefix, name) { return G.lookWrites(prefix, name) }
function subjects() { return G.subjects() }
