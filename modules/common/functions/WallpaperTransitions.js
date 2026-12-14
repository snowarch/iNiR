.pragma library

// Editorial timings are authored against a linear timeline. All other
// styles keep their configured easing; automatic timing is per style.
const studio = { photoCutout: 3400, cropRelay: 3000, softWarp: 1800,
    filmGate: 2240, silkFold: 2050, glassTide: 1850, orbitPrint: 2300 };
const timings = { none: 0, simple: 1000, fade: 1400, crossfade: 1400,
    fadeThrough: 1600, blurFade: 1800, zoom: 1800, slide: 1600, push: 1600,
    left: 1600, right: 1600, top: 1600, bottom: 1600, wipe: 1600, wave: 1900,
    grow: 1800, center: 1800, outer: 1800, any: 1800, random: 1800,
    circlePit: 2200, circleSelect: 1800, magic: 2200, Doom: 1900, Peel: 2100,
    transition: 1400, pixelate: 1600, stripes: 1700, crt: 1500, dissolve: 1800,
    glitch: 1500, ripple: 1900, shatter: 2100, inirMelt: 2300, inirVeil: 1800,
    inirFracture: 2300, inirInk: 2400, inirPrism: 2200 };
const shaders = ["circlePit", "circleSelect", "magic", "Doom", "Peel", "transition",
    "pixelate", "stripes", "crt", "dissolve", "glitch", "ripple", "shatter",
    "inirMelt", "inirVeil", "inirFracture", "inirInk", "inirPrism"].concat(Object.keys(studio));
const retired = { slatTurn: "cropRelay", sunlitArcade: "softWarp", paperHeart: "photoCutout",
    editorialFolio: "cropRelay", editorialAperture: "softWarp", editorialDiptych: "photoCutout" };
function canonical(type) { return retired[type] ?? type; }
function isStudio(type) { return Object.prototype.hasOwnProperty.call(studio, canonical(type)); }
function isShader(type) { return shaders.includes(canonical(type)) || type === "shaderRandom"; }
function resolve(type) {
    type = canonical(type);
    return type === "shaderRandom" ? shaders[Math.floor(Math.random() * shaders.length)]
        : shaders.includes(type) ? type : "";
}
function duration(type, configured) {
    type = canonical(type);
    if (type === "none") return 0;
    if (Number(configured) > 0) return Math.round(Number(configured));
    if (type === "shaderRandom") return Math.max(...Object.values(studio), ...Object.values(timings));
    return studio[type] ?? timings[type] ?? 1600;
}
