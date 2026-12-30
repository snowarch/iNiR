# Compositors

iNiR supports **Niri** and **Umbriel**. Support for **Hyprland** 0.55 or newer with Lua configuration and **Jay** 1.15.1 is experimental. iNiR detects the compositor when you log in, and you can have all four installed. Other compositors are not supported.

`inir restart` restarts the shell, not the compositor. On systemd, Jay's startup uses the same shell service as the other compositors when its login session is published to the user manager. Shell IPC uses Jay's privileged display; the normal session display remains available for applications.

Compositor blur needs Niri 26.04 or newer. On older versions the **Allow compositor blur** switch is hidden.

Niri 26.12 or newer adds, on every family:

- Typing in Niri's own overview searches your apps.
- **Settings › Compositor › Keyboard › Super opens the launcher**: Super pressed and let go on its own. Super with another key still does what it did.
- **App rules**, for each app: what happens when it asks for attention, and keeping the pointer inside while it has the focus.

iNiR writes these only for a Niri that knows them, and takes them out if you go back to an older one.

## Change displays, input and layout

Use **Settings › Compositor**. It has these areas:

- **Displays**: monitor, resolution, refresh rate, output position, scale, rotation and variable refresh rate (VRR).
- **Keyboard**, **Touchpad**, **Mouse**, **Cursor** and **General Input**.
- **Layout**: window gaps, focus, borders, focus ring, shadows, struts and overview zoom.
- **Window Rules**.

**Settings › Monitors** is different. It only chooses which monitors show the shell.

## Change keybinds

**Settings › Shortcuts** lists every keybind by category. Use **Add keybind** to add one: a key combination, an action and optional options. Each existing row can be edited or removed, and **Undo** on the notice brings a removed one back.

## Where Niri settings live

iNiR keeps its Niri settings in `~/.config/niri/config.d/`:

| File | Controls |
|---|---|
| `10-input-and-cursor.kdl` | Input and cursor |
| `15-outputs.kdl` | Displays saved from Settings |
| `20-layout-and-overview.kdl` | Layout, gaps, borders, shadows and overview |
| `30-window-rules.kdl` | Window rules |
| `40-environment.kdl` | Environment variables for apps |
| `50-startup.kdl` | Processes started at login |
| `60-animations.kdl` | Animations |
| `70-binds.kdl` | Keybinds |
| `80-layer-rules.kdl` | Layer rules for the shell |
| `90-user-extra.kdl` | Your own settings. Updates never touch it |

## Umbriel

[Umbriel](https://github.com/noctalia-dev/umbriel) scrolls columns like Niri, and also lays a workspace out as dwindle, master or stacking, tabs a column, pins windows and keeps a scratchpad. Every family works on it: the bar, the dock, Orbit, the overview, Alt+Tab, window previews, the cheatsheet, autostart, keyboard layouts and the lock screen.

### Add it

With iNiR installed, install Umbriel from your distribution (CachyOS has it; on Arch it is `umbriel-git` in the AUR; on Fedora, Terra's `umbriel-nightly`; on Debian trixie and sid and Ubuntu 26.04 and 26.10, Noctalia's APT repository; on AerynOS and Void, `inir compositor add umbriel` builds it; elsewhere [its guide](https://docs.noctalia.dev/umbriel/installation/)), log out and pick **Umbriel** at the login screen. Nothing else: on that first login iNiR puts its config in `~/.config/umbriel/`, brings your Niri keybinds and keyboard layout along, and the shell starts as it does on Niri. A config of your own in `~/.config/umbriel/` is never touched.

`inir compositor add umbriel` does the same from a terminal, and installs Umbriel too where iNiR knows how (CachyOS's repository, then the AUR on Arch; on Fedora from Terra and on Debian and Ubuntu from Noctalia's APT repository, each added first; on AerynOS and Void, which don't package it, it builds a pinned commit into `/usr/local`). Umbriel's screen-sharing portal comes with it each time, so screen sharing works on that first login.

The installer asks where iNiR runs. **Niri and Umbriel** sets iNiR up on both (it installs Umbriel when it is missing); **Niri only**, offered when Umbriel is already installed, leaves Umbriel exactly as it is: no config, and the shell does not start there. Without a terminal to ask, `./setup install --compositor niri|umbriel|both` picks; with none of them, Umbriel gets iNiR the first time you log into it. When another shell is installed, or Umbriel already has a config of your own, the question defaults to **Niri only**, and `-y` with another shell kept picks it too. `inir compositor remove umbriel` takes iNiR off Umbriel later, `inir compositor add umbriel` brings it back, and `inir compositor` alone shows what is installed, what starts iNiR and your pick.

### Where Umbriel settings live

| File | Controls |
|---|---|
| `config.toml` | Loads the rest, in order |
| `config.d/10-input.toml` | Keyboard, touchpad and cursor |
| `config.d/20-layout.toml` | Layout, gaps, corners, shadows and the overview |
| `config.d/30-window-rules.toml` | Window rules |
| `config.d/40-environment.toml` | Environment variables for apps |
| `config.d/50-startup.toml` | Processes started at login, including **Settings › Autostart** |
| `config.d/70-binds.toml` | Keybinds |
| `config.d/80-layer-rules.toml` | Layer rules for the shell |
| `config.d/90-user-extra.toml` | Your own settings. Updates never touch it |
| `config.d/95-settings.toml` | What you change in iRiS Settings. It loads last, so a key set here and in `90-user-extra.toml` follows Settings |

Your Niri keybinds (including the ones you added or removed), keyboard layout and key repeat come along: iNiR writes them to `config.d/60-from-niri.toml` when Umbriel is added, at every Umbriel login and on every update, and `inir compositor sync` does it again after you change them in Niri.

`inir update` refreshes iNiR's files and keeps any file you changed, and puts them in place by itself when Umbriel is installed and has no config yet. A config from the early iNiR-Umbriel port no longer loads in today's Umbriel: it is moved whole to `~/.config/umbriel.inir-old-<date>` and replaced. iNiR starts with either compositor as soon as one is installed (Niri alone if that was your pick), so one added later needs no other step. Colours for borders, the overview and tab bars follow your theme: iNiR writes them to `~/.local/state/quickshell/user/generated/umbriel-colors.toml`, which the config loads. Check a change with `umbriel config validate`.

Keys Umbriel adds: **Mod+W** tabs a column, **Mod+P** pins a window, **Mod+Shift+Tab** cycles the workspace layout, **Mod+`** shows the scratchpad and **Mod+Shift+`** sends a window there.

### What differs from Niri

- iRiS: **iRiS Settings** asks the compositor in use what it can do and shows only that, in one group of the sidebar named for it (**Umbriel** or **Niri**): Displays, Layout, Windows, Glass & effects, Movement, Keyboard, Mouse & pointer. Under Umbriel, **Layout** draws the arrangements (scrolling, dwindle, main and stack, floating) to pick from; **Windows** has borders, corners, shadows, tabs and title bars; **Glass & effects** the compositor's blur and the effects Umbriel draws (press the screen, a window, its border or the pointer on the drawn desk); **Movement** how windows move; **Displays** lets you drag your screens to where they stand, pick a scale from miniatures of your screen, and set HDR and colour depth, with 15 seconds to keep or undo a display change; under **Workspaces** each screen's workspaces are drawn as miniatures (press how many it keeps, as needed or fixed, stacked or side by side, looping or not) and new windows open at the width you pick, for one screen there or for all under **Layout**; an HDMI screen that looks darker at its highest refresh rate than at 60 Hz (it reads every signal as limited range, while the GPU sends its own modes in full range) gets **Fix a darker picture** under **Colour**, applied only at the rates that need it; hot corners are pressed on a drawn screen under **Mouse & pointer**. A row shows only when your machine can do it: variable refresh and HDR on a screen that has them, the trackpad's rows with a trackpad. Everything goes to `config.d/95-settings.toml`. If your own `config.toml` lists its files, Settings asks before adding the one line that loads it.
- Material: **Settings › Compositor** edits Niri's files and shows under Niri; under Umbriel its place is taken by **Settings › Umbriel**, which holds screens, workspaces, layout, windows, glass, movement and input. Rows about hardware you do not have (a drawing tablet, a touch screen, a laptop lid, an NVIDIA card) are not shown.
- **Compositor blur**: iRiS's *Blur* glass asks Umbriel to blur behind the shell through a layer rule. Material and Waffle use their own glass.
- Window previews are stills, refreshed when you open a surface that shows them; on Niri they can be live.
- Alt+Tab is iNiR's switcher. Screenshots of a whole screen or a region use `inir region`, as on Niri.

## Hyprland

Experimental. Settings and shell surfaces were tested in a Hyprland 0.57 nest. First login from the greeter without an existing Hyprland configuration has not yet been verified.

[Hyprland](https://hypr.land) keeps its own layouts: **dwindle** (its default: each new window splits the one in focus), **main and stack** (master), **scrolling** columns and **one at a time** (monocle). iNiR's keys follow the layout of the workspace in front, and **Mod+Shift+Tab** moves that workspace to the next layout.

### Add it

For a fresh install, select Hyprland in the installer or use `./setup install --compositor=hyprland`. On Arch, setup installs the distribution's Hyprland package if needed; elsewhere, install Hyprland 0.55 or newer first. Then log out and pick **Hyprland** at the login screen. The installer keeps your existing custom configuration. With no config in `~/.config/hypr/`, or the one Hyprland writes for itself, iNiR puts its own there and wires `inir.service` to Hyprland's session (`hyprland-session.target`). To adopt iNiR's configuration explicitly, `inir compositor add hyprland` backs up your existing `hyprland.lua` as `hyprland.lua.inir-old-<date>` (and your untracked `config.d/` as `config.d.inir-old-<date>`), installs iNiR's files and brings your Niri keys and keyboard along. `inir compositor remove hyprland` takes iNiR off Hyprland again.

### Where Hyprland settings live

| File | Controls |
|---|---|
| `hyprland.lua` | Loads the rest, in order |
| `config.d/10-input.lua` | Keyboard, touchpad, cursor and gestures |
| `config.d/20-layout.lua` | Layouts, gaps, corners, shadows and blur |
| `config.d/30-window-rules.lua` | Window rules |
| `config.d/40-environment.lua` | Environment variables for apps |
| `config.d/50-startup.lua` | Processes started at login, including **Settings › Autostart** |
| `config.d/60-animations.lua` | Animations |
| `config.d/70-binds.lua` | Keybinds |
| `config.d/80-layer-rules.lua` | Layer rules for the shell |
| `config.d/60-from-niri.lua` | Your Niri keyboard and the keys you added there, written by iNiR |
| `config.d/90-user-extra.lua` | Your own settings. Updates never touch it |
| `config.d/95-settings.lua` | What you change in Settings. It loads last, so a key set here and in `90-user-extra.lua` follows Settings |

Settings shows Hyprland's own options: **Settings › Hyprland** in Material, the **Hyprland** group in iRiS, **Windows & layout** in Waffle. Screens (scale, resolution, refresh rate, rotation, variable refresh), the layout and its options, gaps, borders, corners, shadows, blur, opacity, keyboard, mouse, touchpad and pointer apply at once through `hyprctl reload`; a display change goes back by itself after 15 seconds unless you keep it. A `hyprland.lua` of your own loads Settings' file with `pcall(require, "./config.d/95-settings")` at its end; Settings says so when it is missing, and iRiS adds it for you.

`inir update` and every Hyprland login refresh the files of iNiR's you never changed and keep the ones you did. Colours for borders follow your theme through `~/.local/state/quickshell/user/generated/hyprland-colors.lua`. Check a change with `hyprctl configerrors`.

## Jay (experimental)

Jay's native window tree and foreign-toplevel notifications drive visible fullscreen detection, Game Mode, window presence, desktop power saving and supported window titles. Alt+Tab and Alt+Shift+Tab use iNiR's lightweight switcher: a stable cycle of foreign-toplevel handles across workspaces, with the cycle reset when Alt is released. Jay does not implement the foreign-toplevel minimize request. Material, Waffle and NiHiL use a native still for visible, uniquely identified windows in their existing dock/taskbar previews on qs-rs with image-copy capture support. Hidden or ambiguously matched windows retain the icon fallback; live streams, the visual window switcher and live pins are not yet integrated on Jay. With the matching workspace-manager runtime capability, the shared backend observes native workspace groups, output membership and active state, and can request workspace creation and activation. Material, Pill, iRiS, NiHiL and Waffle use these output-local workspace controls; Waffle Task View also resolves native window handles for activation and close. Moving windows between workspaces is not integrated with this model. Game performance uses native Wayland client PIDs; for XWayland it can resolve an unambiguous window using the optional `xprop` utility. FPS and frametime still require MangoHud telemetry.

On Arch, use `./setup install --compositor=jay` or `./setup install -y --compositor=jay`. With iNiR already installed, use `inir compositor add jay`. The stable distribution package is preferred; an existing AUR helper can install `jay` if necessary. On other distributions, install Jay following [upstream’s installation guide](https://github.com/mahkoh/jay/blob/v1.15.1/book/src/installation.md) first. Niri remains installed. Pick Jay at the login screen. Existing Jay configurations are preserved; `jay config path` reports the actual file. The supplied `defaults/jay/config.toml` starts iNiR through Jay’s privileged session, with tearing and VRR disabled by default, click focus and transparent separators.

Every family exposes supported Jay settings through the shared backend. Monitor tearing, VRR, resolution, refresh rate, scale and rotation use Jay's native commands. Geometry changes on both physical and virtual outputs are verified against Jay’s current state and reverted after 15 seconds unless kept. Use Jay's Control Center for output arrangement and controls not yet integrated. Settings' screen-off timeout also drives Jay's native idle interval, including the battery profile. Keep awake disables both that interval and iNiR's inactivity timers; turning it off restores the selected profile's timeout without rewriting Jay's TOML. Jay has separators, not native gaps, rounded corners or compositor blur. iNiR’s own materials remain available. Window/workspace integration is not yet at parity with Niri. Saving Jay settings requires an accelerator release containing the corresponding `jay-config` commands; older releases apply monitor changes for the session only.
