.pragma library
// How people look for a setting: "letra más grande", "transparencia", "wifi". Accents and case do not count, a word also
// finds the ones Settings uses for the same thing, a slip of one letter is forgiven, and what is called by the words
// comes before what only mentions them.
var alike = [
    "wallpaper background picture image fondo imagen", "color colour palette accent tint hue colores colours paleta acento tono theme tema scheme",
    "dark night black oscuro noche scheme", "light day white claro dia scheme", "transparency transparent opacity glass blur translucent transparencia transparente opacidad vidrio cristal desenfoque borroso",
    "animation animations motion movement effects animacion animaciones movimiento efectos efecto", "font typeface typography letters text letra letras fuente tipografia texto",
    "size scale width height tamano escala ancho alto altura", "speed duration velocidad duracion", "sound audio volume speaker sonido volumen parlante altavoz", "microphone mic microfono",
    "notification notifications banner banners alert toast notificacion notificaciones avisos aviso alerta", "disturb silent quiet silence dnd molestar silencio silenciar",
    "keyboard layout teclado distribucion", "shortcut shortcuts keybind keybinds keys hotkey atajo atajos teclas tecla", "mouse pointer cursor touchpad raton puntero", "screen display monitor output pantalla pantallas resolution resolucion",
    "brightness brillo", "clock time hour reloj hora", "date calendar fecha calendario", "weather forecast clima pronostico tiempo", "battery power energy bateria energia", "sleep suspend idle suspender dormir inactividad",
    "lock lockscreen bloqueo bloquear", "login sddm password contrasena sesion", "bar panel taskbar barra", "launcher search apps menu lanzador aplicaciones buscador buscar busqueda", "widget widgets desktop escritorio",
    "window windows ventana ventanas", "workspace workspaces espacios escritorios", "border borders frame outline edge line lines borde bordes marco linea lineas contorno contornos", "corner corners rounded radius round esquinas esquina redondeado redondo",
    "gap gaps spacing padding margin espacio separacion margen", "shadow shadows sombra sombras", "screenshot screenshots capture snip captura capturas", "record recording video videos grabar grabacion", "language idioma lenguaje",
    "update updates version upgrade actualizar actualizacion actualizaciones", "startup autostart boot arranque inicio", "music media player song visualizer cava musica cancion reproductor", "performance gpu cpu memory rendimiento memoria",
    "icon icons icono iconos", "clipboard portapapeles", "tray bandeja", "hide hidden autohide ocultar esconder oculta", "family families familia familias", "network wifi wireless internet ethernet red", "bluetooth bt",
    "calculator math sums calculadora cuentas", "terminal console consola", "game games gaming fullscreen juego juegos", "accessibility contrast accesibilidad contraste", "avatar photo picture foto usuario", "reset restore default restablecer restaurar",
    "position place edge side posicion lugar lado borde", "lens magnifier lupa lente", "cell cells characters celda celdas caracteres", "dock", "drawing ascii glyph dibujo dibujos"
].map(function (line) { return line.split(" ") })
var filler = "a an the to of my in for and or make set turn get change put how i want is it be do can with when use enable disable de la el los las un una y o que mi mis para con en del al se como poner cambiar quiero hacer activar desactivar usar sacar quitar mas menos more less".split(" ")

function fold(text) { return String(text || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
function tokens(text) { return fold(text).split(/[\s\u0000-\u002F\u003A-\u0040\u005B-\u0060\u007B-\u007F\u2000-\u206F\u3000-\u303F]+/).filter(function (part) { return part.length > 0 }) }
// One letter more, fewer, other or swapped.
function slip(a, b) {
    if (Math.abs(a.length - b.length) > 1) return false
    var i = 0
    while (i < a.length && i < b.length && a[i] === b[i]) i++
    if (a.length === b.length) return a.slice(i + 1) === b.slice(i + 1) || a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2)
    return a.length > b.length ? a.slice(i + 1) === b.slice(i) : a.slice(i) === b.slice(i + 1)
}
// What finds an option, weighed: its name, the words kept for it, where it is, and what is said of it.
function entry(name, keys, place, note) {
    return [[tokens(name), 4], [tokens(keys), 3], [tokens(place), 1.8], [tokens(note), 1]]
}
function asked(query) {
    var all = tokens(query)
    var kept = all.filter(function (word) { return filler.indexOf(word) < 0 })
    return (kept.length > 0 ? kept : all).map(function (word) {
        var also = []
        var one = word.replace(/(e?s)$/, ""), few = word.replace(/s$/, "")
        alike.forEach(function (group) { if ([word, few, one, word + "s"].some(function (form) { return group.indexOf(form) >= 0 })) also = also.concat(group) })
        return { word: word, also: also.filter(function (other) { return other !== word }) }
    })
}
function reads(word, token, strict, exact) {
    if (token === word) return 1
    var far = /[^\x00-\x7F]/.test(word)
    if ((word.length > 1 || far) && token.indexOf(word) === 0) return strict && token.length > word.length + 2 ? 0 : 0.8
    if (strict) return 0
    if ((word.length > 3 || far) && token.indexOf(word) > 0) return 0.5
    return !exact && word.length > 3 && slip(word, token.slice(0, Math.max(word.length, Math.min(token.length, word.length + 1)))) ? 0.45 : 0
}
function weigh(term, fields) {
    var best = 0
    for (var f = 0; f < fields.length; f++) for (var t = 0; t < fields[f][0].length; t++) {
        var token = fields[f][0][t]
        best = Math.max(best, fields[f][1] * reads(term.word, token, false, term.known))
        for (var a = 0; a < term.also.length && best < fields[f][1] * 0.75; a++) best = Math.max(best, fields[f][1] * 0.75 * reads(term.also[a], token, true))
    }
    return best
}
// The entries ({ find: entry(…) }) a query finds, best first. When none has every word, the ones with most of them.
function among(entries, query) {
    var terms = asked(query)
    if (terms.length === 0) return []
    // A word that is written somewhere as it was typed is no slip of another.
    terms.forEach(function (term) {
        term.known = entries.some(function (item) { return item.find.some(function (field) { return field[0].some(function (token) { return token.indexOf(term.word) === 0 }) }) })
    })
    var some = [], most = 0
    entries.forEach(function (item, at) {
        var sum = 0, met = 0
        terms.forEach(function (term) { var weight = weigh(term, item.find); if (weight > 0) { met++; sum += weight } })
        if (met === 0) return
        most = Math.max(most, met)
        var name = item.find[0][0]
        some.push({ item: item, met: met, at: at, sum: sum + 1.5 * Math.min(1, terms.length / Math.max(1, name.length)) })
    })
    if (most < terms.length && most < 2 && terms.length > 2) return []
    return some.filter(function (hit) { return hit.met === most }).sort(function (a, b) { return b.sum - a.sum || a.at - b.at }).map(function (hit) { return hit.item })
}
// The first condition of a row's `when` that is not met, as what meets it: { path, value }. Without a value it is met by
// more than one; "" is a condition of the computer itself, which no option meets.
function unmet(when, holds) {
    var failed = String(when || "").split(" & ").find(function (condition) { return condition.length > 0 && !holds(condition) })
    if (!failed) return null
    if (failed.charAt(0) === "#") return ""
    var away = failed.indexOf("!="), at = failed.indexOf("=")
    if (away > 0) return { path: failed.slice(0, away) }
    if (failed.charAt(0) === "!") return { path: failed.slice(1), value: false }
    return at > 0 ? { path: failed.slice(0, at), value: failed.slice(at + 1) } : { path: failed, value: true }
}
