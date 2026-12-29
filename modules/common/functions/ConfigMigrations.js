.pragma library

// Where keys of config.json live, by owner (his 10-31): the shell's sections hold behaviour every family shares, each
// family's subtree holds only what that family draws. People's files move here at load, before Config reads them,
// whatever path they arrived by (update, fresh install, git pull). A move whose source is gone is skipped; a target
// that already exists keeps its values and takes only what it lacks, so this runs safely on every start.

// [from, to]: one owner.
const moves = [
    ["bar.weather", "weather"],
    ["waffles.widgetsPanel.weatherHideLocation", "weather.hideLocation"],
    ["sidebar.translator", "translator"],
    ["sidebar.booru", "booru"],
    ["sidebar.wallhaven", "wallhaven"],
    ["sidebar.news", "news"],
    ["sidebar.animeSchedule", "animeSchedule"],
    ["sidebar.ytmusic", "ytmusic"],
    ["sidebar.screenTime", "screenTime"],
    ["dock.pinnedApps", "apps.pinned"],
    ["dock.ignoredAppRegexes", "apps.ignoredRegexes"],
    ["appearance.globalStyle", "material.style.globalStyle"],
    ["appearance.island", "material.style.island"],
    ["appearance.regalia", "material.style.regalia"],
    ["appearance.aurora", "material.style.aurora"],
    ["appearance.angelSubStyle", "material.style.angelSubStyle"],
    ["appearance.editorial", "material.style.editorial"],
    ["appearance.zzz", "material.style.zzz"],
    ["appearance.angel", "material.style.angel"],
    ["appearance.globalStyleCornerStyles", "material.style.globalStyleCornerStyles"],
    ["appearance.transparency", "material.style.transparency"],
    ["appearance.iiMotionProfile", "material.style.iiMotionProfile"],
    ["appearance.desaturation", "material.style.desaturation"],
    ["appearance.extraBackgroundTint", "material.style.extraBackgroundTint"],
    ["appearance.animationSpeed", "material.style.animationSpeed"],
    ["appearance.animationCurve", "material.style.animationCurve"],
    ["bar", "material.bar"],
    ["sidebar", "material.sidebar"],
    ["dock", "material.dock"],
    ["controlPanel", "material.controlPanel"],
    ["dashboard", "material.dashboard"],
    ["settingsUi", "material.settingsUi"],
    // behaviour that stayed inside Material's sections after the first split (10-31)
    ["material.bar.resources.tempCautionThreshold", "resources.tempCautionThreshold"],
    ["material.bar.resources.tempWarningThreshold", "resources.tempWarningThreshold"],
    ["material.bar.resources.memoryWarningThreshold", "resources.memoryWarningThreshold"],
    ["material.bar.resources.swapWarningThreshold", "resources.swapWarningThreshold"],
    ["material.bar.resources.cpuWarningThreshold", "resources.cpuWarningThreshold"],
    ["material.bar.resources.gpuWarningThreshold", "resources.gpuWarningThreshold"],
    ["material.bar.workspaces.invertScroll", "interactions.scrolling.invertWorkspaces"],
    ["material.sidebar.cornerOpen", "cornerOpen"],
    // Intensity moves every colour, not the widgets' alone, so it lives with the accent.
    ["iris.widgets.vibrance", "iris.appearance.intensity"],
    ["iris.wallpaper.pinned", "wallpaperSelector.pinnedFolders"],
];

// [from, [to...]]: a look two families shared becomes one value each, both starting from the shared one.
const copies = [
    ["lock.blur", ["material.lock.blur", "waffles.lock.blur"]],
    ["lock.centerClock", ["material.lock.centerClock", "waffles.lock.centerClock"]],
    ["lock.showLockedText", ["material.lock.showLockedText", "waffles.lock.showLockedText"]],
    ["lock.materialShapeChars", ["material.lock.materialShapeChars"]],
    ["lock.dim", ["material.lock.dim", "waffles.lock.dim"]],
    ["lock.clock", ["material.lock.clock", "waffles.lock.clock"]],
    ["lock.notifications", ["material.lock.notifications", "waffles.lock.notifications"]],
    ["lock.status", ["material.lock.status", "waffles.lock.status"]],
    ["lock.widgets", ["material.lock.widgets", "waffles.lock.widgets"]],
    ["notifications.position", ["material.notifications.position", "waffles.notifications.position"]],
    ["notifications.edgeMargin", ["material.notifications.edgeMargin", "waffles.notifications.edgeMargin"]],
    ["notifications.scaleOnHover", ["material.notifications.scaleOnHover", "waffles.notifications.scaleOnHover"]]
];

// [path, file]: data that leaves config.json for a file of its own in the state folder's user/ (Config writes it there
// first, under the path's last key, and drops it from config.json only once it is written). What grows with use or
// changes while music plays is no setting: a long YT Music queue made config.json pass 300 KB, rewritten every few
// seconds. No file: dropped (nothing read it).
const departures = [
    ["ytmusic.queue", "ytmusic.json"],
    ["ytmusic.playlists", "ytmusic.json"],
    ["ytmusic.liked", "ytmusic.json"],
    ["ytmusic.lastLikedSync", "ytmusic.json"],
    ["ytmusic.recentSearches", "ytmusic.json"],
    ["ytmusic.profile", "ytmusic.json"],
    ["ytmusic.resume", "ytmusic.json"],
    ["ytmusic.cache", ""],
    ["ytmusic.resolvedBrowserArg", ""],
    ["iris.bar.rise", ""],
    ["notifications.timeout", ""]
];
function departing(obj) {
    const out = [];
    for (const [path, file] of departures) {
        const value = _get(obj, path);
        if (value !== undefined) out.push({ path, file, key: path.split(".").pop(), value });
    }
    return out;
}
function drop(obj, path) {
    _remove(obj, path);
}

function _isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function _same(a, b) {
    if (Array.isArray(a) || Array.isArray(b))
        return Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((item, i) => _same(item, b[i]));
    if (_isObject(a) || _isObject(b))
        return _isObject(a) && _isObject(b) && Object.keys(a).length === Object.keys(b).length
            && Object.keys(a).every(key => _same(a[key], b[key]));
    return a === b;
}

function _get(obj, path) {
    let node = obj;
    for (const key of path.split(".")) {
        if (!_isObject(node) || !(key in node)) return undefined;
        node = node[key];
    }
    return node;
}

function _set(obj, path, value) {
    const keys = path.split(".");
    let node = obj;
    for (const key of keys.slice(0, -1)) {
        if (!_isObject(node[key])) node[key] = {};
        node = node[key];
    }
    node[keys[keys.length - 1]] = value;
}

// Fills into from source where into has no value; into wins.
function _merge(into, from) {
    for (const key of Object.keys(from)) {
        if (!(key in into)) into[key] = from[key];
        else if (_isObject(into[key]) && _isObject(from[key])) _merge(into[key], from[key]);
    }
}

function _place(obj, path, value) {
    const existing = _get(obj, path);
    if (existing === undefined) _set(obj, path, value);
    else if (_isObject(existing) && _isObject(value)) _merge(existing, value);
    else if (Array.isArray(existing) && Array.isArray(value))
        _set(obj, path, existing.concat(value.filter(item => !existing.some(have => JSON.stringify(have) === JSON.stringify(item)))));
}

function _remove(obj, path) {
    const keys = path.split(".");
    const parent = keys.length === 1 ? obj : _get(obj, keys.slice(0, -1).join("."));
    if (_isObject(parent)) delete parent[keys[keys.length - 1]];
}

// One size per widget instance (10-31): each family kept its own and a sync held them together; `sizeClass` takes the
// one on screen. Free sizes get a name that belongs to no family. Base entries nest `iris.size`, per-screen ones keep
// it as a flat key.
function _oneSize(entry, irisActive) {
    if (!_isObject(entry)) return false;
    let changed = false;
    const iris = entry["iris.size"] ?? (_isObject(entry.iris) ? entry.iris.size : undefined);
    const material = entry.materialSize;
    if (iris !== undefined || material !== undefined) {
        if (entry.sizeClass === undefined) entry.sizeClass = irisActive ? (iris ?? material) : (material ?? iris);
        delete entry["iris.size"];
        if (_isObject(entry.iris)) delete entry.iris.size;
        delete entry.materialSize;
        changed = true;
    }
    // A zero Material size was no size: carried over, it held `freeWidth` at 0 and the person's own resize
    // (`contentWidth`, read next by _contentSize) was dropped (a visualizer 248x267 went back to auto, 11-04).
    for (const [from, to] of [["materialWidth", "freeWidth"], ["materialHeight", "freeHeight"]]) {
        if (entry[from] === undefined) continue;
        if (entry[to] === undefined && Number(entry[from]) > 0) entry[to] = entry[from];
        delete entry[from];
        changed = true;
    }
    return changed;
}

// Resize handles wrote `contentWidth/Height` over these factory sizes (on the entry before v2.29, per screen since); a size
// that moved stays a free size.
const _factorySizes = {
    calendarUpcoming: [280, 240],
    dateBadge: [220, 140],
    dayProgress: [240, 240],
    editorial: [360, 240],
    japaneseTypography: [330, 600],
    mascot: [200, 0],
    newsTicker: [320, 92],
    notes: [240, 160],
    shape: [160, 160],
    systemMonitor: [320, 120],
    uptime: [250, 96],
    visualizer: [304, 104]
};
function _contentSize(key, entry) {
    if (!_isObject(entry)) return false;
    let changed = false;
    [["contentWidth", "freeWidth"], ["contentHeight", "freeHeight"]].forEach(([from, to], axis) => {
        if (entry[from] === undefined) return;
        if (entry[to] === undefined && entry[from] > 0 && entry[from] !== _factorySizes[key]?.[axis]) entry[to] = entry[from];
        delete entry[from];
        changed = true;
    });
    // The image's width and height fell back to `size`, 220 unless the person set it.
    if (key === "customImage" && entry.size !== undefined) {
        if (entry.size !== 220)
            for (const side of ["freeWidth", "freeHeight"])
                if (entry[side] === undefined) entry[side] = entry.size;
        delete entry.size;
        changed = true;
    }
    return changed;
}

// A widget's plate has one switch. iRiS's per-widget "Transparent" was a second one; the shared material keeps its
// own Transparent, which only says what widgets that never chose do. From a v2.33 file the switch takes what its
// desktop showed: iRiS there read only its material (`shown`), the other families only `showBackground`.
function _onePlate(entry, fromV2, shown) {
    if (!_isObject(entry)) return false;
    const own = _ownPlate(entry);
    let changed = false;
    if (own === "clear") {
        delete entry["iris.material"];
        if (_isObject(entry.iris)) delete entry.iris.material;
        changed = true;
    }
    if (shown !== undefined) {
        if (entry.showBackground === undefined && own === undefined) return changed;
        const on = shown !== "clear";
        if (entry.showBackground !== on) changed = true;
        entry.showBackground = on;
    } else if (own === "clear" && !fromV2) entry.showBackground = false;
    return changed;
}

// What v2.33's iRiS drew when a widget had no size stored, where the manifest's first class differs now.
const _v2IrisSizes = { clock: "small", monthCalendar: "medium", todo: "medium" };
const _irisPlates = ["glass", "clear", "solid", "tinted"];
function _ownPlate(entry) {
    return entry["iris.material"] ?? (_isObject(entry.iris) ? entry.iris.material : undefined);
}

function _widgetSizes(obj, fromV2) {
    const widgets = _get(obj, "background.widgets");
    if (!_isObject(widgets)) return false;
    const irisActive = obj.panelFamily === "iris";
    const pairs = Object.entries(widgets).map(([key, entry]) => [key, entry, entry]);
    if (_isObject(widgets.custom)) pairs.push(...Object.entries(widgets.custom).map(([key, entry]) => [key, entry, entry]));
    if (_isObject(widgets.mascotInstances)) pairs.push(...Object.values(widgets.mascotInstances).map(entry => ["mascot", entry, entry]));
    for (const record of Array.isArray(widgets.outputOverrides) ? widgets.outputOverrides : [])
        if (_isObject(record?.widgets)) pairs.push(...Object.entries(record.widgets).map(([key, entry]) => [key, entry, widgets[key]]));
    const shared = _get(obj, "iris.widgets.material");
    const shownPlate = (entry, base) => {
        const own = [entry, base].filter(_isObject).map(_ownPlate).find(value => _irisPlates.includes(value));
        return own ?? (_irisPlates.includes(shared) ? shared : "glass");
    };
    // Read before any entry moves: a per-screen entry falls back on a base entry the same pass rewrites.
    const shown = pairs.map(([, entry, base]) => fromV2 && irisActive && _isObject(entry) ? shownPlate(entry, base) : undefined);
    let changed = false;
    pairs.forEach(([key, entry], index) => {
        for (const moved of [_oneSize(entry, irisActive), _contentSize(key, entry), _onePlate(entry, fromV2, shown[index])])
            changed = moved || changed;
    });
    if (fromV2 && irisActive)
        for (const [key, size] of Object.entries(_v2IrisSizes))
            if (_isObject(widgets[key]) && widgets[key].sizeClass === undefined) {
                widgets[key].sizeClass = size;
                changed = true;
            }
    return changed;
}

// Moves the keys of a parsed config.json to their owners in place; true when anything moved.
// iRiS's factory look moved (one form, a lit card, glass on, then flat again). A file carries the old factory values as written defaults,
// so those alone change, once (glass turned off later must stay off), and a value someone chose stays.
const factoryLook = 6;
// [since, path, old factory value, new one, only from]: each step runs once, so a value picked after it stays; a step
// with "only from" moves only files that already took that step, whose value came from our own factory.
const factoryValues = [
    [1, "iris.appearance.expandedRadius", 28, 22],
    // [1] once moved glass "off" to "wallpaper"; with flat the factory again (step 4) a v2.33 file keeps what it has.
    [1, "iris.appearance.glass.edgeLight", 34, 14],
    [1, "iris.appearance.glass.edgeLine", 10, 0],
    // Marks speak as the widgets head themselves: the glyph alone in its colour.
    [2, "iris.appearance.icons.style", "iris", "glyph"],
    // Glass on the wallpaper from the factory: Niri's blur of what is below cost the Island half its frames (testers 11-02).
    [3, "iris.appearance.glass.mode", "compositor", "wallpaper", 1],
    // Flat and black from the factory (his 11-07): the wallpaper's glass read grey over dark wallpapers, Niri's blur cost
    // its CPU 7-8x while a panel moved (nest, 11-07). Blur picked by hand stays.
    [4, "iris.appearance.glass.mode", "wallpaper", "off", 1],
    // The microphone's screen glow is the person's to turn on: on every call it lit the whole screen (his 11-07).
    [4, "iris.bar.activities.micGlow", true, false],
    [5, "iris.desktopMenu.items", ["widgets", "customize", "screenshot", "terminal", "settings", "restart"],
        ["widgets", "customize", "screenshot", "terminal", "settings", "restart", "poweroff", "reboot", "logout"]],
    // The widgets follow the Design on, and Album takes its picture's colour whole: at 20 every page was a grey.
    [6, "iris.widgets.design", "iris", "auto"],
    [6, "iris.album.strength", 20, 60],
];
function _factoryLook(obj) {
    if (!_isObject(_get(obj, "iris.appearance"))) return false;
    const at = Number(_get(obj, "iris.appearance.factoryLook") ?? 0);
    if (at >= factoryLook) return false;
    for (const [since, path, before, after, from] of factoryValues) {
        const value = _get(obj, path);
        if (since > at && at >= (from ?? 0)
                && (Array.isArray(before) ? Array.isArray(value) && JSON.stringify(value) === JSON.stringify(before) : value === before))
            _set(obj, path, after);
    }
    if (at < 1) {
        // The glass edge's own width became every body's rim; 1.5 was its factory value.
        const width = _get(obj, "iris.appearance.glass.edgeWidth");
        if (typeof width === "number" && width !== 1.5) _set(obj, "iris.appearance.theme.rimWidth", Math.max(1, Math.round(width)));
        _remove(obj, "iris.appearance.glass.edgeWidth");
    }
    if (at < 6) {
        // Album drew its own widgets whatever was picked, and now the pick wins: what was seen stays.
        if (_get(obj, "iris.faces.worn") === "album") _set(obj, "iris.widgets.design", "auto");
        if (_get(obj, "iris.faces.kept.album.widgets.design") !== undefined) _set(obj, "iris.faces.kept.album.widgets.design", "auto");
        if (_get(obj, "iris.faces.kept.iris.widgets.design") === "iris") _set(obj, "iris.faces.kept.iris.widgets.design", "auto");
    }
    _set(obj, "iris.appearance.factoryLook", factoryLook);
    return true;
}

// Material's and NiHiL's factory values that moved, on iRiS's terms above: the old factory value alone changes, once.
// Each slot's schema declares its `factoryLook` at the last step, so a fresh file never takes one.
const slotFactoryValues = {
    "background.transition": [[1, "background.transition.duration", 800, 0],
        [2, "background.transition.type", "slatTurn", "editorialFolio"],
        [2, "background.transition.type", "sunlitArcade", "editorialAperture"],
        [2, "background.transition.type", "paperHeart", "editorialDiptych"],
        [3, "background.transition.type", "editorialFolio", "cropRelay"],
        [3, "background.transition.type", "editorialAperture", "softWarp"],
        [3, "background.transition.type", "editorialDiptych", "photoCutout"]],
    "material": [
        // The left sidebar's widgets sat 8 px apart and read cramped (his 11-12).
        [1, "material.sidebar.widgets.spacing", 8, 24],
        [2, "material.dashboard.layout",
            { left: ["welcome", "clock", "system", "github"], center: ["notifications", "todo"], right: ["media", "weather", "calendar"] },
            { left: ["welcome", "calendar", "github"], center: ["notifications", "media", "todo"], right: ["clock", "weather", "system"] }],
        // The VPN button shows by itself where there is a VPN; it was off, so nobody found it.
        [3, "vpn.quickToggle", false, true],
    ],
    "nihil": [
        // The wheel over an app in the dock or the dash walks through its windows (his 12-03); it switched workspaces.
        [1, "nihil.dash.scroll", "workspace", "cycleWindowsAll"],
    ],
};
function _slotFactoryLook(obj) {
    let changed = false;
    for (const slot in slotFactoryValues) {
        if (!_isObject(_get(obj, slot))) continue;
        const steps = slotFactoryValues[slot];
        const last = steps.reduce((most, step) => Math.max(most, step[0]), 0);
        const at = Number(_get(obj, slot + ".factoryLook") ?? 0);
        if (at >= last) continue;
        for (const [since, path, before, after] of steps)
            if (since > at && _same(_get(obj, path), before)) _set(obj, path, JSON.parse(JSON.stringify(after)));
        _set(obj, slot + ".factoryLook", last);
        changed = true;
    }
    return changed;
}

// The person's place has one switch, weather.hideLocation. The weather widget kept a second one that hid the city in
// that widget alone while the Island, the lock screen and the sidebars kept printing it (11-04): a city hidden there
// is hidden everywhere.
function _onePlace(obj) {
    const widgets = _get(obj, "background.widgets");
    if (!_isObject(widgets)) return false;
    const entries = [widgets.weather];
    for (const record of Array.isArray(widgets.outputOverrides) ? widgets.outputOverrides : [])
        entries.push(record?.widgets?.weather);
    let changed = false;
    for (const entry of entries.filter(_isObject)) {
        if (entry.showLocation === undefined) continue;
        if (entry.showLocation === false) _set(obj, "weather.hideLocation", true);
        delete entry.showLocation;
        changed = true;
    }
    return changed;
}

// A Hub widget's options were written into every screen's record instead of its base (`background.widgets.custom.<id>`),
// where its Island and Waffle faces read them: those faces never saw a change (11-11). A value every screen holds alike
// was set for all of them and goes to the base; where and how big it stands, and a value that differs, stay per screen.
const _perScreen = ["x", "y", "freeWidth", "freeHeight", "sizeClass", "widgetScale", "placementStrategy", "enable", "locked"];
function _customToBase(obj) {
    const widgets = _get(obj, "background.widgets");
    if (!_isObject(widgets) || !Array.isArray(widgets.outputOverrides)) return false;
    const records = widgets.outputOverrides.map(record => record?.widgets).filter(_isObject);
    const ids = new Set();
    for (const record of records)
        for (const key of Object.keys(record)) if (key.startsWith("custom.") && _isObject(record[key])) ids.add(key);
    let changed = false;
    for (const id of ids) {
        const holders = records.filter(record => _isObject(record[id])).map(record => record[id]);
        const keys = new Set();
        for (const entry of holders) for (const key of Object.keys(entry)) keys.add(key);
        for (const key of keys) {
            if (_perScreen.includes(key)) continue;
            const seen = holders.map(entry => JSON.stringify(entry[key]));
            if (seen.includes(undefined) || seen.some(value => value !== seen[0])) continue;
            if (!_isObject(widgets.custom)) widgets.custom = {};
            const name = id.slice("custom.".length);
            if (!_isObject(widgets.custom[name])) widgets.custom[name] = {};
            _set(widgets.custom[name], key, holders[0][key]);
            for (const entry of holders) delete entry[key];
            changed = true;
        }
    }
    return changed;
}

// Choices withdrawn: a file still holding one takes its successor. [path, gone values, successor]
// iRiS Settings' Pocket and Drawer layouts went (his 11-07, "no son óptimos").
const withdrawn = [
    ["iris.appearance.settingsLayout", ["pocket", "drawer"], "classic"],
];
function _withdrawn(obj) {
    let changed = false;
    for (const [path, gone, successor] of withdrawn)
        if (gone.includes(_get(obj, path))) { _set(obj, path, successor); changed = true; }
    return changed;
}

// The round-cover switch became one choice with the cover that comes apart toward the words; round stays round.
function _coverShape(obj) {
    const round = _get(obj, "iris.player.roundCover");
    if (round === undefined) return false;
    if (round === true) _set(obj, "iris.player.cover", "round");
    _remove(obj, "iris.player.roundCover");
    return true;
}

// "Dodge windows" (dock shown on an empty workspace under Hover) was what "Show on desktop" already does: it turns
// that switch on and goes.
function _dodgeWindows(obj) {
    const dock = _get(obj, "material.dock");
    if (!_isObject(dock) || !("dodgeWindows" in dock)) return false;
    if (dock.dodgeWindows === true) dock.showOnDesktop = true;
    delete dock.dodgeWindows;
    return true;
}

// A list some writes stored as {"0": ..., "1": ...} (a QML sequence kept as it came) becomes a list again where the
// schema holds one, in index order, so the person's choice loads instead of the default. `isList(path)` asks the
// schema; Config runs this once every schema, plugins' included, is in place.
function listsBack(obj, isList, prefix) {
    if (!_isObject(obj)) return false;
    let changed = false;
    for (const key of Object.keys(obj)) {
        const path = prefix ? prefix + "." + key : key;
        const value = obj[key];
        if (!_isObject(value)) continue;
        const indices = Object.keys(value);
        if (indices.length > 0 && indices.every(index => /^\d+$/.test(index)) && isList(path)) {
            obj[key] = indices.sort((a, b) => Number(a) - Number(b)).map(index => value[index]);
            changed = true;
        } else if (listsBack(value, isList, path)) {
            changed = true;
        }
    }
    return changed;
}

// Widget colour said more than it did: the solve took 78 % of Dark's and Ink's value and 68 % of Light's. The key
// now holds what the widgets wear (widgetColour), so the person's widgets keep the colour they had.
function _honestWidgets(obj) {
    let changed = false;
    for (const [mode, scale] of [["dark", 0.78], ["ink", 0.78], ["light", 0.68]]) {
        const tune = _get(obj, "iris.appearance.tune." + mode);
        if (!_isObject(tune) || tune.widgets === undefined) continue;
        const value = Number(tune.widgets);
        if (tune.widgetColour === undefined && Number.isFinite(value))
            tune.widgetColour = Math.max(40, Math.min(160, Math.round(value * scale / 5) * 5));
        delete tune.widgets;
        changed = true;
    }
    return changed;
}

// The system sound theme (pack "classic", per-event names such as "message-new-instant") left the shell: every sound
// is one of ours. Step 1 moves a file off it once, onto Aurora, so a pack of yours chosen later for an event stays.
// Step 2 turns the factory's alerts and session chimes off and moves "auto" to Orbit.
const soundSteps = 2;
function _ownSounds(obj) {
    if (!_isObject(obj.sounds)) obj.sounds = {};
    const sounds = obj.sounds;
    const taken = Number(sounds.steps ?? 0);
    if (taken >= soundSteps) return false;
    if (taken < 1) {
        if (_isObject(sounds.events))
            for (const [event, value] of Object.entries(sounds.events))
                if (typeof value === "string" && value !== "" && !value.startsWith("/") && !value.startsWith("file://"))
                    sounds.events[event] = "";
        delete sounds.theme;
    }
    if (["auto", "classic", undefined].includes(sounds.pack)) sounds.pack = "orbit";
    sounds.notifications = false;
    sounds.session = false;
    sounds.steps = soundSteps;
    return true;
}

// Panels the factory list was missing (each family's own list has them), on iRiS's terms above: each step adds its
// panel once, so a panel the person takes out later stays out. knownPanels cannot tell: it already holds them.
const factoryPanels = 2;
const factoryPanelSteps = [
    // The welcome screen: turned on, it never showed until the family was switched.
    [1, "iiBootGreeting"],
];
function _factoryPanels(obj) {
    const panels = obj.enabledPanels;
    const at = Number(obj.factoryPanels ?? 0);
    if (!Array.isArray(panels) || at >= factoryPanels) return false;
    for (const [since, panel] of factoryPanelSteps)
        if (since > at && !panels.includes(panel)) panels.push(panel);
    // Step 2: the switch shortcut passed the two newest families by, and people never found them. A list of one's own stays.
    if (at < 2 && _same(obj.familyCycle, ["ii", "waffle", "iris"])) obj.familyCycle.push("nihil", "ansi");
    obj.factoryPanels = factoryPanels;
    return true;
}

// A family's desktop became its own: which widgets are out left the shared record for each family's layout, and a
// layout the family never arranged itself is cleared of overlaps the first time it shows. Step 1 carries the per-screen
// switches into the layouts already there and keeps the active family's desktop as it stands.
const familyDesktops = 1;
const layoutKeys = ["x", "y", "placementStrategy", "sizeClass", "widgetScale", "freeWidth", "freeHeight", "locked", "enable"];
function _familyDesktops(obj) {
    const widgets = _get(obj, "background.widgets");
    if (!_isObject(widgets) || Number(widgets.familyDesktops ?? 0) >= familyDesktops) return false;
    widgets.familyDesktops = familyDesktops;
    const active = String(obj.panelFamily ?? "ii");
    for (const record of Array.isArray(widgets.outputOverrides) ? widgets.outputOverrides : []) {
        if (!_isObject(record) || !_isObject(record.widgets) || String(record.output ?? "").startsWith("lock:")) continue;
        const seed = { widgets: {} };
        for (const key of ["layouts", "width", "height", "layoutVersion"])
            if (record[key] !== undefined) seed[key] = record[key];
        for (const [widget, values] of Object.entries(record.widgets)) {
            if (!_isObject(values)) continue;
            const kept = {};
            for (const key of layoutKeys) if (values[key] !== undefined) kept[key] = values[key];
            if (Object.keys(kept).length) seed.widgets[widget] = kept;
        }
        const layouts = _isObject(record.familyLayouts) ? record.familyLayouts : {};
        for (const layout of Object.values(layouts)) {
            if (!_isObject(layout)) continue;
            if (!_isObject(layout.widgets)) layout.widgets = {};
            for (const [widget, kept] of Object.entries(seed.widgets))
                if (kept.enable !== undefined)
                    layout.widgets[widget] = Object.assign({ enable: kept.enable }, layout.widgets[widget]);
        }
        if (!_isObject(layouts[active])) layouts[active] = JSON.parse(JSON.stringify(seed));
        layouts[active].arranged = true;
        record.familyLayouts = layouts;
    }
    return true;
}

// Step 1: move the recorder from FFmpeg-specific controls to the GPU recorder.
function _gpuRecorder(obj) {
    const r = obj.screenRecord;
    if (!_isObject(r) || Number(r.recorderBackendVersion ?? 0) >= 1) return false;
    const old = String(r.videoCodec ?? "libx264");
    const codec = old.replace(/_(vaapi|nvenc)$/, "");
    r.videoCodec = old === "libx264" ? (["cpu", "software"].includes(r.accelerationMode) ? "h264" : "auto")
        : old === "libx265" ? "hevc" : ["h264", "hevc", "av1", "auto"].includes(codec) ? codec : "auto";
    if (r.audioCodec === "libopus") r.audioCodec = "opus";
    const profiles = {compact:"medium", balanced:"high", quality:"very_high", master:"ultra"};
    const crf = Number(r.crf ?? 23);
    if (r.videoQuality === undefined)
        r.videoQuality = profiles[r.qualityPreset] ?? (crf <= 16 ? "ultra" : crf <= 20 ? "very_high" : crf <= 25 ? "high" : "medium");
    if (r.bitrateMode === undefined)
        r.bitrateMode = r.qualityPreset === "custom" && /_(vaapi|nvenc)$/.test(old) ? "cbr" : "qp";
    if (r.frameRateMode === undefined) r.frameRateMode = "vfr";
    for (const key of ["hardwareDevice", "audioBackend", "audioSampleRate", "preset", "crf", "vaapiFilter"])
        delete r[key];
    r.recorderBackendVersion = 1;
    return true;
}

function migrate(obj) {
    if (!_isObject(obj)) return false;
    const fromV2 = Number(_get(obj, "iris.appearance.factoryLook") ?? 0) < 1;
    let changed = _factoryLook(obj);
    changed = _slotFactoryLook(obj) || changed;
    changed = _widgetSizes(obj, fromV2) || changed;
    changed = _onePlace(obj) || changed;
    changed = _withdrawn(obj) || changed;
    changed = _coverShape(obj) || changed;
    changed = _customToBase(obj) || changed;
    changed = _honestWidgets(obj) || changed;
    changed = _ownSounds(obj) || changed;
    changed = _factoryPanels(obj) || changed;
    changed = _familyDesktops(obj) || changed;
    changed = _gpuRecorder(obj) || changed;
    for (const [from, to] of moves) {
        const value = _get(obj, from);
        if (value === undefined) continue;
        _place(obj, to, value);
        _remove(obj, from);
        changed = true;
    }
    for (const [from, targets] of copies) {
        const value = _get(obj, from);
        if (value === undefined) continue;
        for (const to of targets)
            _place(obj, to, JSON.parse(JSON.stringify(value)));
        _remove(obj, from);
        changed = true;
    }
    changed = _dodgeWindows(obj) || changed;
    return changed;
}
