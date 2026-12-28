.pragma library
// The settings of the shell itself that a family drawing its pages from a list has no row of its own for (NiHiL, ANSi).
// Each is written here once and drawn with the family's controls; Material, Waffle and iRiS write theirs in their pages.
//   lacks   the families that show the row from here; one that already has it is left out.
//   page    the page the group goes to, in a section of its title.
// A row is { key, label, type: "switch" | "choice" | "level" | "text", fallback, note, options, from, to, step, unit,
// fit, fitLabel, when, placeholder, source, keywords }: its key is the full path in the config.
function row(path, label, kind, fallback, more) {
    var made = { type: kind, base: true, key: path, label: label, note: "", fallback: fallback, options: [] }
    for (var name in (more || {})) made[name] = more[name]
    made.options = made.options.map(function (option) { return { value: option[0], label: option[1] } })
    return made
}
function many(list, unit) { return list.map(function (value) { return [value, value + " " + unit] }) }
var custom = "screenRecord.qualityPreset=custom"
var heard = "screenRecord.audioMode!=none & screenRecord.audioMode!=microphone"
var spoken = "screenRecord.audioMode!=none & screenRecord.audioMode!=system"
var copy = "screenRecord.discordCompress.enabled"
var indicators = "keyboardIndicators.showPopup"

var groups = [
    { id: "banners", page: "sound", title: "Notifications", rows: [
        row("notifications.timeoutNormal", "Banners stay", "level", 7000, { lacks: "nihil ansi", from: 1000, to: 30000, step: 500, unit: "s", keywords: ["timeout", "duration", "seconds", "duracion", "tiempo"] }),
        row("notifications.timeoutLow", "Quiet banners stay", "level", 5000, { lacks: "nihil ansi", from: 1000, to: 30000, step: 500, unit: "s", keywords: ["timeout", "duration", "low priority", "duracion"] }),
        row("reloadToasts.enable", "Show reload toasts", "switch", true, { lacks: "nihil ansi", keywords: ["toast", "reload", "recarga"] })
    ] },
    { id: "keyNotices", page: "input", title: "Keyboard", rows: [
        row(indicators, "Keyboard popups", "switch", true, { lacks: "nihil ansi", keywords: ["caps lock", "num lock", "layout", "mayusculas"] }),
        row("keyboardIndicators.popup.caps", "Caps Lock popup", "switch", true, { lacks: "nihil ansi", when: indicators }),
        row("keyboardIndicators.popup.num", "Num Lock popup", "switch", false, { lacks: "nihil ansi", when: indicators }),
        row("keyboardIndicators.popup.layout", "Layout popup", "switch", true, { lacks: "nihil ansi", when: indicators })
    ] },
    { id: "screenKeyboard", page: "input", title: "On-screen keyboard", rows: [
        row("osk.pinnedOnStartup", "Keep the on-screen keyboard open", "switch", false, { lacks: "nihil ansi", keywords: ["osk", "touch", "virtual keyboard", "teclado en pantalla"] })
    ] },
    { id: "battery", page: "power", title: "Battery", rows: [
        row("powerProfiles.restoreOnStart", "Keep the power profile after a restart", "switch", true, { lacks: "nihil ansi", keywords: ["performance", "power saver", "rendimiento", "ahorro"] })
    ] },
    { id: "performance", page: "power", title: "Performance", rows: [
        row("performance.reduceAnimations", "Reduce motion", "switch", false, { lacks: "nihil ansi", keywords: ["animations", "accessibility", "animaciones", "accesibilidad"] }),
        row("performance.compositorBlur", "Compositor blur", "switch", true, { lacks: "nihil ansi", keywords: ["gpu", "glass", "desenfoque"] }),
        row("performance.memoryWarningNotification", "Notify when a restart would free memory", "switch", false, { lacks: "nihil ansi", keywords: ["ram", "memoria"] }),
        row("screenTime.enable", "Screen time", "switch", false, { lacks: "nihil ansi", note: "Which apps you use and for how long. It stays on this computer.", keywords: ["usage", "tiempo de uso"] }),
        row("screenTime.retentionDays", "Keep screen time for", "choice", 30, { lacks: "nihil ansi", when: "screenTime.enable", options: many([7, 30, 90, 365], "d") })
    ] },
    { id: "colours", page: "wallpaper", title: "Colours", rows: [
        row("appearance.palette.type", "Palette type", "choice", "auto", { lacks: "nihil ansi", keywords: ["scheme", "variant", "palette", "paleta"], options: [["auto", "Auto"], ["scheme-content", "Content"], ["scheme-expressive", "Expressive"],
            ["scheme-fidelity", "Fidelity"], ["scheme-fruit-salad", "Fruit Salad"], ["scheme-monochrome", "Monochrome"], ["scheme-neutral", "Neutral"], ["scheme-rainbow", "Rainbow"], ["scheme-tonal-spot", "Tonal Spot"]] }),
        row("appearance.palette.swapAccents", "Swap accent colours", "switch", false, { lacks: "nihil ansi", keywords: ["swap", "accent", "acento"] }),
        row("appearance.softenColors", "Soften colors", "switch", true, { lacks: "nihil ansi", keywords: ["pastel", "saturation", "saturacion"] }),
        row("appearance.wallpaperTheming.autoDarkLightMode", "Light or dark from the wallpaper", "switch", false, { lacks: "nihil ansi", keywords: ["dark mode", "modo oscuro"] })
    ] },
    { id: "schedule", page: "wallpaper", title: "Theme schedule", rows: [
        row("appearance.themeSchedule.enabled", "On a schedule", "switch", false, { lacks: "nihil ansi", keywords: ["schedule", "dark mode", "automatic", "horario", "modo oscuro"] }),
        row("appearance.themeSchedule.dayStart", "Day starts", "text", "06:00", { lacks: "nihil ansi", when: "appearance.themeSchedule.enabled", placeholder: "06:00" }),
        row("appearance.themeSchedule.nightStart", "Night starts", "text", "18:00", { lacks: "nihil ansi", when: "appearance.themeSchedule.enabled", placeholder: "18:00" })
    ] },
    { id: "backdrop", page: "wallpaper", title: "Overview backdrop", rows: [
        row("background.backdrop.enable", "Wallpaper behind the overview", "switch", true, { lacks: "nihil", when: "#niri" }),
        row("background.backdrop.hideWallpaper", "Only the backdrop on the desktop", "switch", false, { lacks: "nihil", when: "background.backdrop.enable" }),
        row("background.backdrop.vignetteEnabled", "Backdrop vignette", "switch", false, { lacks: "nihil ansi", when: "background.backdrop.enable", keywords: ["vignette"] })
    ] },
    { id: "visualizers", page: "sound", title: "Visualizer", rows: [
        row("appearance.cava.colorSource", "Their colours", "choice", "theme", { lacks: "nihil ansi", options: [["theme", "Theme"], ["vibrant", "Vibrant"], ["cover", "Album cover"]], keywords: ["cava", "visualizer", "visualizador"] }),
        row("appearance.cava.sensitivity", "Sensitivity", "level", 100, { lacks: "nihil ansi", from: 10, to: 500, step: 10, unit: "share", keywords: ["cava", "visualizer"] }),
        row("appearance.cava.framerate", "Frame rate", "level", 60, { lacks: "nihil ansi", from: 30, to: 165, step: 5, unit: "fps", keywords: ["cava", "visualizer"] }),
        row("appearance.cava.stereo", "Stereo", "switch", true, { lacks: "nihil ansi", keywords: ["cava", "stereo"] }),
        row("media.filterDuplicatePlayers", "Hide repeated players", "switch", true, { lacks: "nihil ansi", note: "A browser and its extension announce the same song twice", keywords: ["mpris", "media", "music", "musica"] })
    ] },
    { id: "time", page: "system", title: "Language and time", rows: [
        row("time.dateFormat", "Date", "choice", "ddd, dd/MM", { lacks: "nihil ansi", source: "dates", options: [["ddd, dd/MM", ""], ["ddd, MM/dd", ""], ["ddd d MMM", ""], ["dddd, d MMMM", ""], ["dd/MM/yyyy", ""], ["MM/dd/yyyy", ""], ["yyyy-MM-dd", ""]], keywords: ["date format", "formato de fecha"] }),
        row("time.pomodoro.focus", "Focus timer", "choice", 1500, { lacks: "nihil ansi", options: [[900, "15 min"], [1200, "20 min"], [1500, "25 min"], [1800, "30 min"], [2700, "45 min"], [3000, "50 min"], [3600, "60 min"], [5400, "90 min"]], keywords: ["pomodoro", "timer"] }),
        row("time.pomodoro.breakTime", "Break", "choice", 300, { lacks: "nihil ansi", options: [[180, "3 min"], [300, "5 min"], [600, "10 min"], [900, "15 min"]], keywords: ["pomodoro", "rest", "descanso"] }),
        row("time.pomodoro.longBreak", "Long break", "choice", 900, { lacks: "nihil ansi", options: [[600, "10 min"], [900, "15 min"], [1200, "20 min"], [1800, "30 min"]], keywords: ["pomodoro", "rest", "descanso"] })
    ] },
    { id: "apps", page: "system", title: "Apps", rows: [
        row("apps.update", "Update command", "text", "", { lacks: "nihil", placeholder: "yay -Syu", note: "What updates the packages, in your terminal" })
    ] },
    { id: "connections", page: "sound", title: "Connections", rows: [
        row("osd.connections.enable", "Connection notices", "switch", true, { lacks: "nihil", note: "When something connects or disconnects.", keywords: ["bluetooth", "usb", "wifi"] }),
        row("osd.connections.network", "Network", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.internet", "Internet", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.bluetooth", "Bluetooth devices", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.usb", "USB devices", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.drives", "Drives and memory cards", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.displays", "Displays", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.audio", "Sound output", "switch", true, { lacks: "nihil", when: "osd.connections.enable" }),
        row("osd.connections.power", "Charger", "switch", true, { lacks: "nihil", when: "osd.connections.enable" })
    ] },
    { id: "search", page: "overview", title: "Search", rows: [
        row("search.engineBaseUrl", "Search the web with", "choice", "https://www.google.com/search?q=", { lacks: "nihil", options: [["https://www.google.com/search?q=", "Google"], ["https://duckduckgo.com/?q=", "DuckDuckGo"],
            ["https://search.brave.com/search?q=", "Brave"], ["https://www.bing.com/search?q=", "Bing"], ["https://www.startpage.com/do/search?q=", "Startpage"]], keywords: ["buscador", "search engine"] }),
        row("search.sloppy", "Forgive typos", "switch", false, { lacks: "nihil" })
    ] },
    { id: "prefixes", page: "overview", title: "Prefixes", rows: [
        row("search.prefix.math", "Calculator", "text", "=", { lacks: "nihil", short: true, placeholder: "=" }),
        row("search.prefix.webSearch", "Web", "text", "?", { lacks: "nihil", short: true, placeholder: "?" })
    ] },
    { id: "location", page: "system", title: "Weather", rows: [
        row("weather.manualLat", "Latitude", "text", "", { lacks: "nihil", when: "weather.enable", numeric: true, placeholder: "-34.6037" }),
        row("weather.manualLon", "Longitude", "text", "", { lacks: "nihil", when: "weather.enable", numeric: true, placeholder: "-58.3816" })
    ] },
    { id: "readings", page: "system", title: "System readings", rows: [
        row("resources.updateInterval", "Read every", "level", 3000, { lacks: "nihil", from: 500, to: 10000, step: 250, unit: "ms", keywords: ["cpu", "memory", "ram"] }),
        row("resources.monitorGpu", "Read the GPU", "switch", true, { lacks: "nihil" })
    ] },
    { id: "updates", page: "system", title: "Updates", rows: [
        row("shellUpdates.remindDays", "Say it again after", "level", 3, { lacks: "nihil", from: 0, to: 30, step: 1, unit: "days", fit: 0, fitLabel: "Only once", when: "shellUpdates.enabled" }),
        row("updates.checkInterval", "Look for packages every", "level", 120, { lacks: "nihil", from: 15, to: 720, step: 15, unit: "min" })
    ] },
    { id: "welcome", page: "system", title: "Welcome", rows: [
        row("bootGreeting.enable", "Welcome at startup", "switch", true, { lacks: "nihil", keywords: ["greeting", "boot", "bienvenida"] }),
        row("bootGreeting.showDate", "Date", "switch", true, { lacks: "nihil", when: "bootGreeting.enable" }),
        row("bootGreeting.showWeather", "Weather", "switch", true, { lacks: "nihil", when: "bootGreeting.enable" })
    ] }
]

// Screenshots, the text in them and recordings of the screen: a page of its own in NiHiL and ANSi.
var captures = {
    id: "captures", summary: "Screenshots, text in pictures and screen recording", title: "Captures",
    sections: [
        { title: "Screenshots", rows: [
            row("regionSelector.saveToDisk", "Save screenshots as files", "switch", true, { note: "Off, a shot only goes to the clipboard.", keywords: ["screenshot", "clipboard", "portapapeles", "captura"] }),
            row("regionSelector.savePath", "Save screenshots to", "text", "", { when: "regionSelector.saveToDisk", placeholder: "~/Pictures/Screenshots", keywords: ["screenshot", "folder", "captura"] }),
            row("regionSelector.screenshotNameFormat", "File name", "text", "ss-%Y%m%d-%H%M%S", { when: "regionSelector.saveToDisk", placeholder: "ss-%Y%m%d-%H%M%S", note: "Date codes such as %Y, %m and %H fill in when it is saved." }),
            row("regionSelector.rememberSnipChoice", "Remember the last mode", "switch", true),
            row("regionSelector.targetRegions.windows", "Snap to windows", "switch", true),
            row("regionSelector.targetRegions.content", "Snap to content", "switch", true, { note: "Images and blocks of text inside a window." }),
            row("regionSelector.targetRegions.layers", "Snap to panels", "switch", false),
            row("regionSelector.rect.showAimLines", "Crosshair", "switch", true),
            row("regionSelector.annotation.useSatty", "Annotate in Satty", "switch", false, { note: "Edit opens Satty instead of the built-in editor." }),
            row("search.imageSearch.useCircleSelection", "Circle to search", "switch", false, { note: "Circle anything to search it with Google Lens.", keywords: ["lens", "google"] }),
            row("regionSelector.circle.strokeWidth", "Circle stroke", "level", 6, { from: 1, to: 20, step: 1, unit: "px", when: "search.imageSearch.useCircleSelection" }),
            row("regionSelector.circle.padding", "Circle padding", "level", 10, { from: 0, to: 100, step: 5, unit: "px", when: "search.imageSearch.useCircleSelection" })
        ] },
        { title: "Read text", rows: [
            row("regionSelector.ocrLanguage", "Read text in", "choice", "auto", { keywords: ["ocr", "tesseract", "texto"], options: [["auto", "Auto"], ["eng", "English"], ["spa", "Spanish"], ["rus", "Russian"],
                ["jpn", "Japanese"], ["jpn_vert", "Japanese, vertical"], ["chi_sim", "Chinese"], ["chi_tra", "Chinese, traditional"], ["eng+spa", "English + Spanish"], ["jpn+eng", "Japanese + English"]] }),
            row("regionSelector.japaneseLookup.enabled", "Look up Japanese", "switch", true, { note: "Readings and meanings for captured Japanese." }),
            row("regionSelector.japaneseLookup.anki.enabled", "Send words to Anki", "switch", false, { note: "Adds the word you pick as a card through AnkiConnect.", when: "regionSelector.japaneseLookup.enabled" }),
            row("regionSelector.japaneseLookup.anki.deck", "Deck", "text", "Default", { placeholder: "Default", when: "regionSelector.japaneseLookup.enabled & regionSelector.japaneseLookup.anki.enabled" })
        ] },
        { title: "Recording", rows: [
            row("screenRecord.audioMode", "Sound", "choice", "system", { options: [["none", "None"], ["system", "System"], ["microphone", "Microphone"], ["both", "Both"]], keywords: ["record", "grabar", "audio"] }),
            row("screenRecord.systemAudioSource", "System sound from", "choice", "", { source: "soundOutputs", when: heard }),
            row("screenRecord.microphoneSource", "Microphone", "choice", "", { source: "microphones", when: spoken }),
            row("screenRecord.savePath", "Save to", "text", "", { placeholder: "~/Videos" }),
            row("screenRecord.recordingNameFormat", "File name", "text", "recording_%Y-%m-%d_%H.%M.%S", { placeholder: "recording_%Y-%m-%d_%H.%M.%S" }),
            row("screenRecord.showNotifications", "Tell me when it is saved", "switch", true),
            row("screenRecord.recordingOsd.autoHide", "Hide the controls while it records", "switch", false, { note: "They come back under the pointer" })
        ] },
        { title: "Quality", rows: [
            row("screenRecord.qualityPreset", "Quality", "choice", "balanced", { options: [["compact", "Compact"], ["balanced", "Balanced"], ["quality", "High"], ["master", "Master"], ["custom", "Custom"]],
                note: "Small files, a balance, sharper, or near lossless and large.", keywords: ["bitrate", "fps", "calidad"] }),
            row("screenRecord.fps", "Frame rate", "choice", 60, { when: custom, options: many([24, 30, 45, 60, 90, 120, 144], "FPS") }),
            row("screenRecord.videoCodec", "Video codec", "choice", "auto", { when: custom, source: "videoCodecs" }),
            row("screenRecord.bitrateMode", "Bitrate mode", "choice", "qp", { when: custom, options: [["qp", "Constant quality"], ["cbr", "Constant bitrate"]] }),
            row("screenRecord.videoQuality", "Quality", "choice", "high", { when: custom + " & screenRecord.bitrateMode!=cbr", options: [["medium", "Compact"], ["high", "Balanced"], ["very_high", "High"], ["ultra", "Master"]] }),
            row("screenRecord.videoBitrateKbps", "Video bitrate", "choice", 12000, { when: custom + " & screenRecord.bitrateMode=cbr", options: many([4000, 6000, 8000, 10000, 12000, 16000, 20000, 28000], "kbps") }),
            row("screenRecord.frameRateMode", "Frame rate mode", "choice", "vfr", { when: custom, options: [["vfr", "Variable frame rate"], ["cfr", "Constant frame rate"]] }),
            row("screenRecord.pixelFormat", "Pixel format", "choice", "yuv420p", { when: custom, options: [["yuv420p", "yuv420p"], ["yuv444p", "yuv444p"]] }),
            row("screenRecord.audioCodec", "Audio codec", "choice", "aac", { when: custom, options: [["aac", "AAC"], ["opus", "Opus"]] }),
            row("screenRecord.audioBitrateKbps", "Audio bitrate", "choice", 192, { when: custom, options: many([96, 128, 160, 192, 256, 320], "kbps") }),
            row("screenRecord.accelerationMode", "Acceleration", "choice", "auto", { options: [["auto", "Auto"], ["gpu", "Prefer GPU"], ["software", "Software only"]] }),
            row("screenRecord.enableFallback", "Retry in software", "switch", true, { note: "Allow H.264 software encoding when GPU encoding is unavailable." })
        ] },
        { title: "A copy for Discord", rows: [
            row(copy, "A copy for Discord", "switch", false, { note: "A smaller copy that fits Discord's limit." }),
            row("screenRecord.discordCompress.targetSizeMb", "Keep it under", "choice", 10, { when: copy, options: many([8, 10, 25, 50], "MB") }),
            row("screenRecord.discordCompress.onlyIfNeeded", "Only when it is too big", "switch", true, { when: copy }),
            row("screenRecord.discordCompress.maxDimension", "Largest side", "choice", 1280, { when: copy, options: many([540, 720, 960, 1280, 1440, 1920], "px") }),
            row("screenRecord.discordCompress.audioBitrateKbps", "Copy sound", "choice", 96, { when: copy, options: many([96, 128, 160, 192, 256, 320], "kbps") }),
            row("screenRecord.discordCompress.preset", "Copy encoding", "choice", "slow", { when: copy, note: "Slower makes a better copy at the same size.", options: [["veryfast", "Fast"], ["medium", "Balanced"], ["slow", "Slow"], ["veryslow", "Slowest"]] })
        ] }
    ]
}

function rowsOf(group, family) { return group.rows.filter(function (entry) { return (" " + (entry.lacks || "") + " ").indexOf(" " + family + " ") >= 0 }) }
// The pages of a family with what it lacks put in place: in the section of the same name, or in one of its own.
function into(family, pages) {
    groups.forEach(function (group) {
        var page = pages.find(function (item) { return item.id === group.page })
        var add = rowsOf(group, family)
        if (!page || !page.sections || add.length === 0) return
        var section = page.sections.find(function (item) { return item.title === group.title && !item.module })
        if (section) section.rows = section.rows.concat(add)
        else page.sections.push({ title: group.title, rows: add })
    })
    return pages
}
