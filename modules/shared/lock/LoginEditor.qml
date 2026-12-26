pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.services

// The same full-screen rehearsal as lock edit. Only the drawing is loaded.
// No keyboard input, greeter connection, PAM or power action reaches the stage.
PanelWindow {
    id: win
    screen: GlobalStates.focusedScreen ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell:login-rehearsal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: PolkitService.active || chooser.visible || picker.visible ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    visible: !GlobalStates.screenLocked
    color: FamilyStyle.surface
    onVisibleChanged: if (GlobalStates.screenLocked) cancel()

    readonly property var families: ["ii","iris","waffle","nihil","ansi"].filter(id => Plugins.manifests[id] && (id === "ii" || Plugins.loginScreen(id)))
    readonly property var looks: families.map(id => Plugins.loginScreen(id) || "classic")
    readonly property string activeLook: {
        const chosen = Config.options?.lock?.loginScreen ?? "auto"
        return chosen === "auto" ? Plugins.loginScreen(Plugins.active) || "classic" : chosen
    }
    property string look: looks.includes(activeLook) ? activeLook : "classic"
    property string style: Config.options?.lock?.loginStyle || "lens"
    readonly property var styles: Plugins.loginStyles(look)
    function designKey(family, composition) {
        return family === "iris" ? "iris:" + (["cover","frame","lens"].includes(composition) ? composition : "lens") : family
    }
    function initialDrafts() {
        const privateDrafts = Config.options?.lock?.loginDrafts ?? ({})
        const saved = Object.assign({}, Object.keys(privateDrafts).length ? privateDrafts : Config.options?.lock?.loginDesigns ?? {})
        if (saved.iris) {
            const key = designKey("iris", Config.options?.lock?.loginStyle ?? "lens")
            if (!["cover","frame","lens"].some(style => saved["iris:"+style] !== undefined)) saved[key] = saved.iris
            delete saved.iris
        }
        return saved
    }
    property var drafts: initialDrafts()
    property var library: Array.from(Config.options?.lock?.loginPresets ?? [])
    readonly property string designId: designKey(look, style)
    readonly property var presets: library.filter(p => designKey(p.look,p.style) === designId)
    readonly property var draft: drafts[designId] || ({})
    property string group: "Scene"
    property bool useLook: false
    property bool applyToGreeter: false
    readonly property var groups: ["Scene", "Clock", "Account", "Details", "Layouts"]
    readonly property var parts: stage.item?.editableParts ?? ({})
    readonly property var partKeys: Object.keys(parts).filter(key => !!parts[key])
    readonly property var partLabels: ({date:"Date", avatar:"Avatar", name:"Name", password:"Password", controls:"Controls", session:"Session", host:"Host"})
    property string detail: "date"
    readonly property string chosenDetail: partKeys.includes(detail) ? detail : (partKeys[0] ?? "")
    readonly property bool accountDetail: ["avatar","name","password","controls"].includes(chosenDetail)
    readonly property bool peeking: inspector.item?.peeking ?? false
    readonly property bool ready: stage.status === Loader.Ready && (draft.picture !== 2 || pictureCheck.status === Image.Ready)
    readonly property string experimentalNotice: Translation.tr("Early experimental feature. Changes may affect sign-in. Keep your working SDDM theme and a recovery method; not recommended for everyday use.")
    readonly property string notice: stage.status === Loader.Error ? Translation.tr("Login preview unavailable")
        : draft.picture === 2 && !ready ? Translation.tr("Choose a file")
        : !MaterialThemeLoader.loginScreenInstalled ? Translation.tr("Install ii-pixel-sddm to use this design")
        : !applyToGreeter ? Translation.tr("Saved as a draft. Your login screen stays unchanged.")
        : look !== activeLook && !useLook ? Translation.tr("Saved for this family only")
        : draft.picture === 2 ? Translation.tr("This picture will be visible before sign-in.") : ""
    property var history: []
    property var future: []
    property string lastKey: ""
    property double lastEdit: 0
    function snapshot() { return {drafts, library, look, style, useLook, applyToGreeter} }
    function remember(key) {
        const now = Date.now()
        if (!key || key !== lastKey || now-lastEdit > 550) history = history.slice(-39).concat([snapshot()])
        lastKey = key
        lastEdit = now
        future = []
    }
    function undo(redo) {
        const stack = redo ? future : history
        if (!stack.length) return
        const saved = stack[stack.length-1]
        if (redo) { history = history.concat([snapshot()]); future = stack.slice(0,-1) }
        else { future = future.concat([snapshot()]); history = stack.slice(0,-1) }
        lastKey = ""
        look = saved.look
        drafts = saved.drafts
        library = saved.library
        style = saved.style
        useLook = saved.useLook ?? false
        applyToGreeter = saved.applyToGreeter ?? false
    }
    function change(values, key = "") {
        remember(key)
        drafts = Object.assign({}, drafts, {[designId]: Object.assign({},draft,values,{enabled:true})})
    }
    function set(key, value) {
        if (value === draft[key]) return
        if (key === "picture" && value === 2 && !draft.path) { pickPicture(); return }
        change({[key]:value}, designId+key)
    }
    function restore() {
        remember("")
        const next = Object.assign({}, drafts)
        delete next[designId]
        drafts = next
    }
    function store(name) {
        if (!name || !ready) return
        remember("")
        library = library.filter(p => designKey(p.look,p.style) !== designId || p.name !== name)
            .concat([{look, name, style, data:draft}])
    }
    function use(preset) {
        remember("")
        if (styles.includes(preset.style)) style = preset.style
        drafts = Object.assign({},drafts,{[designKey(look,style)]:preset.data})
    }
    function remove(preset) {
        remember("")
        library = library.filter(p => designKey(p.look,p.style) !== designId || p.name !== preset.name)
    }
    function cancel() {
        if (MaterialThemeLoader.loginEditor !== win) return
        MaterialThemeLoader.loginEditor = null
        win.destroy()
    }
    function apply() {
        if (!ready) return
        const layouts = Object.assign({},drafts)
        const activeStyle = look === "iris" ? style : Config.options?.lock?.loginStyle || "lens"
        // Older installed Accel builds read the family key. Keep a mirror of
        // the selected composition without using it as another style's draft.
        for (const id of ["cover","frame","lens"])
            layouts["iris:"+id] = layouts["iris:"+id] ?? ({})
        layouts.iris = layouts[designKey("iris",activeStyle)] ?? ({})
        const updates = {"lock.loginDrafts":layouts,"lock.loginPresets":library}
        if (applyToGreeter) {
            updates["lock.loginDesigns"] = layouts
            if (look === "iris" && Plugins.loginStyles("iris").includes(style)) updates["lock.loginStyle"] = style
            if (useLook) updates["lock.loginScreen"] = look
        }
        Config.setNestedValues(updates)
        cancel()
    }
    function selectGroup(name) { group = name; lastKey = "" }
    function choose(id) {
        if (!looks.includes(id)) return
        remember("")
        look = id
        useLook = false
        selectGroup("Scene")
    }
    function chooseStyle(id) {
        remember("")
        style = id
    }

    // One set of rows. The loaded family owns the actual controls and materials.
    function row(key, label, kind, fallback, min = 0, max = 100, choices = []) {
        return {modelKey:key, id:key, label, kind, fallback, min, max, choices, step:1,
            state:() => kind === "switch" ? !!(win.draft[key] ?? fallback) : win.draft[key] ?? fallback,
            set: value => win.set(key,kind === "switch" ? Number(value) : value)}
    }
    function choice(key,label,labels,fallback = 0) {
        return row(key,label,"choice",fallback,0,labels.length-1,labels.map((label,value) => ({label,value})))
    }
    readonly property bool twelveDefault: {
        const format = Plugins.setting("iris","loginType",({})).clockFormat ?? "auto"
        return format === "12h" || (format === "auto" && /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat)))
    }
    readonly property bool dial: look === "nihil"
    readonly property bool grid: look === "ansi"
    readonly property bool lens: look === "iris" && style === "lens"
    readonly property bool frame: look === "iris" && style === "frame"
    readonly property var familyRow: ({
        modelKey:"family",label:"Login screen",kind:"choice",
        choices:families.map((id,i) => ({label:id === "ii" ? "Material" : Plugins.manifests[id].name, value:looks[i]})),
        state:() => win.look, set:id => win.choose(id)
    })
    readonly property var styleRow: ({
        modelKey:"style",label:"Login style",kind:"choice",
        choices:styles.map(id => ({label:id.charAt(0).toUpperCase()+id.slice(1),value:id})),
        state:() => win.style,set:id => win.chooseStyle(id)
    })
    function position(handle, horizontal) {
        const available = horizontal ? stage.width - handle.width : stage.height - handle.height
        return Math.min(100, Math.max(0, Math.round(100 * (horizontal ? handle.x : handle.y) / Math.max(1, available))))
    }
    readonly property var rows: {
        if (group === "Layouts") return []
        if (group === "Details") return [
            {modelKey:"detail",label:"Element",kind:"choice",choices:partKeys.map(key => ({label:partLabels[key] ?? key,value:key})),
                state:() => win.chosenDetail,set:key => { win.detail=key; win.lastKey="" }},
            chosenDetail && row(chosenDetail+"X","Horizontal position","range",position(partHandle,true)),
            chosenDetail && row(chosenDetail+"Y","Vertical position","range",position(partHandle,false)),
            chosenDetail && {modelKey:"detailReset",label:"Position",kind:"choice",choices:[{label:"Original",value:"original"},{label:"Custom",value:"custom"}],
                state:() => win.draft[win.chosenDetail+"X"] === undefined && win.draft[win.chosenDetail+"Y"] === undefined ? "original" : "custom",
                set:value => { if (value === "original") { win.remember(""); const next=Object.assign({},win.draft); delete next[win.chosenDetail+"X"];delete next[win.chosenDetail+"Y"];win.drafts=Object.assign({},win.drafts,{[win.designId]:next}) }
                    else win.change({[win.chosenDetail+"X"]:win.position(partHandle,true),[win.chosenDetail+"Y"]:win.position(partHandle,false)}) }}
        ].filter(Boolean)
        if (group === "Scene") return [familyRow, styles.length > 0 && styleRow,
            {modelKey:"applyExperimental",label:"Apply experimental layout to SDDM",kind:"switch",state:() => win.applyToGreeter,set:v => { win.remember(""); win.applyToGreeter=!!v }},
            applyToGreeter && look !== activeLook && {modelKey:"activate",label:"Use this login screen",kind:"switch",state:() => win.useLook,set:v => { win.remember(""); win.useLook=!!v }},
            choice("picture","Background",["Desktop","Solid color","Custom"]),
            row("dim","Dim","range",lens ? 36 : dial ? 27 : grid ? 45 : 0),
            (lens || dial || look === "waffle" || look === "classic") && row("blur","Blur","range",lens || look === "waffle" ? 100 : dial ? 30 : 0),
            row("zoom","Zoom","range",100,100,180),
            (draft.zoom ?? 100) > 100 && row("focusX","Horizontal crop","range",50),
            (draft.zoom ?? 100) > 100 && row("focusY","Vertical crop","range",50),
            dial && choice("tint","Contrast",["Automatic","Dark","Light"]),
            dial && choice("bar","Controls",["Bottom","Top"],1)
        ].filter(Boolean)
        if (group === "Clock") return [
            dial && row("showClock","Show clock","switch",1),
            dial && choice("clock","Style",["Inline","Stacked","Ring"],2),
            !grid && choice("type","Font",["Display","System","Serif","Monospace"]),
            choice("date","Date",["Hidden","Full","Short"],1),
            row("size","Size","range",dial ? 90 : 100,55,160),
            row("cx","Horizontal position","range",position(clock,true)),
            row("cy","Vertical position","range",position(clock,false)),
            !grid && row("weight","Weight","range",lens ? 70 : frame ? 50 : look === "classic" ? 60 : look === "waffle" ? 40 : 30,10,90),
            row("seconds","Seconds","switch",0), row("twelve","12-hour clock","switch",!dial && look !== "classic" && twelveDefault)
        ].filter(Boolean)
        return [
            row("avatar","Avatar","switch",1), row("name","Name","switch",1),
            row("ux","Horizontal position","range",position(account,true)),
            row("uy","Vertical position","range",position(account,false)),
            dial && choice("card","Layout",["Compact","Stacked"]),
            dial && row("panel","Opacity","range",58), dial && row("radius","Corner radius","range",32,0,64)
        ].filter(Boolean)
    }
    function pickPicture() { chooser.open() }
    property string colourKey: "accent"
    function pickAccent() { colourKey = "accent"; picker.open() }
    function pickBackground() { colourKey = "backgroundColor"; picker.open() }
    FileDialog {
        id: chooser
        nameFilters: [Translation.tr("Wallpapers") + " (*.png *.jpg *.jpeg *.webp *.avif *.gif *.bmp *.mp4 *.webm *.mkv *.mov)", "*"]
        onAccepted: win.change({picture:2,path:decodeURIComponent(String(selectedFile).replace(/^file:\/\//,""))})
    }
    ColorDialog {
        id: picker
        selectedColor: win.draft[win.colourKey] || (win.colourKey === "accent" ? FamilyStyle.accent : FamilyStyle.surface)
        onAccepted: win.set(win.colourKey,selectedColor.toString())
    }
    Image {
        id: pictureCheck
        visible: false
        source: stage.customPicture
        sourceSize.width: 64
        asynchronous: true
    }
    Shortcut { sequence: "Escape"; enabled: !chooser.visible && !picker.visible; onActivated: win.cancel() }
    Shortcut { sequences: [StandardKey.Undo]; onActivated: win.undo(false) }
    Shortcut { sequences: [StandardKey.Redo]; onActivated: win.undo(true) }
    Shortcut { sequence: "Ctrl+Return"; onActivated: win.apply() }

    LoginStage {
        id: stage
        anchors.fill: parent
        look: win.look
        style: win.style
        draft: win.draft
        accountView: win.group === "Account" || (win.group === "Details" && win.accountDetail)
    }
    MouseArea {
        id: crop
        anchors.fill: parent
        enabled: win.group === "Scene" && win.draft.zoom > 100 && win.draft.picture !== 1
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        property point original
        onPressed: event => {
            start = Qt.point(event.x,event.y)
            original = Qt.point(win.draft.focusX ?? 50,win.draft.focusY ?? 50)
        }
        onPositionChanged: event => {
            if (!pressed) return
            const pan = (value,delta,total) => Math.max(0,Math.min(100,Math.round(value-delta*10000/total/(win.draft.zoom-100))))
            win.change({focusX:pan(original.x,event.x-start.x,width),focusY:pan(original.y,event.y-start.y,height)},"crop")
        }
    }
    component Handle: MouseArea {
        id: handle
        required property string key
        required property Item block
        readonly property bool selected: win.group === key
        readonly property bool isDetail: key === "Details"
        readonly property string prefix: isDetail ? win.chosenDetail : key === "Clock" ? "c" : "u"
        readonly property string xKey: prefix + (isDetail ? "X" : "x")
        readonly property string yKey: prefix + (isDetail ? "Y" : "y")
        readonly property point origin: {
            if (!block) return Qt.point(0,0)
            // mapToItem does not track an ancestor's translation.
            block.x; block.y; block.parent.x; block.parent.y; win.draft
            return block.mapToItem(stage,0,0)
        }
        x: origin.x; y: origin.y
        width: block?.width ?? 0; height: block?.height ?? 0
        visible: !!block && width > 0 && height > 0 && !win.peeking
            && (isDetail ? win.group === "Details" : win.group !== "Details")
            && (block.visible || (key === "Clock" && win.lens))
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        function move(x,y,snap) {
            const percent = (v,range) => {
                const n = Math.round(100*v/Math.max(1,range))
                return snap && Math.abs(50-n)<2 ? 50 : Math.min(100,Math.max(0,n))
            }
            win.change({[xKey]:percent(x,stage.width-width),[yKey]:percent(y,stage.height-height)},prefix)
        }
        onPressed: event => { win.selectGroup(key); start = Qt.point(event.x,event.y); forceActiveFocus() }
        onPositionChanged: event => {
            if (!pressed) return
            const p = mapToItem(stage,event.x,event.y)
            move(p.x-start.x,p.y-start.y,!(event.modifiers & Qt.ShiftModifier))
        }
        Keys.onPressed: event => {
            const dx = Number(event.key === Qt.Key_Right)-Number(event.key === Qt.Key_Left)
            const dy = Number(event.key === Qt.Key_Down)-Number(event.key === Qt.Key_Up)
            if (!dx && !dy) return
            move(x+dx*(stage.width-width)/100,y+dy*(stage.height-height)/100,false)
            event.accepted = true
        }
        Rectangle {
            visible: handle.containsMouse || handle.selected
            anchors.fill: parent
            anchors.margins: -5
            radius: FamilyStyle.radiusRow
            color: Qt.alpha(FamilyStyle.accent,0.08)
            border.color: FamilyStyle.accent
            border.width: 1
        }
    }
    Handle { id: clock; key: "Clock"; block: stage.item?.clockBlock ?? null }
    Handle { id: account; key: "Account"; block: stage.item?.accountBlock ?? null }
    Handle { id: partHandle; key: "Details"; block: win.parts[win.chosenDetail] ?? null }
    readonly property var selected: group === "Details" ? partHandle : group === "Account" ? account : clock
    readonly property rect avoid: Qt.rect(selected.x, selected.y, selected.width, selected.height)
    Loader {
        id: inspector
        anchors.fill: parent
        property var editor: win
        source: Plugins.part(Plugins.active,"loginInspector") || Qt.resolvedUrl("LoginInspector.qml")
        onStatusChanged: if (status === Loader.Error) source = Qt.resolvedUrl("LoginInspector.qml")
    }
}
