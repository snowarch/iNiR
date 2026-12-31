pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// The compositor's settings by function, for every family's Settings: each row names a function of
// CompositorConfig's vocabulary (`comp`, `key`), its label, line and kind, never a compositor's file or option. What the
// running one cannot do is filtered out by `shown`; a family draws `of(group)` with its own controls.
Singleton {
    id: data

    function layoutMode(): string {
        return CompositorConfig.has("layout", "mode") ? String(CompositorConfig.value({ comp: "layout", key: "mode", fallback: "scrolling" })) : "scrolling"
    }
    function cornersUsed(): bool {
        return ["top-left", "top-right", "bottom-left", "bottom-right"].some(corner => String(CompositorConfig.value({ comp: "corners", key: corner, fallback: "" })).length > 0)
    }
    function shown(row: var): bool {
        CompositorConfig.revision
        return CompositorConfig.has(row.comp, row.key) && (!row.when || row.when() === true)
    }
    function of(group: string): var {
        CompositorConfig.revision
        return data.rows.filter(row => row.group === group && data.shown(row))
    }

    function borderColour(key, label, fallback) {
        return { group: "Borders", comp: "layout", key, label, kind: "text", fallback,
            description: "#RRGGBB / #RRGGBBAA",
            accepts: value => /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(value.trim()),
            when: () => CompositorConfig.niri && CompositorConfig.value({ comp: "layout", key: "border.enabled" }) === true }
    }

    function jayRow(group, key, label, description, kind, fallback, extra) {
        return Object.assign({ group, comp: "jay", key, label, description, kind, fallback }, extra ?? {})
    }
    function picks(entries) {
        return entries.map(entry => ({ value: entry[0], label: entry[1] }))
    }
    function jayOn(key) {
        return () => CompositorConfig.value(data.jayRows.find(row => row.key === key)) === true
    }
    function jayPolicyChoices(tearing) {
        return picks([["never", Translation.tr("Never")], ["always", Translation.tr("Always")], ["variant1", Translation.tr("Any fullscreen window")], ["variant2", Translation.tr("Single fullscreen window")], ["variant3", tearing ? Translation.tr("Single fullscreen window requesting tearing") : Translation.tr("Single fullscreen video or game")]])
    }
    readonly property var jayRows: [
        jayRow("Screen", "output-tearing", Translation.tr("Monitor tearing policy"), Translation.tr("With Never, frame changes wait for the display refresh. Other modes may reduce latency but can cause tearing or uneven motion."), "choice", "never", { choices: jayPolicyChoices(true), monitorScoped: true }),
        jayRow("Screen", "output-vrr", Translation.tr("Monitor variable refresh policy"), Translation.tr("Change the variable refresh policy for this monitor. Available only when Jay reports adaptive refresh support."), "choice", "never", { choices: jayPolicyChoices(false), monitorScoped: true }),
        jayRow("Layout", "spacing", Translation.tr("Window spacing"), Translation.tr("Width of the separators and, with full borders, the outer margin. Transparent borders show the wallpaper."), "range", 4, { min: 0, max: 64, step: 1, unit: " px" }),
        jayRow("Layout", "border-style", Translation.tr("Outer margin"), Translation.tr("Choose which containers receive an outer border. Its width is shared with the inner separators."), "choice", "separators", { choices: picks([["separators", Translation.tr("Between windows only")], ["full", Translation.tr("All sides")], ["full-smart", Translation.tr("All sides, except single windows")]]) }),
        jayRow("Layout", "reuse-split", Translation.tr("Reuse a single-window container"), Translation.tr("Splitting a lone window changes its existing container instead of nesting another one."), "switch", false),
        jayRow("Layout", "drag-tiles", Translation.tr("Drag windows to rearrange"), Translation.tr("Move tiles with the pointer instead of relying only on shortcuts."), "switch", true),
        jayRow("Layout", "drag-threshold", Translation.tr("Drag distance"), Translation.tr("How far the pointer must move before rearranging starts. Larger values avoid accidental drags."), "range", 10, { min: 0, max: 40, step: 1, unit: " px", when: jayOn("drag-tiles") }),
        jayRow("Layout", "workspace-order", Translation.tr("Workspace order"), Translation.tr("Sort workspace names automatically or keep their creation order."), "choice", "manual", { choices: picks([["manual", Translation.tr("Manual")], ["sorted", Translation.tr("Sorted")]]) }),
        jayRow("Borders", "border-color", Translation.tr("Separator colour"), Translation.tr("Jay uses RGB or RGBA hex colours. Use #00000000 for invisible separators."), "text", "#3f474a"),
        jayRow("Borders", "focused-border-color", Translation.tr("Focused border colour"), Translation.tr("Colour around the focused window; alpha is written last in RGBA."), "text", "#3f474a"),
        jayRow("Title bars", "titles", Translation.tr("Show window titles"), Translation.tr("Draw Jay's own title bars. Turn off for a cleaner, minimal layout."), "switch", true),
        jayRow("Title bars", "title-size", Translation.tr("Title bar height"), Translation.tr("Space reserved for the title and its controls."), "range", 17, { min: 0, max: 64, step: 1, unit: " px", when: jayOn("titles") }),
        jayRow("Title bars", "title-font", Translation.tr("Title font"), Translation.tr("Font description, including size, for Jay's window titles."), "text", "monospace 8", { when: jayOn("titles") }),
        jayRow("Title bars", "title-icons", Translation.tr("Window icons"), Translation.tr("Show application icons in title bars."), "switch", true, { when: jayOn("titles") }),
        jayRow("Title bars", "grayscale-icons", Translation.tr("Grayscale title icons"), Translation.tr("Render title bar icons in grayscale. Requires the Vulkan renderer."), "switch", false, { when: () => data.jayOn("titles")() && data.jayOn("title-icons")() }),
        jayRow("Title bars", "focused-title-color", Translation.tr("Active title colour"), Translation.tr("Background of the title of the focused window."), "text", "#285577", { when: jayOn("titles") }),
        jayRow("Title bars", "unfocused-title-color", Translation.tr("Inactive title colour"), Translation.tr("Background of other window titles."), "text", "#222222", { when: jayOn("titles") }),
        jayRow("Title bars", "pin-icon", Translation.tr("Floating window pin"), Translation.tr("Show the pin icon in floating window decorations."), "switch", false),
        jayRow("Movement", "same-workspace", Translation.tr("Focus history stays on this workspace"), Translation.tr("Cycling recent windows does not jump to another workspace."), "switch", false),
        jayRow("Movement", "visible-history", Translation.tr("Only cycle visible windows"), Translation.tr("Skip hidden windows when moving through focus history."), "switch", false),
        jayRow("Movement", "session-management", Translation.tr("Remember application sessions"), Translation.tr("Expose the session management protocol to newly connected applications."), "switch", true),
        jayRow("Movement", "transaction-timeout", Translation.tr("Layout transaction wait"), Translation.tr("Maximum wait for windows to redraw together after a layout change. Lower values respond faster; higher values can reduce incomplete transitions."), "range", 50, { min: 0, max: 200, step: 5, unit: " ms" }),
        jayRow("Movement", "configure-timeout", Translation.tr("Window configure wait"), Translation.tr("Maximum wait for a client to acknowledge a resize. This affects layout changes, not the refresh rate."), "range", 50, { min: 0, max: 200, step: 5, unit: " ms" }),
        jayRow("Movement", "transaction-common", Translation.tr("Layout and configure wait"), Translation.tr("A shared timeout for both layout transactions and window configuration acknowledgements."), "range", 50, { min: 0, max: 200, step: 5, unit: " ms" }),
        jayRow("Pointer", "focus-pointer", Translation.tr("Focus follows the pointer"), Translation.tr("Moving the pointer over a window gives it keyboard focus without clicking."), "switch", true),
        jayRow("Pointer", "pointer-focus", Translation.tr("Move pointer to focused window"), Translation.tr("Experimental Jay option: keyboard focus changes also move the pointer."), "switch", false),
        jayRow("Pointer", "output-focus", Translation.tr("Default monitor for actions"), Translation.tr("Choose whether actions without a specified output follow the pointer or keyboard focus."), "choice", "cursor", { choices: picks([["cursor", Translation.tr("Pointer")], ["focus", Translation.tr("Keyboard focus")]]) }),
        jayRow("Pointer", "cursor-size", Translation.tr("Cursor size"), Translation.tr("Size of the cursor in logical pixels."), "range", 16, { min: 8, max: 64, step: 2, unit: " px" }),
        jayRow("Mouse", "middle-paste", Translation.tr("Middle-click paste"), Translation.tr("Let newly connected applications paste the primary selection with the middle button."), "switch", true),
        jayRow("Keyboard", "keyboard-layout", Translation.tr("Layout"), Translation.tr("XKB layouts, comma separated: us,es"), "text", "us"),
        jayRow("Keyboard", "keyboard-variant", Translation.tr("Variant"), "", "text", ""),
        jayRow("Keyboard", "keyboard-options", Translation.tr("Options"), Translation.tr("Such as caps:escape or grp:alt_shift_toggle."), "text", ""),
        jayRow("Keyboard", "simple-im", Translation.tr("Simple input method"), Translation.tr("Enable Jay's built-in input method for entering composed characters."), "switch", true),
        jayRow("Keyboard", "repeat-rate", Translation.tr("Key repeat rate"), Translation.tr("How many times a held key repeats each second."), "range", 25, { min: 1, max: 100, step: 1, unit: " Hz" }),
        jayRow("Keyboard", "repeat-delay", Translation.tr("Key repeat delay"), Translation.tr("How long a key must be held before it starts repeating."), "range", 250, { min: 100, max: 1000, step: 25, unit: " ms" }),
        jayRow("Graphics", "graphics-api", Translation.tr("Renderer at startup"), Translation.tr("Default graphics API for newly initialized DRM devices. Vulkan is preferred; OpenGL is a compatibility fallback. Re-login to change existing devices."), "choice", "Vulkan", { choices: picks([["Vulkan", Translation.tr("Vulkan")], ["OpenGl", Translation.tr("OpenGL")]]) }),
        jayRow("Graphics", "direct-scanout", Translation.tr("Direct scanout"), Translation.tr("Allow eligible fullscreen surfaces to bypass composition, reducing GPU work and latency. Device-specific overrides take precedence."), "switch", true),
        jayRow("Graphics", "explicit-sync", Translation.tr("Explicit GPU synchronization"), Translation.tr("Coordinate rendering with applications to avoid out-of-order frames. Keep enabled unless troubleshooting. Applies at next login."), "switch", true),
        jayRow("Graphics", "hardware-cursor", Translation.tr("Hardware cursor"), Translation.tr("Use the display's cursor plane when possible, reducing compositing work. Turn off only to troubleshoot cursor issues."), "switch", true),
        jayRow("Graphics", "tearing", Translation.tr("Default tearing policy"), Translation.tr("Startup default for monitors without a specific tearing rule. For the active monitor, use Monitor tearing policy in Display."), "choice", "variant3", { choices: jayPolicyChoices(true) }),
        jayRow("Graphics", "vrr", Translation.tr("Default variable refresh policy"), Translation.tr("Startup default for monitors without a specific variable refresh rule."), "choice", "never", { choices: jayPolicyChoices(false) }),
        jayRow("Graphics", "xwayland-scaling", Translation.tr("Xwayland scaling"), Translation.tr("Downscaled mode renders legacy X11 applications at higher resolution and scales them down; improves clarity at the cost of GPU work."), "choice", "default", { choices: picks([["default", Translation.tr("Default")], ["downscaled", Translation.tr("Downscaled")]]) }),
        jayRow("Colour", "color-management", Translation.tr("Wayland colour management"), Translation.tr("Expose colour management to newly connected applications. This does not force HDR or alter the monitor's capabilities."), "switch", false),
        jayRow("Graphics", "auto-reload", Translation.tr("Apply configuration changes automatically"), Translation.tr("Jay reloads its config when it changes. If off, reload from Jay's Control Center to apply saved settings, including turning this back on."), "switch", false)
    ]

    readonly property var rows: [
        { group: "Arrangement", comp: "layout", key: "mode", label: Translation.tr("Arrangement"), kind: "choice", fallback: "scrolling", choices: data.picks([
            ["scrolling", Translation.tr("Scrolling")], ["dwindle", Translation.tr("Dwindle")], ["master", Translation.tr("Main and stack")],
            ["monocle", Translation.tr("One at a time")], ["stacking", Translation.tr("Floating")]
        ]).filter(pick => CompositorConfig.layoutModes.includes(pick.value)) },
        { group: "Layout", comp: "layout", key: "gaps", label: Translation.tr("Inner gaps"), description: Translation.tr("Space between windows."), kind: "range", fallback: 16, min: 0, max: 64, unit: " px" },
        { group: "Layout", comp: "layout", key: "gap-outer", label: Translation.tr("Outer margin"), description: Translation.tr("Space between windows and the screen edge or shell."), kind: "range", fallback: 25, min: 0, max: 64, unit: " px" },
        { group: "Layout", comp: "layout", key: "center-focused-column", label: Translation.tr("Centre the focused column"), kind: "choice", read: "center_focused", fallback: "never", choices: [{label: Translation.tr("Never"),value:"never"},{label: Translation.tr("When it overflows"),value:"on-overflow"},{label: Translation.tr("Always"),value:"always"}], when: () => data.layoutMode() === "scrolling" },
        { group: "Layout", comp: "layout", key: "always-center-single-column", label: Translation.tr("Centre a column that is alone"), kind: "switch", fallback: false, when: () => data.layoutMode() === "scrolling" },
        { group: "Layout", comp: "layout", key: "default-column-display", label: Translation.tr("New columns"), kind: "choice", fallback: "normal", choices: [{label: Translation.tr("Side by side"),value:"normal"},{label: Translation.tr("Tabbed"),value:"tabbed"}], when: () => data.layoutMode() === "scrolling" },
        { group: "Layout", comp: "layout", key: "empty-workspace-above-first", label: Translation.tr("Empty workspace above the first"), kind: "switch", fallback: false },
        { group: "Layout", comp: "layout", key: "master.position", label: Translation.tr("Main window on"), kind: "choice", fallback: "left", choices: [{label: Translation.tr("Left"),value:"left",glyph:"align_horizontal_left"},{label: Translation.tr("Centre"),value:"center",glyph:"align_horizontal_center"},{label: Translation.tr("Right"),value:"right",glyph:"align_horizontal_right"}], when: () => data.layoutMode() === "master" },
        { group: "Layout", comp: "layout", key: "master.share", label: Translation.tr("Main window takes"), kind: "range", fallback: 0.55, min: 0.3, max: 0.8, step: 0.05, scale: 100, unit: " %", when: () => data.layoutMode() === "master" },
        { group: "Layout", comp: "layout", key: "master.new-is-master", label: Translation.tr("A new window becomes the main one"), kind: "switch", fallback: false, when: () => data.layoutMode() === "master" },
        { group: "Layout", comp: "layout", key: "dwindle.toward-pointer", label: Translation.tr("New windows open toward the pointer"), description: Translation.tr("Off opens them on the right or below."), kind: "switch", fallback: false, when: () => data.layoutMode() === "dwindle" },
        { group: "Layout", comp: "layout", key: "dwindle.keep-split", label: Translation.tr("Keep each split's direction"), description: Translation.tr("A split stays side by side or stacked when its space changes shape."), kind: "switch", fallback: false, when: () => data.layoutMode() === "dwindle" },
        { group: "Layout", comp: "layout", key: "stacking.drop-zones", label: Translation.tr("Snap to edges and corners"), description: Translation.tr("Dragging a window to an edge fills that half; a corner, that quarter."), kind: "switch", fallback: true, when: () => data.layoutMode() === "stacking" },
        { group: "Layout", comp: "layout", key: "maximize", label: Translation.tr("An app's maximize button fills"), description: Translation.tr("Its own place is its column, or its tile."), kind: "choice", fallback: "column", choices: [{label: Translation.tr("Its own place"),value:"column"},{label: Translation.tr("The screen"),value:"edges"}], when: () => data.layoutMode() !== "stacking" },
        { group: "Borders", comp: "layout", key: "border.enabled", label: Translation.tr("Border"), description: Translation.tr("A solid line around every window."), kind: "switch", fallback: false },
        { group: "Borders", comp: "layout", key: "border.width", label: Translation.tr("Width"), kind: "range", fallback: 4, min: 1, max: 10, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "border.enabled" }) === true },
        borderColour("border.active-color", Translation.tr("Focused border colour"), "#707070"),
        borderColour("border.inactive-color", Translation.tr("Inactive border colour"), "#d0d0d0"),
        { group: "Borders", comp: "layout", key: "outer-border.width", label: Translation.tr("Outer line"), description: Translation.tr("A second, darker line outside the border."), kind: "range", fallback: 0, min: 0, max: 8, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "border.enabled" }) === true },
        { group: "Borders", comp: "layout", key: "focus-ring.enabled", label: Translation.tr("Focus ring"), description: Translation.tr("A ring outside the focused window only."), kind: "switch", fallback: false },
        { group: "Borders", comp: "layout", key: "focus-ring.width", label: Translation.tr("Ring width"), kind: "range", fallback: 4, min: 1, max: 10, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "focus-ring.enabled" }) === true },
        { group: "Shape", comp: "window-rules", key: "corner-radius", label: Translation.tr("Window corners"), description: Translation.tr("Rounds every window's corners."), kind: "range", fallback: 0, min: 0, max: 24, unit: " px" },
        { group: "Shape", comp: "window-rules", key: "clip-to-geometry", label: Translation.tr("Clip content to the corners"), kind: "switch", fallback: false },
        { group: "Shape", comp: "layout", key: "shadow.enabled", label: Translation.tr("Shadows"), kind: "switch", fallback: false },
        { group: "Shape", comp: "layout", key: "shadow.softness", label: Translation.tr("Softness"), kind: "range", fallback: 30, min: 0, max: 80, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "shadow.enabled" }) === true },
        { group: "Shape", comp: "layout", key: "shadow.spread", label: Translation.tr("Spread"), kind: "range", fallback: 5, min: 0, max: 40, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "shadow.enabled" }) === true },
        { group: "Shape", comp: "layout", key: "shadow.offset-x", label: Translation.tr("Shadow falls sideways"), kind: "range", fallback: 2, min: -40, max: 40, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "shadow.enabled" }) === true },
        { group: "Shape", comp: "layout", key: "shadow.offset-y", label: Translation.tr("Shadow falls down"), kind: "range", fallback: 2, min: -40, max: 40, unit: " px", when: () => CompositorConfig.value({ comp: "layout", key: "shadow.enabled" }) === true },
        { group: "Shape", comp: "layout", key: "drag-opacity", label: Translation.tr("While you drag it"), description: Translation.tr("How solid a window stays in your hand."), kind: "range", fallback: 0.75, min: 0.3, max: 1, step: 0.05, scale: 100, unit: " %" },
        { group: "Tabs", comp: "tabs", key: "position", label: Translation.tr("Tabs sit"), description: Translation.tr("Windows sharing one place show as tabs."), kind: "choice", fallback: "top", choices: [{label: Translation.tr("Top"),value:"top",glyph:"vertical_align_top"},{label: Translation.tr("Bottom"),value:"bottom",glyph:"vertical_align_bottom"},{label: Translation.tr("Left"),value:"left",glyph:"align_horizontal_left"},{label: Translation.tr("Right"),value:"right",glyph:"align_horizontal_right"}] },
        { group: "Tabs", comp: "tabs", key: "style", label: Translation.tr("Tabs show"), kind: "choice", fallback: "titles", choices: [{label: Translation.tr("Titles"),value:"titles",glyph:"title"},{label: Translation.tr("A thin line"),value:"indicator",glyph:"horizontal_rule"}] },
        { group: "Tabs", comp: "tabs", key: "height", label: Translation.tr("Height"), kind: "range", fallback: 24, min: 16, max: 48, unit: " px", when: () => CompositorConfig.value({ comp: "tabs", key: "style" }) !== "indicator" },
        { group: "Tabs", comp: "tabs", key: "hide-when-single", label: Translation.tr("Hide for a window alone"), kind: "switch", fallback: false },
        { group: "Tabs", comp: "tabs", key: "new-tab", label: Translation.tr("A new tab opens"), kind: "choice", fallback: "end", choices: [{label: Translation.tr("At the end"),value:"end"},{label: Translation.tr("After the current one"),value:"after_active"}] },
        { group: "Tabs", comp: "tabs", key: "scroll-switches", label: Translation.tr("Scroll over the tabs to switch"), kind: "switch", fallback: true },
        { group: "Tabs", comp: "tabs", key: "middle-click-closes", label: Translation.tr("Middle click closes a tab"), kind: "switch", fallback: false },
        { group: "Title bars", comp: "titlebar", key: "mode", label: Translation.tr("Title bars"), description: Translation.tr("A bar to drag a window by, with its buttons."), kind: "choice", fallback: "off", choices: [{label: Translation.tr("None"),value:"off",detail:"Windows stay bare."},{label: Translation.tr("When an app asks"),value:"on",detail:"Each app decides."},{label: Translation.tr("Only apps that agree"),value:"negotiated",detail:"Apps that draw their own keep it."},{label: Translation.tr("Every window"),value:"forced",detail:"Always, whatever the app says."}] },
        { group: "Title bars", comp: "titlebar", key: "buttons-side", label: Translation.tr("Buttons on the"), kind: "choice", fallback: "right", choices: [{label: Translation.tr("Left"),value:"left"},{label: Translation.tr("Right"),value:"right"}], when: () => String(CompositorConfig.value({ comp: "titlebar", key: "mode" }) ?? "off") !== "off" },
        { group: "Title bars", comp: "titlebar", key: "height", label: Translation.tr("Height"), kind: "range", fallback: 28, min: 20, max: 48, unit: " px", when: () => String(CompositorConfig.value({ comp: "titlebar", key: "mode" }) ?? "off") !== "off" },
        { group: "Glass behind apps", comp: "glass", key: "enabled", label: Translation.tr("Blur behind see-through windows"), description: Translation.tr("What is behind a window or a panel that lets it through is frosted."), kind: "switch", fallback: true },
        { group: "Glass behind apps", comp: "glass", key: "radius", label: Translation.tr("Blur strength"), kind: "range", fallback: 5, min: 1, max: 20, when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "glass", key: "passes", label: Translation.tr("Smoothness"), description: Translation.tr("More passes blur softer and cost more."), kind: "range", fallback: 2, min: 1, max: 6, when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "glass", key: "saturation", label: Translation.tr("Colour behind"), description: Translation.tr("Above 1 makes what is blurred more vivid."), kind: "range", fallback: 1.1, min: 0.5, max: 2, step: 0.05, unit: "×", when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "glass", key: "brightness", label: Translation.tr("Brightness behind"), kind: "range", fallback: 0.9, min: 0.4, max: 1.4, step: 0.05, unit: "×", when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "glass", key: "contrast", label: Translation.tr("Contrast behind"), kind: "range", fallback: 0.9, min: 0.4, max: 1.4, step: 0.05, unit: "×", when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "glass", key: "noise", label: Translation.tr("Grain"), description: Translation.tr("A little noise hides banding in soft gradients."), kind: "range", fallback: 0.02, min: 0, max: 0.1, step: 0.01, scale: 100, unit: " %", when: () => CompositorConfig.value({ comp: "glass", key: "enabled" }) === true },
        { group: "Glass behind apps", comp: "window-rules", key: "active-opacity", label: Translation.tr("Window in focus"), description: Translation.tr("Blur only shows through a window that is not fully opaque."), kind: "range", fallback: 1, min: 0.5, max: 1, step: 0.05, scale: 100, unit: " %" },
        { group: "Glass behind apps", comp: "window-rules", key: "inactive-opacity", label: Translation.tr("Windows out of focus"), description: Translation.tr("How opaque the windows you are not using stay."), kind: "range", fallback: 1, min: 0.5, max: 1, step: 0.05, scale: 100, unit: " %" },
        { group: "Glass behind apps", comp: "window-rules", key: "xray", label: Translation.tr("Blur shows"), description: Translation.tr("What the glass blurs."), kind: "choice", fallback: true, choices: [{label: Translation.tr("The wallpaper"),value:true,glyph:"wallpaper",detail:"Blurred once; costs almost nothing."},{label: Translation.tr("Everything behind"),value:false,glyph:"layers",detail:"Follows other windows; costs more."}], when: () => CompositorConfig.value({ comp: "window-rules", key: "blur" }) === true },
        { group: "Glass behind apps", comp: "window-rules", key: "border-behind", label: Translation.tr("Keep borders out of the glass"), description: Translation.tr("Stops the border and focus ring from showing through a see-through window."), kind: "switch", fallback: false, when: () => CompositorConfig.value({ comp: "window-rules", key: "blur" }) === true || CompositorConfig.value({ comp: "layout", key: "border.enabled" }) === true || Number(CompositorConfig.value({ comp: "window-rules", key: "active-opacity" }) ?? 1) < 1 || Number(CompositorConfig.value({ comp: "window-rules", key: "inactive-opacity" }) ?? 1) < 1 },
        { group: "Movement", comp: "animations", key: "enabled", label: Translation.tr("Animate windows"), description: Translation.tr("Windows opening, closing, moving and switching."), kind: "switch", fallback: true },
        { group: "Movement", comp: "animations", key: "slowdown", label: Translation.tr("Speed"), description: Translation.tr("Above 1 slows every window animation down."), kind: "range", fallback: 1, min: 0.25, max: 3, step: 0.05, unit: "×", when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "animations", key: "duration", label: Translation.tr("Speed"), description: Translation.tr("How long a window takes to open, close or move."), kind: "choice", fallback: 250, choices: [{label: Translation.tr("Quick"),value:150},{label: Translation.tr("Normal"),value:250},{label: Translation.tr("Calm"),value:400},{label: Translation.tr("Slow"),value:650}], when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "layout", key: "overview.zoom", label: Translation.tr("Overview size"), description: Translation.tr("How big workspaces are in the overview."), kind: "range", read: "overview_zoom", fallback: 0.5, min: 0.2, max: 0.75, step: 0.05, scale: 100, unit: " %" },
        { group: "Movement", comp: "overview", key: "wallpaper", label: Translation.tr("Wallpaper behind each workspace"), description: Translation.tr("In the overview every workspace keeps its wallpaper."), kind: "switch", fallback: true },
        { group: "Movement", comp: "animations", key: "open", label: Translation.tr("Windows open"), kind: "choice", fallback: "style:popin", choicesFrom: "compositor", when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "animations", key: "close", label: Translation.tr("Windows close"), kind: "choice", fallback: "style:popin", choicesFrom: "compositor", when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "animations", key: "move", label: Translation.tr("Windows move"), kind: "choice", fallback: "", choicesFrom: "compositor", when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "animations", key: "workspaces", label: Translation.tr("Workspaces change"), kind: "choice", fallback: "", choicesFrom: "compositor", when: () => CompositorConfig.value({ comp: "animations", key: "enabled" }) === true },
        { group: "Movement", comp: "glass", key: "overview", label: Translation.tr("Blur behind the overview"), kind: "switch", fallback: true },
        { group: "Movement", comp: "input", key: "workspace-auto-back-and-forth", label: Translation.tr("Jump back to the previous workspace"), description: Translation.tr("Picking the workspace you are on takes you to the one before."), kind: "switch", read: "general.workspace_auto_back_and_forth", fallback: false },
        { group: "Keyboard", comp: "input", key: "keyboard.layout", label: Translation.tr("Layout"), description: Translation.tr("XKB layouts, comma separated: us,es"), kind: "text", fallback: "" },
        { group: "Keyboard", comp: "input", key: "keyboard.variant", label: Translation.tr("Variant"), kind: "text", fallback: "" },
        { group: "Keyboard", comp: "input", key: "keyboard.options", label: Translation.tr("Options"), description: Translation.tr("Such as caps:escape or grp:alt_shift_toggle."), kind: "text", fallback: "" },
        { group: "Keyboard", comp: "input", key: "keyboard.track-layout", label: Translation.tr("Layout follows"), kind: "choice", fallback: "global", choices: [{label: Translation.tr("The session"),value:"global"},{label: Translation.tr("Each window"),value:"window"}] },
        { group: "Keyboard", comp: "input", key: "keyboard.repeat-delay", label: Translation.tr("Repeat after"), kind: "range", fallback: 600, min: 150, max: 1000, step: 25, unit: " ms" },
        { group: "Keyboard", comp: "input", key: "keyboard.repeat-rate", label: Translation.tr("Repeat speed"), kind: "range", fallback: 25, min: 10, max: 80, unit: " /s" },
        { group: "Keyboard", comp: "input", key: "keyboard.numlock", label: Translation.tr("Num Lock on at login"), kind: "switch", fallback: false },
        { group: "Keyboard", comp: "input", key: "mod-key", label: Translation.tr("Shortcut key"), description: Translation.tr("What Mod means in your shortcuts."), kind: "choice", read: "general.mod_key", fallback: "Super", choices: [{label: Translation.tr("Super"),value:"Super"},{label: Translation.tr("Alt"),value:"Alt"},{label: Translation.tr("Ctrl"),value:"Ctrl"}] },
        { group: "Keyboard", comp: "input", key: "super-tap", label: Translation.tr("Super opens the launcher"), description: Translation.tr("Pressed and let go on its own."), kind: "switch", read: "general.super_tap", fallback: false },
        { group: "Mouse", comp: "input", key: "mouse.accel-speed", label: Translation.tr("Speed"), kind: "range", fallback: 0, min: -1, max: 1, step: 0.05 },
        { group: "Mouse", comp: "input", key: "mouse.accel-profile", label: Translation.tr("Acceleration"), kind: "choice", fallback: "adaptive", choices: [{label: Translation.tr("Adaptive"),value:"adaptive"},{label: Translation.tr("Flat"),value:"flat"}] },
        { group: "Mouse", comp: "input", key: "mouse.natural-scroll", label: Translation.tr("Natural scrolling"), kind: "switch", fallback: false },
        { group: "Mouse", comp: "input", key: "mouse.left-handed", label: Translation.tr("Left-handed"), kind: "switch", fallback: false },
        { group: "Mouse", comp: "input", key: "mouse.middle-emulation", label: Translation.tr("Middle click with both buttons"), kind: "switch", fallback: false },
        { group: "Mouse", comp: "input", key: "middle-click-paste", label: Translation.tr("Middle click pastes the selection"), kind: "switch", fallback: true },
        { group: "Trackpad", comp: "input", key: "touchpad.tap", label: Translation.tr("Tap to click"), kind: "switch", fallback: true, when: () => CompositorConfig.hasTouchpad },
        { group: "Trackpad", comp: "input", key: "touchpad.natural-scroll", label: Translation.tr("Natural scrolling"), kind: "switch", fallback: true, when: () => CompositorConfig.hasTouchpad },
        { group: "Trackpad", comp: "input", key: "touchpad.accel-speed", label: Translation.tr("Speed"), kind: "range", fallback: 0, min: -1, max: 1, step: 0.05, when: () => CompositorConfig.hasTouchpad },
        { group: "Trackpad", comp: "input", key: "touchpad.dwt", label: Translation.tr("Ignore while typing"), kind: "switch", fallback: false, when: () => CompositorConfig.hasTouchpad },
        { group: "Trackpad", comp: "input", key: "touchpad.click-method", label: Translation.tr("Right click"), kind: "choice", fallback: "button-areas", choices: [{label: Translation.tr("Bottom corner"),value:"button-areas"},{label: Translation.tr("Two fingers"),value:"clickfinger"}], when: () => CompositorConfig.hasTouchpad },
        { group: "Trackpad", comp: "input", key: "touchpad.disabled-on-external-mouse", label: Translation.tr("Off while a mouse is plugged in"), kind: "switch", fallback: false, when: () => CompositorConfig.hasTouchpad },
        { group: "Pointer", comp: "input", key: "cursor.xcursor-theme", label: Translation.tr("Cursor"), kind: "choice", read: "cursor.theme", fallback: "", choicesFrom: "cursors" },
        { group: "Pointer", comp: "input", key: "cursor.xcursor-size", label: Translation.tr("Cursor size"), kind: "choice", read: "cursor.size", fallback: 24, choices: [{label: Translation.tr("Small"),value:16},{label: Translation.tr("Normal"),value:24},{label: Translation.tr("Large"),value:32},{label: Translation.tr("Larger"),value:48}] },
        { group: "Pointer", comp: "input", key: "cursor.hide-when-typing", label: Translation.tr("Hide while typing"), kind: "switch", fallback: false },
        { group: "Pointer", comp: "input", key: "cursor.hide-after", label: Translation.tr("Hide when still"), kind: "choice", fallback: 0, choices: [{label: Translation.tr("Never"),value:0},{label: Translation.tr("3 s"),value:3000},{label: Translation.tr("10 s"),value:10000},{label: Translation.tr("30 s"),value:30000}] },
        { group: "Pointer", comp: "input", key: "focus-follows-mouse", label: Translation.tr("Focus follows the pointer"), description: Translation.tr("The window under the pointer takes the keyboard."), kind: "switch", read: "general.focus_follows_mouse", fallback: false },
        { group: "Pointer", comp: "input", key: "warp-mouse-to-focus", label: Translation.tr("Pointer jumps to the focused window"), kind: "switch", read: "general.warp_mouse_to_focus", fallback: false },
        { group: "Pointer", comp: "input", key: "focus.hover-raises", label: Translation.tr("Bring it to the front too"), description: Translation.tr("Off only gives it the keyboard; a click raises it."), kind: "switch", fallback: true, when: () => CompositorConfig.value({ comp: "input", key: "focus-follows-mouse" }) === true },
        { group: "Pointer", comp: "input", key: "focus-on-activate", label: Translation.tr("Apps may take focus"), description: Translation.tr("An app asking for attention comes to the front by itself."), kind: "switch", fallback: false },
        { group: "Hot corners", comp: "corners", key: "delay", label: Translation.tr("Wait before it fires"), description: Translation.tr("How long the pointer rests in a corner."), kind: "choice", fallback: 500, choices: [{label: Translation.tr("At once"),value:0},{label: Translation.tr("Short"),value:250},{label: Translation.tr("Normal"),value:500},{label: Translation.tr("Long"),value:1000}], when: () => data.cornersUsed() },
        { group: "Screen", comp: "display", key: "on", label: Translation.tr("Turned on"), description: Translation.tr("Off leaves it plugged in and dark; its windows move to another screen."), kind: "switch", fallback: true },
        { group: "Screen", comp: "display", key: "brightness", label: Translation.tr("Brightness"), kind: "range", slider: true, fallback: 1, min: 0, max: 1, step: 0.01, scale: 100, unit: " %" },
        { group: "Screen", comp: "display", key: "resolution", label: Translation.tr("Resolution"), description: Translation.tr("Applies now; keep it or it goes back in 15 seconds."), kind: "choice", fallback: "" },
        { group: "Screen", comp: "display", key: "rate", label: Translation.tr("Refresh rate"), kind: "choice", fallback: "" },
        { group: "Screen", comp: "display", key: "transform", label: Translation.tr("Rotation"), kind: "choice", fallback: "normal", choices: [] },
        { group: "Screen", comp: "display", key: "vrr", label: Translation.tr("Variable refresh"), kind: "choice", fallback: "off" },
        { group: "Screen", comp: "display", key: "tearing", label: Translation.tr("Let fullscreen games tear"), description: Translation.tr("Frames show the moment they are ready: less delay, a visible seam."), kind: "switch", fallback: false },
        { group: "Screen", comp: "display", key: "main", label: Translation.tr("Main screen"), description: Translation.tr("Where the session starts, new windows open first and one-screen panels appear; games take it as the main one too."), kind: "switch", fallback: false, when: () => CompositorConfig.outputs.length > 1 },
        { group: "Screen", comp: "display", key: "direct-scanout", label: Translation.tr("Fullscreen apps draw straight to the screen"), description: Translation.tr("Less work and delay in games. Turn it off if a fullscreen app flickers or goes black."), kind: "switch", fallback: true },
        { group: "Screen", comp: "apps", key: "x11-native", label: Translation.tr("Sharp older apps"), description: Translation.tr("Games and apps that predate Wayland draw at the screen's real pixels instead of being stretched. From the next login."), kind: "switch", fallback: false, when: () => CompositorConfig.has("apps", "x11-native") && CompositorConfig.outputs.some(out => Math.abs(Number(out.scale ?? 1) - 1) > 0.01) },
        { group: "Colour", comp: "display", key: "hdr", label: Translation.tr("HDR"), description: Translation.tr("Brighter highlights and deeper colour on a screen that can show them."), kind: "choice", fallback: "off" },
        { group: "Colour", comp: "display", key: "sdr-white", label: Translation.tr("Everything else at"), description: Translation.tr("How bright ordinary windows are while HDR is on."), kind: "range", fallback: 203, min: 80, max: 480, step: 10, unit: " nits", when: () => String(CompositorConfig.displayValue("hdr")) !== "off" },
        { group: "Colour", comp: "display", key: "sdr-transfer", label: Translation.tr("Ordinary colours follow"), description: Translation.tr("The curve for everything that is not HDR. Try the other if windows look washed out or too dark with HDR on."), kind: "choice", fallback: "gamma22", when: () => String(CompositorConfig.displayValue("hdr")) !== "off" },
        { group: "Colour", comp: "display", key: "bit-depth", label: Translation.tr("Colour depth"), description: Translation.tr("10 bit draws smoother gradients."), kind: "choice", fallback: 8 },
        { group: "Colour", comp: "display", key: "limited-range", label: Translation.tr("Fix a darker picture"), description: Translation.tr("On if this screen looks darker at its highest refresh rate than at 60 Hz."), kind: "switch", fallback: false },
        { group: "Layout", comp: "layout", key: "struts.top", label: Translation.tr("Free space at the top"), kind: "range", fallback: 0, min: 0, max: 200, step: 4, unit: " px" },
        { group: "Layout", comp: "layout", key: "struts.bottom", label: Translation.tr("Free space at the bottom"), kind: "range", fallback: 0, min: 0, max: 200, step: 4, unit: " px" },
        { group: "Layout", comp: "layout", key: "struts.left", label: Translation.tr("Free space on the left"), kind: "range", fallback: 0, min: 0, max: 200, step: 4, unit: " px" },
        { group: "Layout", comp: "layout", key: "struts.right", label: Translation.tr("Free space on the right"), kind: "range", fallback: 0, min: 0, max: 200, step: 4, unit: " px" },
        { group: "Layout", comp: "windows", key: "resize-on-border", label: Translation.tr("Resize from the edges"), description: Translation.tr("Drag any edge of a window to change its size."), kind: "switch", fallback: true },
        { group: "Layout", comp: "windows", key: "tearing", label: Translation.tr("Let full-screen games tear"), description: Translation.tr("A game that asks for it shows each frame at once, for less delay."), kind: "switch", fallback: true },
        { group: "Layout", comp: "windows", key: "dialogs-attached", label: Translation.tr("Dialogs stay with their window"), description: Translation.tr("A dialog follows the window it belongs to and holds it until answered."), kind: "switch", fallback: true },
        { group: "Layout", comp: "windows", key: "restored-maximize", label: Translation.tr("Apps may open maximized"), description: Translation.tr("An app that asks to open filling the screen gets it."), kind: "switch", fallback: false },
        { group: "Keyboard", comp: "input", key: "cheatsheet", label: Translation.tr("Show the shortcuts at login"), kind: "switch", fallback: true },
        { group: "Tablet", comp: "input", key: "tablet.output", label: Translation.tr("Tablet draws on"), kind: "choice", fallback: "", choicesFrom: "compositor" },
        { group: "Tablet", comp: "input", key: "tablet.follows-focus", label: Translation.tr("Tablet follows the screen in use"), kind: "switch", fallback: false },
        { group: "Tablet", comp: "input", key: "tablet.left-handed", label: Translation.tr("Turn the tablet around"), description: Translation.tr("For the left hand."), kind: "switch", fallback: false },
        { group: "Touch screen", comp: "input", key: "touch.output", label: Translation.tr("Touch belongs to"), kind: "choice", fallback: "", choicesFrom: "compositor" },
        { group: "Screen", comp: "power", key: "lid-screen-off", label: Translation.tr("Closing the lid turns the laptop's screen off"), description: Translation.tr("Its windows move to the other screen; opening it brings it back."), kind: "switch", fallback: false },
        { group: "Screen", comp: "apps", key: "gpu-sync", label: Translation.tr("Wait for the graphics card"), description: Translation.tr("For NVIDIA cards: prevents flicker and stale frames. Off can be smoother where it is not needed."), kind: "switch", fallback: true }
    ].concat(data.jayRows)
}
