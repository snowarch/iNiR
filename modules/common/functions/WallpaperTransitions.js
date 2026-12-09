.pragma library

const studio = { photoCutout: 3400, cropRelay: 3000, slatTurn: 3400, sunlitArcade: 3100, paperHeart: 3900, softWarp: 1200 };
const shaders = ["circlePit", "circleSelect", "magic", "Doom", "Peel", "transition",
    "pixelate", "stripes", "crt", "dissolve", "glitch", "ripple", "shatter",
    "inirMelt", "inirVeil", "inirFracture", "inirInk", "inirPrism"].concat(Object.keys(studio));

function isStudio(type) { return Object.prototype.hasOwnProperty.call(studio, type); }
function isShader(type) { return shaders.includes(type) || type === "shaderRandom"; }
function resolve(type) {
    return type === "shaderRandom" ? shaders[Math.floor(Math.random() * shaders.length)]
        : shaders.includes(type) ? type : "";
}
function duration(type, configured) {
    if (type === "none") return 0;
    if (Number(configured) > 0) return Math.round(Number(configured));
    if (type === "shaderRandom") return Math.max(...Object.values(studio));
    return studio[type] ?? 800;
}
