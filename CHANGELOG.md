# Changelog

All notable changes to iNiR will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [3.3.0] - 2026-12-26

The last release of 2026 brings a fifth family. ANSi draws your whole desktop in characters, because four ways of looking at a clock were clearly not enough. Nobody reads release notes, so here are the pictures.

### Added

#### ANSi, a fifth family

- Added ANSi, which draws the desktop the way a terminal does: status lines, dock, widgets, notifications, Settings, lock screen and login screen stand on one grid of characters, in the sixteen colours your terminal takes from the wallpaper. It comes with the update ([guide](https://inir.space/docs/ansi/)).
- The board tiles modules over the desktop, on pages you arrange yourself. Any command can become a module, and any desktop widget can show one.
- The command line opens apps, windows, modules, settings and actions, and takes orders such as `timer 10m` or `volume 40`. The leader key writes every action on screen with a letter each.
- Settings opens on a Home about you: your picture and your name in cells, your desktop line by line, your computer, and the year a square at a time.
- Fourteen looks to start from, four wallpaper pickers and four window switchers. Everything works from the keyboard.
- Credit where it is due: [Evoker Shell](https://github.com/Imperiumjervi/evoker-shell), by [@Imperiumjervi](https://github.com/Imperiumjervi), drew a whole Niri desktop in characters first, in pure Rust and under 9 MB. ANSi took the hint and got carried away.

#### iRiS

- Added Album, a second face of iRiS made from your wallpaper or the song that plays (**Style › Design**). Each face keeps its own arrangement, and the original iRiS does not change.
- In Album, Home is the launcher: apps, open windows, wallpapers, your day and recent files on one page. Spotlight stays available.
- Rebuilt widget Edit Mode with a searchable gallery, options beside the widget they change, and Tidy up to line widgets up.
- Added Capsule, a bar layout no longer than what it carries.
- Shelf, Capsule, Pods and Menu bar have five zones, with **Flexible space** to push pieces apart. Pieces can use another icon or your distribution's logo.
- Added **Transparent shell**, **Screen vignette**, battery styles and a choice of what clicking the empty bar opens.

#### NiHiL

- The bar has five zones, flexible spaces, module icons and optional Weather and Notifications keys.
- Added a Weather page to the dashboard. Today can add, edit and remove events with notes.
- Added **Transparent shell** and **Screen vignette**. Control has game mode, the colour picker and the on-screen keyboard.

#### Every family

- Settings opens with every family, drawn. Press a picture to wear it, press its number to change its turn on **Super+Shift+W**. Finding NiHiL is no longer a side quest ([where to look](https://inir.space/docs/panel-families/)).
- **Super+Shift+W** goes round all five families. If you chose your own round, it stays yours.
- Added Now Cards and Recent Cards, two widgets that show media, notifications and files as a deck of cards.
- Glass crossfades to the new wallpaper instead of changing at once ([#398](https://github.com/snowarch/iNiR/pull/398)).
- The recorder in **Super+G** can save the last 30 seconds, and has an advanced provider for replay and streaming with GPU Screen Recorder ([#401](https://github.com/snowarch/iNiR/pull/401)).
- Game mode can keep the screen awake while you play ([#403](https://github.com/snowarch/iNiR/pull/403)).
- Niri settings include the colours of focused and inactive window borders.
- Weather shows the chance of rain.
- Added the Material sound pack ([#370](https://github.com/snowarch/iNiR/pull/370)).
- Rest on a calendar event to read its full title, time, place and notes.

#### Hub

- New widgets: Hydration Tracker ([inir-hub#108](https://github.com/snowarch/inir-hub/pull/108)), Home Workout Tracker ([inir-hub#109](https://github.com/snowarch/inir-hub/pull/109)), Sand Plate ([inir-hub#104](https://github.com/snowarch/inir-hub/pull/104)), Music Speed ([inir-hub#92](https://github.com/snowarch/inir-hub/pull/92)) and iNiR Scope Light ([inir-hub#93](https://github.com/snowarch/inir-hub/pull/93)). Drink water, move, and read your open connections, in that order.
- New for the whole shell: Rest Mode+, an idle screen with lyrics ([inir-hub#81](https://github.com/snowarch/inir-hub/pull/81)), Zen Surface, the shell's glass behind Zen Browser ([inir-hub#106](https://github.com/snowarch/inir-hub/pull/106)), and iNiR Cast, your screen on a TV or another monitor.

### Changed

- Colour changes turn the whole palette at once while text and controls stay sharp and usable.
- Material's power menu is one sheet with every name in sight. Hibernate is offered in every family where the system supports it ([inir-hub#98](https://github.com/snowarch/inir-hub/issues/98)).
- Icon theme lists leave out cursor themes, and icon themes in `~/.icons` and every XDG data path are found ([#417](https://github.com/snowarch/iNiR/pull/417)).
- Application lists and search stay fast with many entries, and closed panels give more memory back.
- iNiR Files speaks every language of the shell, and leaves nothing about an encrypted volume on your system disk: its thumbnails and folder sizes stay in memory while it is unlocked ([inir-files#5](https://github.com/snowarch/inir-files/issues/5)).
- A new install starts on Jupiter as the Juno probe saw it, with Mount Hoverla as the light picture. If you still wear one of the old ones, it stays. iNiR-Walls has 30 new pictures.
- Every shell language is complete, and Simplified Chinese has been reviewed throughout ([#404](https://github.com/snowarch/iNiR/issues/404), [#407](https://github.com/snowarch/iNiR/issues/407), [#414](https://github.com/snowarch/iNiR/issues/414), [inir-hub#91](https://github.com/snowarch/inir-hub/issues/91), [inir-hub#99](https://github.com/snowarch/inir-hub/issues/99), [inir-files#3](https://github.com/snowarch/inir-files/issues/3)).

### Fixed

#### Session and login

- Fixed fingerprint unlocking staying off for the whole session after a timeout, and not working with Linux-PAM 1.6 or newer ([#412](https://github.com/snowarch/iNiR/issues/412), [#379](https://github.com/snowarch/iNiR/issues/379)).
- Fixed the password field missing from the Classic login screen ([#408](https://github.com/snowarch/iNiR/issues/408)).
- The login screen shows PAM prompts while signing in and works with Qt older than 6.10 ([#374](https://github.com/snowarch/iNiR/pull/374), [#375](https://github.com/snowarch/iNiR/pull/375)).
- Fixed the keyboard backlight staying on during sleep ([#399](https://github.com/snowarch/iNiR/issues/399)).
- Signing in without a password no longer creates an encrypted keyring behind your back ([inir-cli#2](https://github.com/snowarch/inir-cli/pull/2)).
- Fixed the session menu opening and closing while its shortcut was held ([#411](https://github.com/snowarch/iNiR/pull/411)).

#### Desktop and wallpaper

- Fixed the flash of blur, or of the previous picture, when the wallpaper changed ([#392](https://github.com/snowarch/iNiR/pull/392), [#397](https://github.com/snowarch/iNiR/pull/397)).
- A video wallpaper follows a picture without a cut, and video decoders load only for videos ([#409](https://github.com/snowarch/iNiR/pull/409)).
- The shell no longer dies at random, most often while ANSi drew its big clock: the runtime ships Qt 6.12.1, which fixes a memory fault of Qt 6.12.0.
- The first video of a session no longer freezes the shell while Qt tries every video decoder on the system ([qs-rs#5](https://github.com/snowarch/qs-rs/issues/5)).
- Fixed terminals keeping old colours, and app colours arriving 10 seconds late after leaving iRiS ([#377](https://github.com/snowarch/iNiR/issues/377), [#389](https://github.com/snowarch/iNiR/issues/389), [#415](https://github.com/snowarch/iNiR/pull/415)).
- Region screenshots no longer capture the focused window translucent ([#387](https://github.com/snowarch/iNiR/issues/387), [#388](https://github.com/snowarch/iNiR/pull/388)).
- Taking a window preview no longer leaves a "screenshot captured" notification ([#373](https://github.com/snowarch/iNiR/pull/373)).
- Starting the session no longer announces that Niri reloaded its configuration ([#410](https://github.com/snowarch/iNiR/pull/410)).
- Monitors with fractional scale can be placed to the left of another ([#400](https://github.com/snowarch/iNiR/issues/400)).
- Night light stays on after the configuration reloads.
- Desktop widgets keep clear of the bar when a screen changes, and one that finds its own spot no longer covers your shortcuts.
- Fixed Niri windows being maximized again when a tiled window opened ([#393](https://github.com/snowarch/iNiR/pull/393)).
- Fixed numbered workspaces on Umbriel 1.1 ([#390](https://github.com/snowarch/iNiR/issues/390)).

#### Sound, network and search

- Per-app volume reaches every stream of the app, and the list stays in place ([#386](https://github.com/snowarch/iNiR/pull/386)).
- Fixed choosing an output not changing WirePlumber's live default ([#384](https://github.com/snowarch/iNiR/pull/384)).
- Sound devices show their name instead of "Unknown" ([#362](https://github.com/snowarch/iNiR/issues/362)).
- EasyEffects 8.3 takes presets, sliders and the 10-band equalizer again ([inir-cli#4](https://github.com/snowarch/inir-cli/issues/4), [inir-cli#5](https://github.com/snowarch/inir-cli/pull/5)).
- YouTube Music shows up as a player while a playlist is on ([#378](https://github.com/snowarch/iNiR/pull/378)), and the overview's Bluetooth key works again ([#383](https://github.com/snowarch/iNiR/pull/383)).
- The Wi-Fi icon follows the live signal ([#394](https://github.com/snowarch/iNiR/pull/394)).
- Lyrics and titles follow the current video when a page changes tracks ([#396](https://github.com/snowarch/iNiR/issues/396)).
- Flatpak apps can save files through iNiR Files' dialog ([inir-files#2](https://github.com/snowarch/inir-files/issues/2)).
- The first window opens in your language instead of flashing English ([#382](https://github.com/snowarch/iNiR/pull/382)), and words that shared one translation for two meanings have their own ([#380](https://github.com/snowarch/iNiR/issues/380)).
- Yazi 26 reads the colours iNiR writes for it ([inir-accel#2](https://github.com/snowarch/inir-accel/pull/2)).
- Settings search finds options by their translated names ([#381](https://github.com/snowarch/iNiR/issues/381)).
- On-screen keyboard keys arrive in the order they were pressed.
- Copying a picture in iNiR Files offers it to other apps as a picture.

#### Families

- Typing in NiHiL's Settings search no longer freezes the page at every letter.
- Trying a family that keeps its own dark or light scheme no longer changes the others: NiHiL left Material, Waffle and ANSi dark behind it.
- NiHiL's power menu has its own blurred surface, and its workspace popup no longer shows as the shell starts ([inir-hub#94](https://github.com/snowarch/inir-hub/issues/94), [inir-hub#96](https://github.com/snowarch/inir-hub/issues/96)).
- Long names no longer overlap in the iRiS power menu ([inir-hub#97](https://github.com/snowarch/inir-hub/issues/97)).
- Fixed iRiS' right sidebar opening and closing in a loop at the screen edge ([inir-hub#89](https://github.com/snowarch/inir-hub/issues/89)).
- Fixed NiHiL's rest screen not showing ([inir-hub#80](https://github.com/snowarch/inir-hub/issues/80)).
- Material's hidden bar and dock no longer leave a blurred strip on Hyprland ([inir-hub#79](https://github.com/snowarch/inir-hub/pull/79)).
- Every greeting changes at the same hours: one surface no longer says good evening while another says good night.
- Calendars start the week on the day you chose, and all-day events stay on their own day.

### Issues / PRs

- Fixed [#362](https://github.com/snowarch/iNiR/issues/362), [#377](https://github.com/snowarch/iNiR/issues/377), [#379](https://github.com/snowarch/iNiR/issues/379), [#380](https://github.com/snowarch/iNiR/issues/380), [#381](https://github.com/snowarch/iNiR/issues/381), [#387](https://github.com/snowarch/iNiR/issues/387), [#389](https://github.com/snowarch/iNiR/issues/389), [#390](https://github.com/snowarch/iNiR/issues/390), [#396](https://github.com/snowarch/iNiR/issues/396), [#399](https://github.com/snowarch/iNiR/issues/399), [#400](https://github.com/snowarch/iNiR/issues/400), [#404](https://github.com/snowarch/iNiR/issues/404), [#407](https://github.com/snowarch/iNiR/issues/407), [#408](https://github.com/snowarch/iNiR/issues/408), [#412](https://github.com/snowarch/iNiR/issues/412), [#414](https://github.com/snowarch/iNiR/issues/414), [inir-hub#80](https://github.com/snowarch/inir-hub/issues/80), [inir-hub#89](https://github.com/snowarch/inir-hub/issues/89), [inir-hub#91](https://github.com/snowarch/inir-hub/issues/91), [inir-hub#94](https://github.com/snowarch/inir-hub/issues/94), [inir-hub#96](https://github.com/snowarch/inir-hub/issues/96), [inir-hub#97](https://github.com/snowarch/inir-hub/issues/97), [inir-hub#98](https://github.com/snowarch/inir-hub/issues/98), [inir-hub#99](https://github.com/snowarch/inir-hub/issues/99), [inir-files#2](https://github.com/snowarch/inir-files/issues/2), [inir-files#3](https://github.com/snowarch/inir-files/issues/3), [inir-files#5](https://github.com/snowarch/inir-files/issues/5), [inir-cli#4](https://github.com/snowarch/inir-cli/issues/4) and [qs-rs#5](https://github.com/snowarch/qs-rs/issues/5).
- Parts: [qs-rs v0.1.23](https://github.com/snowarch/qs-rs/releases/tag/v0.1.23), [inir-accel v0.1.15](https://github.com/snowarch/inir-accel/releases/tag/v0.1.15), [inir-cli v0.2.33](https://github.com/snowarch/inir-cli/releases/tag/v0.2.33) and [inir-files v0.2.9](https://github.com/snowarch/inir-files/releases/tag/v0.2.9).

### Contributors

- Thanks to [@yeggis](https://github.com/yeggis), [@AbddallahRR](https://github.com/AbddallahRR), [@Qiiks](https://github.com/Qiiks), [@xdvi](https://github.com/xdvi), [@alvarossantos](https://github.com/alvarossantos), [@Xar0P](https://github.com/Xar0P), [@aneek0](https://github.com/aneek0), [@Atrocity-Exhibition](https://github.com/Atrocity-Exhibition), [@Amm-ar](https://github.com/Amm-ar), [@cnvuls](https://github.com/cnvuls), [@aclaugusto-ops](https://github.com/aclaugusto-ops) for code in this release.
- Thanks to [@moon-cross](https://github.com/moon-cross), [@LATAR-web](https://github.com/LATAR-web), [@Imperiumjervi](https://github.com/Imperiumjervi), [@Nachtasyl](https://github.com/Nachtasyl), [@alexandermarquesm](https://github.com/alexandermarquesm), [@yimis-source](https://github.com/yimis-source), [@R4E08](https://github.com/R4E08) for Hub contributions.
- Thanks to the issue reporters: [@flykhan](https://github.com/flykhan), [@kichcloud](https://github.com/kichcloud), [@everchosen616](https://github.com/everchosen616), [@Ziragon](https://github.com/Ziragon), [@1g-black](https://github.com/1g-black).

## [3.2.1] - 2026-12-14

### Added

#### Compositors and installation

- Added experimental Jay 1.15.1 support for new and existing installations. Existing configurations are kept. Native gaps, rounded corners and compositor blur are not supported ([setup and limitations](https://inir.space/docs/compositors/#jay-experimental)).
- All families expose Jay display settings: tearing, VRR, resolution, refresh rate, scale and rotation. Unconfirmed display changes revert after 15 seconds.
- Jay supports native windows and per-display workspaces in docks, taskbars and Task View, Alt+Tab and still window previews. Live previews and pins are not supported; integration is experimental.
- Moved installation, update, rollback and repair to native `inir` commands. Existing commands and options stay the same.

#### Desktop and wallpaper

- Added seven wallpaper transitions in every family: Photo Cutout, Crop Relay, Soft Warp, Film Gate, Silk Fold, Glass Tide and Orbit Print. Shader transitions now work with videos and with changes between a picture and a video.
- Browse and download online pictures and video loops in every family's wallpaper picker or the wider gallery. Enable or disable each source individually: Wallhaven, Wikimedia Commons, Konachan, yande.re, Safebooru, Danbooru, MotionBGs, MoeWalls, LiveWallpapers4Free, DesktopHut, Sakugabooru and Commons Video.
- Wallpaper transitions have an Automatic duration that fits each style. The old 800 ms default moves to Automatic; durations you set yourself are kept.
- Added Breeze, which animates Glyph wallpapers over pictures and live video.
- Pointer glyphs have separate switches for artwork, galleries, the lock screen, Settings and the desktop.
- Album covers and pictures can break into dust under the pointer. Off by default.
- Added a capsule shape to the audio visualizer bars.

#### Families

- Early experimental SDDM layout editor for all four families. Drafts leave the active login screen unchanged; applying layouts is opt-in. Not recommended for daily use: real-greeter validation is incomplete. Keep a working theme and recovery method.
- The welcome wizard previews families and desktop layouts, offers installed languages and reduced motion, and keeps the installation wallpaper or lets you choose another. Families can provide their own final step.
- Material's dashboard has adaptive layouts.
- Added a compact Island dashboard to iRiS, with segmented navigation, a stable width and respect for location privacy.
- Added selectable glass finishes to iRiS.
- Added a pure black or soft Black app background to iRiS, independent of the shell's own colours.
- Waffle's Start menu has more layouts.
- NiHiL's dashboard has tabs, and its Settings have a density option.
- NiHiL Settings preview each material and pattern.
- NiHiL has its own Hub page, in a grid or a list, with dependencies, sources and permissions on each item.
- Custom widgets can ask for keyboard focus ([#347](https://github.com/snowarch/iNiR/pull/347)).

#### Hub

- Before updating Hub items, you can review new permissions and network destinations. Other updates continue without waiting.
- Hub item pages link to the author's profile and the item's own support page, from Settings and from `inir hub`.
- Added iNiRPrint, for CUPS printers and SANE scanners, with live status, ink levels and print queues ([inir-hub#64](https://github.com/snowarch/inir-hub/pull/64), [inir-hub#71](https://github.com/snowarch/inir-hub/pull/71)).
- Added iNiR Calendar with year, month, week, day, agenda and task views ([inir-hub#68](https://github.com/snowarch/inir-hub/pull/68), [inir-hub#69](https://github.com/snowarch/inir-hub/pull/69), [inir-hub#72](https://github.com/snowarch/inir-hub/pull/72), [inir-hub#73](https://github.com/snowarch/inir-hub/pull/73)).
- Added the Bluetooth widget, which shows the headset you wear and its battery first ([inir-hub#65](https://github.com/snowarch/inir-hub/pull/65)).
- InirConnect 2.0 adds a NiHiL view, an embedded screen mirror and full KDE Connect support ([inir-hub#56](https://github.com/snowarch/inir-hub/pull/56), [inir-hub#57](https://github.com/snowarch/inir-hub/pull/57), [inir-hub#58](https://github.com/snowarch/inir-hub/pull/58), [inir-hub#70](https://github.com/snowarch/inir-hub/pull/70)).
- rmpc 1.6 can follow the colours of the playing cover and adds layouts and style options ([inir-hub#61](https://github.com/snowarch/inir-hub/pull/61)).

### Changed

#### Desktop and system

- Replaced wf-recorder with GPU Screen Recorder in all families. Setup installs it; recording requires version 5.13.8 or newer and a physical display.
- Notification and session sounds start off, and Orbit is the default sound pack. Existing settings move to this once; a pack you chose yourself, other than Classic, is kept.
- Pointer glyphs and Glyph wallpapers start off. New profiles fade between wallpapers.
- Launcher search ranks app names, desktop IDs and commands ahead of fuzzy matches. Ordinary app searches no longer show calculator results ([#371](https://github.com/snowarch/iNiR/issues/371)).

#### Families

- Settings in every family show widgets, themes and choices as small previews of the result.
- iRiS Prism Settings follow the wallpaper and the light or dark scheme. The sidebar is grouped into chapters and lists daily pages first.
- Prism’s Applications button uses a luminous constellation that follows the palette and responds to pointer movement when Glyph is enabled.
- iRiS starts with a material coloured by the wallpaper. Prism previews and preset cards follow the active scheme.
- Waffle's Settings use lighter grouped surfaces with live colours. Its Start menu and Task View are rebuilt on the same controls.
- New Waffle installs dock the taskbar and use the sail and upper clock. Existing settings are kept.
- Material's default dashboard groups calendar and GitHub, media and tasks, and system information into three columns. Custom layouts are kept.
- Material and Waffle release closed panels when memory runs low and keep them ready otherwise.
- NiHiL restarts its version numbers at 1.4.0. Installed copies update normally.

#### Wallpaper and defaults

- Wallpaper previews wait until you stop on a picture before changing the desktop. Videos wait longer than stills. Cinematic shaders and manual durations keep their full timing.
- Fresh installations use a new illustration from iNiR-Walls. Existing wallpapers are kept.
- Decorative empty states in Material, Waffle and NiHiL are optional.

### Fixed

#### Desktop and wallpaper

- Fixed the bar, dock and Waffle taskbar briefly showing twice when the wallpaper changed ([#372](https://github.com/snowarch/iNiR/issues/372)).
- Fixed overlapping palette changes when the wallpaper or theme changed quickly ([#353](https://github.com/snowarch/iNiR/issues/353)).
- Fixed neutral live wallpapers taking on a false colour with Glyph at high vividness.
- Fixed the outgoing video disappearing before the next picture was ready, including with transitions off.
- Fixed the selected wallpaper preview jumping while moving past a video in the iRiS picker.
- Fixed the iRiS wallpaper picker cutting off its toolbar on narrow screens ([#339](https://github.com/snowarch/iNiR/issues/339)).
- Fixed light presets opening the welcome wizard and Settings in the dark scheme.
- Fixed low-contrast text on some theme presets.
- Applications follow the active NiHiL palette, and the iRiS Island stays clear of the wallpaper picker.
- Fixed the desktop selection staying on a display after it was disconnected.

#### Session and system

- Fixed the lock screen failing to unlock after waking from suspend when the authentication conversation was interrupted ([#349](https://github.com/snowarch/iNiR/issues/349)).
- Fixed system password prompts ignoring PAM prompts and choosing an identity the authority did not offer ([#349](https://github.com/snowarch/iNiR/issues/349)).
- Fixed the network piece following an unused wired profile instead of the active connection, showing no signal at full strength and asking for a password for saved Wi-Fi ([#366](https://github.com/snowarch/iNiR/issues/366), [#367](https://github.com/snowarch/iNiR/issues/367), [#368](https://github.com/snowarch/iNiR/issues/368)).
- Fixed Umbriel's focus-follows-pointer setting staying on click focus ([#355](https://github.com/snowarch/iNiR/issues/355)).
- Fixed Umbriel actions reaching stale windows and focus moving to the wrong display.
- Fixed volume changes going to the wrong device after switching audio outputs.
- Fixed cameras plugged in after login not showing in the privacy indicator.
- Fixed autostart ignoring a custom XDG config directory.
- Fixed the fonts that iNiR installs being missing until after the first login.
- Fixed the frame limiter and game monitor reading only one MangoHud configuration. They now follow the session, standard and Goverlay configurations.
- Updates stop when local changes cannot be saved, instead of overwriting them.
- Rollback restores complete snapshots, and updates check runit activation.
- Fixed updates removing inactive components and designs you installed yourself.
- Fixed frame resumption when layers reappear in QS-RS. NVIDIA Pascal Overview with driver 580xx remains unverified on that hardware ([#369](https://github.com/snowarch/iNiR/issues/369)).

#### Families

- Fixed the iRiS media notice naming the previous player after another one resumed ([#340](https://github.com/snowarch/iNiR/issues/340)).
- Fixed the iRiS anime tab freezing on remote covers. Covers are now decoded with size and time limits ([#352](https://github.com/snowarch/iNiR/issues/352)).
- Fixed floating windows missing from workspace cards ([#351](https://github.com/snowarch/iNiR/issues/351)).
- Added power actions to the iRiS desktop menu. Custom and empty menus are kept ([#357](https://github.com/snowarch/iNiR/issues/357)).
- Gave the iRiS Control Center a distinct default icon. Custom icons are kept ([#365](https://github.com/snowarch/iNiR/issues/365)).
- Fixed the open iRiS Island covering the dock, and the Island and wallpaper picker overlapping.
- Fixed Material menus closing before the pointer left them, and the right sidebar not scrolling when it did not fit.
- Fixed Material tray menus not closing on Niri.
- Fixed the add and edit buttons covering task actions in Material's dashboard.
- Fixed Waffle's Notification Center not fitting small screens and tray menus not taking keyboard focus.
- Fixed custom themes being lost when saving or migrating them was interrupted.
- Fixed keyboard focus leaving the focused item in Settings and Edit Mode.
- Fixed weather readings showing -0 or undefined.

### Issues / PRs

- Fixed [#339](https://github.com/snowarch/iNiR/issues/339), [#340](https://github.com/snowarch/iNiR/issues/340), [#349](https://github.com/snowarch/iNiR/issues/349), [#351](https://github.com/snowarch/iNiR/issues/351), [#352](https://github.com/snowarch/iNiR/issues/352), [#353](https://github.com/snowarch/iNiR/issues/353), [#355](https://github.com/snowarch/iNiR/issues/355), [#357](https://github.com/snowarch/iNiR/issues/357), [#365](https://github.com/snowarch/iNiR/issues/365), [#366](https://github.com/snowarch/iNiR/issues/366), [#367](https://github.com/snowarch/iNiR/issues/367), [#368](https://github.com/snowarch/iNiR/issues/368), [#371](https://github.com/snowarch/iNiR/issues/371), [#372](https://github.com/snowarch/iNiR/issues/372).
- Still awaiting verification on NVIDIA Pascal with driver 580xx: [#369](https://github.com/snowarch/iNiR/issues/369). Reports [#356](https://github.com/snowarch/iNiR/issues/356), [#358](https://github.com/snowarch/iNiR/issues/358) and [#362](https://github.com/snowarch/iNiR/issues/362) remain open pending further information.
- Parts: [qs-rs v0.1.20](https://github.com/snowarch/qs-rs/releases/tag/v0.1.20), [inir-accel v0.1.11](https://github.com/snowarch/inir-accel/releases/tag/v0.1.11), [inir-cli v0.2.26](https://github.com/snowarch/inir-cli/releases/tag/v0.2.26) and [inir-files v0.2.5](https://github.com/snowarch/inir-files/releases/tag/v0.2.5). Family changes require the corresponding [Hub](https://inir.space/hub) updates: Material 2.36.36, iRiS 2.33.177, Waffle 2.34.52, NiHiL 1.4.4 and Prism 1.1.3.

### Contributors

- Thanks to [@Thethys84](https://github.com/Thethys84) for keyboard focus in custom widgets.
- Thanks to [@LATAR-web](https://github.com/LATAR-web), [@lothesito](https://github.com/lothesito), [@Imperiumjervi](https://github.com/Imperiumjervi) and [@kaz-py](https://github.com/kaz-py) for Hub contributions.
- Thanks to the issue reporters: [@Rawnak0001](https://github.com/Rawnak0001), [@n0xght](https://github.com/n0xght), [@WynnCr](https://github.com/WynnCr), [@emuwar-alt](https://github.com/emuwar-alt), [@TildeEthDoUsPart](https://github.com/TildeEthDoUsPart), [@kichcloud](https://github.com/kichcloud), [@Qiiks](https://github.com/Qiiks), [@tflori](https://github.com/tflori), [@everchosen616](https://github.com/everchosen616), [@Chibisueru](https://github.com/Chibisueru).

## [3.2.0] - 2026-12-05

### Added

#### Families

- Added NiHiL, a fourth family with a glass bar that can float or sit flush on any edge. Its dashboard opens beside the bar and holds Apps, Control, Today, Media, Focus, Clipboard and Wallpapers. NiHiL has its own Settings, dock, lock screen, power selector and four starting layouts.
- The welcome wizard offers NiHiL and lets you choose its bar edge and style.
- Added in-place bar arranging to iRiS. In Customize, tap a piece to add or remove it and drag it along the bar to move it.
- Added an iRiS bar piece with upload and download rates.
- Added a visualizer behind the full-width iRiS bar.
- Added a per-widget toolbar to Waffle's desktop Edit Mode with size, background, options, lock and put back.
- Added an edge light around glass surfaces in Material under Settings › Effects › Edge light.
- Material can frost the wallpaper behind desktop widgets.
- Added reset controls for individual settings in Material and iRiS, including lists.
- Added a Framed layout to Material.
- Added a retractable notch dock to Material.
- Added a vertical M3 bar to Material.
- Added notification banner positions to iRiS.
- Added auto-hide for iRiS bubbles. They stay visible on empty workspaces ([inir-hub#10](https://github.com/snowarch/inir-hub/issues/10)).
- Added per-display widget placement in the iRiS gallery ([inir-hub#9](https://github.com/snowarch/inir-hub/issues/9)).
- Added an interactive keyboard and shortcut editor to iRiS Settings on Niri and Umbriel.
- Added synced lyrics to the Material and Waffle lock screens. Off by default ([#307](https://github.com/snowarch/iNiR/issues/307)).
- Added a Waffle login theme.
- The Automatic setting selects the login theme for the active family ([#333](https://github.com/snowarch/iNiR/issues/333)).

#### Desktop and Settings

- Added a shared Edit Mode panel in Material and iRiS. Arrange bars, docks and widgets in place, preview wallpapers and undo changes before applying them.
- Added the Liquid surface style alongside Solid and Glass in Material, iRiS and Waffle.
- Added Network, Storage, Workspaces, Countdown and poster clock widgets. The Workspaces widget requires Niri.
- Added per-app window rules to Material and iRiS Settings on Niri and Umbriel.
- Added live VRR and HDR capability information to display settings.
- Brightness controls follow the monitor on supported displays.
- Added a welcome wizard on first login.
- Added a rest screen after two minutes of idle time. You can turn it off in Settings.
- Added six sound packs and per-event sound selection. Custom packs can be installed in `~/.local/share/inir/sounds`.
- Added a shared wallpaper browser with folders, pinned locations, history and Wallhaven safe search.
- Added focused-window and focused-display capture to the screenshot tool.
- Added a scroll-wheel shortcut to adjust the Pomodoro duration while the timer is idle.
- Added the option to swap accent and tertiary colors in Material, iRiS and Waffle.

#### Installation and compositors

- Added experimental Hyprland support for 0.55 or newer with Lua configuration. Includes compositor settings in Material, iRiS and Waffle. Tested in a 0.57 nest; first login without an existing Hyprland configuration is not yet verified on real hardware ([#344](https://github.com/snowarch/iNiR/issues/344), [setup and limitations](https://inir.space/docs/compositors/#hyprland)).
- Added AerynOS installation and updates through `moss`. Setup builds dependencies that AerynOS does not package yet.
- Added Umbriel and its screen-sharing portal to setup on Debian trixie and sid, Ubuntu 26.04 and 26.10, and Void. Setup builds both on Void and AerynOS.
- Added `inir channel` to switch between stable and prerelease. `inir rollback` can undo the switch.
- The Hub catalogue follows the selected channel.
- Added iNiR Files to setup and updates. It includes tabs, Open as Administrator, LocalSend and a file chooser for other apps ([inir-files v0.2.1](https://github.com/snowarch/inir-files/releases/tag/v0.2.1)).

#### Hub

- Added InirConnect, Video Editor, rmpc, Display Projection, Ink Notes and Presets ([inir-hub#23](https://github.com/snowarch/inir-hub/pull/23), [inir-hub#32](https://github.com/snowarch/inir-hub/pull/32), [inir-hub#39](https://github.com/snowarch/inir-hub/pull/39), [inir-hub#41](https://github.com/snowarch/inir-hub/pull/41), [inir-hub#47](https://github.com/snowarch/inir-hub/pull/47), [inir-hub#49](https://github.com/snowarch/inir-hub/pull/49)).
- Added Vinyl Player, Image Wheel and Dev Stats ([inir-hub#52](https://github.com/snowarch/inir-hub/pull/52), [inir-hub#53](https://github.com/snowarch/inir-hub/pull/53), [inir-hub#28](https://github.com/snowarch/inir-hub/pull/28)).
- Added InirCam for RTSP and ONVIF cameras, with a desktop card, NVR import and a camera list ([inir-hub#7](https://github.com/snowarch/inir-hub/pull/7), [inir-hub#26](https://github.com/snowarch/inir-hub/pull/26), [inir-hub#35](https://github.com/snowarch/inir-hub/pull/35), [inir-hub#38](https://github.com/snowarch/inir-hub/pull/38)).
- Added custom sources, subtitle selection, watch history, upcoming episodes and Classic, Folio and Prism layouts to Media Corner ([inir-hub#14](https://github.com/snowarch/inir-hub/pull/14), [inir-hub#18](https://github.com/snowarch/inir-hub/pull/18), [inir-hub#19](https://github.com/snowarch/inir-hub/pull/19), [inir-hub#20](https://github.com/snowarch/inir-hub/pull/20), [inir-hub#21](https://github.com/snowarch/inir-hub/pull/21)).

### Changed

- Waffle's Start menu shows open apps, pins and an alphabetical app list.
- Waffle's taskbar floats by default.
- Waffle Settings now has an address bar with the path, history and search. Each group opens on a grid of its pages.
- Updated Waffle's Action Center, notifications, volume and brightness popups, power menu, Task View, Alt+Tab, clipboard, widgets and lock screen.
- Reorganized iRiS Prism Settings into pages with live previews and a sidebar index. Moved bubble and surface options to their own pages, and made the sidebar sections consistent with Classic and Folio.
- Removed the Low and Deep Island Rise options from the iRiS shelf. The Island sits flush with the shelf, and existing settings move to that look.
- Clicking a notification now runs its default action, opens its app window or launches the app, in that order. Notifications use the sending app's icon.
- Now Playing and media cards let you switch players.
- Lyrics adapt to the available space.
- Desktop widget faces now share opacity and dimming controls.
- Desktop widgets can use a face from another installed family.
- Settings can open inside the shell.
- Panels and popups load on first use.
- The runtime uses fewer threads ([qs-rs v0.1.14](https://github.com/snowarch/qs-rs/releases/tag/v0.1.14)).
- Reduced wallpaper decoding and JPEG thumbnail generation work ([inir-accel v0.1.4](https://github.com/snowarch/inir-accel/releases/tag/v0.1.4)).
- Material's resource readouts and iRiS system meters pause sampling when covered by a fullscreen window.
- The family picker now lists all installed families.
- App theming now applies fonts, sizes and corners as well as colors where supported.
- OpenCode Zen and Cerebras now require a user-provided key. Their previous keyless setup no longer works.
- The Hub now installs only the families and items you select. The first update from 3.0.0 through 3.1.1 removes inactive components and designs, including ones you might have installed yourself. Saved settings are kept if you reinstall them.

### Fixed

- Fixed shell panels keeping keyboard focus when a system password prompt opened ([#336](https://github.com/snowarch/iNiR/issues/336)).
- Fixed wallpaper selections being lost when the wallpaper service stopped responding, and paths containing `#`, `%` or `?` failing to open.
- Fixed the wallpaper changing when entering Game Mode or leaving fullscreen.
- Fixed Game Mode not restoring your Niri animation settings.
- Fixed panels, bars and the Island staying hidden after reloading under a fullscreen window.
- Fixed open panels and family watchers sticking around after switching families.
- Fixed Escape leaving iRiS overlays open or Waffle panels holding keyboard focus after closing.
- Fixed gaps in the area that reveals the hidden iRiS Island ([inir-hub#12](https://github.com/snowarch/inir-hub/issues/12), [inir-hub#13](https://github.com/snowarch/inir-hub/issues/13)).
- Fixed the iRiS Island hiding while its tray menu was open ([#343](https://github.com/snowarch/iNiR/issues/343)).
- Fixed the iRiS Island page growing from the screen edge in a floating shelf.
- Clicking beside the iRiS Island page closes it.
- Fixed Waffle's quick settings resizing on their last page.
- Fixed Waffle's Notification Center leaving an empty panel when the calendar was collapsed.
- Fixed widgets losing their assigned display when another widget was toggled ([#332](https://github.com/snowarch/iNiR/pull/332)).
- Fixed flicker when entering widget Edit Mode.
- Fixed Umbriel display settings not identifying per-display window sizes. Vertically stacked workspaces now show height instead of width.
- Fixed missing SDDM assets on NixOS ([#341](https://github.com/snowarch/iNiR/pull/341)).
- Fixed a Home Manager module conflict on NixOS ([#341](https://github.com/snowarch/iNiR/pull/341)).
- Nix packages include the pinned parts unless overridden.
- Fixed Qt apps ignoring the selected palette and some apps being themed with their switches off ([#309](https://github.com/snowarch/iNiR/pull/309)).
- Fixed tray menus failing to open when one tray app did not respond ([qs-rs#2](https://github.com/snowarch/qs-rs/pull/2), [qs-rs#1](https://github.com/snowarch/qs-rs/issues/1)).
- Fixed shell commands interpreting text from sources such as clipboard entries and wallpaper filenames instead of passing it as data.
- Fixed missing setup dependencies on Debian, Ubuntu, Fedora, AerynOS and Void. Setup now reports a failed iNiR Files installation instead of continuing as if it succeeded.
- Fixed search not finding accented names when typed without accents.
- Fixed OpenCode Go models failing with HTTP 400 `MissingSessionID` in the AI chat ([#346](https://github.com/snowarch/iNiR/pull/346)).
- Fixed untranslated Settings strings, shortcut labels, and day and month names.
- Completed the Greenlandic translation.
- Corrected the Japanese label for perceived temperature ([#345](https://github.com/snowarch/iNiR/pull/345)).
- The shortcut sheet now uses the same key names as Settings.

### Issues / PRs

- Fixed [#307](https://github.com/snowarch/iNiR/issues/307), [#333](https://github.com/snowarch/iNiR/issues/333), [#336](https://github.com/snowarch/iNiR/issues/336), [#343](https://github.com/snowarch/iNiR/issues/343), [inir-hub#12](https://github.com/snowarch/inir-hub/issues/12) and [inir-hub#13](https://github.com/snowarch/inir-hub/issues/13).
- Parts: [qs-rs v0.1.15](https://github.com/snowarch/qs-rs/releases/tag/v0.1.15), [inir-accel v0.1.6](https://github.com/snowarch/inir-accel/releases/tag/v0.1.6), [inir-cli v0.2.22](https://github.com/snowarch/inir-cli/releases/tag/v0.2.22) and [inir-files v0.2.2](https://github.com/snowarch/inir-files/releases/tag/v0.2.2). Family changes require the corresponding [Hub](https://inir.space/hub) updates.

### Contributors

Thanks to [@Turxx](https://github.com/Turxx), [@NVitschDEV](https://github.com/NVitschDEV), [@ReLyf47](https://github.com/ReLyf47), [@tempestian](https://github.com/tempestian), [@jturbide](https://github.com/jturbide), [@Xar0P](https://github.com/Xar0P), [@Akemastico](https://github.com/Akemastico) [@T4ko0522](https://github.com/T4ko0522) and [@erguxx](https://github.com/erguxx) for reports and fixes; to [@LATAR-web](https://github.com/LATAR-web), [@Nachtasyl](https://github.com/Nachtasyl), [@Imperiumjervi](https://github.com/Imperiumjervi), [@kaz-py](https://github.com/kaz-py), [@lukatedev](https://github.com/lukatedev), [@Neim87](https://github.com/Neim87) and [@yukazakiri](https://github.com/yukazakiri) for Hub contributions; and to Raell Tech for [feedback on Umbriel and iRiS Settings](https://www.youtube.com/watch?v=dMohbClsK8Q).

## [3.1.1] - 2026-11-13

Floating tools rebuilt as a bench with a clock, a timer and your network, live windows and pins on Umbriel, pickers in your own colours, and an update that undoes itself whole when the new version won't start.

### Added
- **Floating tools, rebuilt**: **Super+G** opens a bench over your game or video. Tools sit in groups on a strip, snap to the screen's edges and to each other, and **Arrange** lays every open one side by side. A pinned tool stays on screen when the bench closes, as a quiet readout with the plate you pick, clickable or letting clicks through to the game. Three new tools: **Clock** (large figures or a dial), **Timer** (timer, stopwatch with laps and focus sessions) and **Network** (latency, jitter, lost replies and traffic). Clearing your notifications there can be undone, and the floating image opens at a size that fits the screen. Set it up in Material's **Settings › Panels › Floating tools**, iRiS's **Settings › Gaming & Fullscreen › Floating tools** or Waffle's **Settings › Interface › Floating tools** ([Floating tools](docs/FLOATING_TOOLS.md); Material 2.36.2, iRiS 2.33.86, Waffle 2.34.16 from the Hub).
- **Live windows on Umbriel**: window previews in the Overview, Orbit and Task View, and live pins, now stream under Umbriel as they do under Niri (qs-rs 0.1.7).
- **Hub widgets in Material's sidebars**: a widget from the Hub can sit as a card in the left sidebar's Widgets column or as a tab in the right one (**Settings › Sidebars**). The Countdown is the first (Countdown 1.1.0, Material 2.36.0 from the Hub).
- **iNiR Docker in the Hub**: your containers on the desktop in three layouts, with live CPU and memory, start, stop and logs, and sliders for their RAM and CPU limits, by [@yukazakiri](https://github.com/yukazakiri) (iNiR Docker 0.6.0 from the Hub, snowarch/inir-hub#6).

### Changed
- **Live pins take a whole window**: picking a pin starts on the whole window, and a drag keeps only a part of it. The card's buttons and its resize grip stay put when the pointer comes near, and it keeps the live shape inside its box. Waffle shows pins on the desktop too. On Niri, a pin of a window on another workspace refreshes about once a second, and the picker says so: Niri draws hidden windows that slowly ([niri-wm/niri#2609](https://github.com/niri-wm/niri/issues/2609)).
- **Pickers in your colours**: choosing a file, a folder, a picture or a colour opens the shell's own sheet in your theme in every family, instead of a white window, and the screen colour picker works on Niri (Material 2.36.1, iRiS 2.33.85, Waffle 2.34.15 from the Hub).
- **Timers pause and come back**: a timer can be paused, and stopping one can be undone; a paused timer keeps its time across restarts. On the iRiS Island a right click stops a timer, a middle click pauses it, the open Island has pause and stop, and the time reads whole (iRiS 2.33.86 from the Hub).
- **The wallpaper starts without dim**: the wallpaper and the backdrop no longer start darkened; a dim you set stays as it is.
- **YT Music keeps its data apart**: your queue, playlists, liked songs, searches, profile and where you left off move out of the config into a file of their own at the next start, so nothing rewrites your config while music plays.
- **Material's left sidebar breathes**: its widgets sit 24 px apart instead of 8, also in configs that kept the old spacing untouched, and a card with nothing to show (weather offline, no wallpapers) no longer leaves an empty block (Material 2.36.2 from the Hub).

### Fixed
- **A failed update undoes itself whole**: when a new version didn't start, the rollback put the old shell back but left the new families and recorded the update as done, so `inir update` said "Already up to date", iRiS failed to load and `inir doctor` kept warning about a missing file manifest. The rollback now takes back the version, the families and the manifest together, and a desktop left that way updates again with this release (#331).
- **Text fields' right-click menu**: it opens in the family's look, inside the panel, instead of a white menu outside it that made a sidebar close under the pointer (Material 2.36.2, iRiS 2.33.86, Waffle 2.34.16 from the Hub).
- **Docks no longer blink when a window opens**: the list of open apps emptied for a tenth of a second at each new window; the iRiS dock now slides its icons into place (iRiS 2.33.86 from the Hub).
- **Live previews keep playing when focus moves**: tiles in the Overview, Orbit and Task View were rebuilt at each focus change and lost their live picture (iRiS 2.33.86, Waffle 2.34.16 from the Hub).
- **Large account pictures**: a picture over 1 MB, or a WebP or AVIF, chosen as your avatar is made a PNG the login screen can read, instead of being refused.
- **Updates with a large config**: past 128 KB of config, an update skipped qs-rs and the helpers without a word; it no longer does, and setup and the `inir` command install and build where `/tmp` can't run programs.
- **Lists you chose are kept**: the screens picked for the bar, the dock and the Island, the modules and actions of Orbit's shelf and the blocks of the Island's player page were saved but ignored, and the shell kept its defaults; Material's Settings showed the defaults in those editors too (Material 2.36.2, iRiS 2.33.86, Waffle 2.34.16 from the Hub).
- **iRiS bubbles off a screen leave it free**: a screen where the bubbles are turned off kept their strip and its reserved space, and panels, menus, notices and the on-screen keyboard still stepped around it ([snowarch/inir-hub#8](https://github.com/snowarch/inir-hub/issues/8), iRiS 2.33.86 from the Hub).
- **Hub widget commands after a reload**: `inir radio toggle` and other widget commands keep reaching the widget after the shell reloads (Radio 2.3.1 from the Hub).

### Issues / PRs
- Fixed [#331](https://github.com/snowarch/iNiR/issues/331) and [snowarch/inir-hub#8](https://github.com/snowarch/inir-hub/issues/8).
- Included contributions from [snowarch/inir-hub#6](https://github.com/snowarch/inir-hub/pull/6) and [snowarch/inir-cli#1](https://github.com/snowarch/inir-cli/pull/1).
- Parts: [qs-rs 0.1.7](https://github.com/snowarch/qs-rs/releases/tag/v0.1.7), [inir-cli 0.2.13](https://github.com/snowarch/inir-cli/releases/tag/v0.2.13) and [0.2.14](https://github.com/snowarch/inir-cli/releases/tag/v0.2.14); Material 2.36.2, iRiS 2.33.86, Waffle 2.34.16, Countdown 1.1.0, Radio 2.3.1 and iNiR Docker 0.6.0 from the [Hub](https://inir.space/hub).

### Contributors
Thanks to [@yukazakiri](https://github.com/yukazakiri) for the iNiR Docker widget, and to [@anseriformas](https://github.com/anseriformas) and [@Xar0P](https://github.com/Xar0P) for the reports behind the update and bubbles fixes.

## [3.1.0] - 2026-11-12

The wallpaper drawn as glyphs, Settings that follow Umbriel, a new iNiR mark, and a first install that asks where iNiR runs.

### Added
- **Glyph wallpaper**: the wallpaper (picture, GIF or video), a word of yours or one of nine built-in subjects drawn as glowing characters that follow light and edges. Sixteen looks (Signal, Theme, Terminal, Matrix, Amber CRT, Blueprint, Halftone, Blocks, Vapor, Glitch, Prism, Thermal, Gold, Kaleido, Newsprint, Typewriter), each one adjustable: character set, size, palette, glow, scanlines, grain, curve, mirror, motion; out of the box they are small and crisp, with a light digit rain, and each new picture is typed in row by row. Clocks and widgets over it stay readable. Off by default: **Settings › Wallpaper › Draw the wallpaper as glyphs** in Material, iRiS and Waffle, or the glyph switch in the wallpaper picker's head. Light to run: a video under it is decoded only as large and as often as the characters read it, and stops when a word or a subject is drawn instead. A still picture is alive: it sways slowly, breathes rings of light and shimmers, and stops while the desktop is covered, locked, in a game or saving battery; the Overview's backdrop wears it too. Colours are picked from swatches and **Restore defaults** brings everything back. The **Afterglyph** widget in the Hub draws what is playing, a picture, a word or a subject the same way, at any size you drag it to. A port of [Afterglyph](https://github.com/winchxyz/afterglyph) by winchxyz (MIT).
- **iRiS Settings follow your compositor**: under Niri they show what Niri does; under Umbriel they get their own pages: layouts drawn as pictures, tabs, title bars, compositor blur, effects you press on a drawn desk, hot corners, HDR and colour depth. On a display, drag your screens to where they stand and pick a scale from miniatures of your own screen; a display change can be kept or undone within 15 seconds ([Compositors](docs/COMPOSITORS.md), iRiS 2.33.66 from the Hub).
- **Do Not Disturb shows on the Island**: a small moon rests on the iRiS Island while Do Not Disturb is on, in every layout, so nobody spends days without notifications unaware (iRiS 2.33.75 from the Hub).
- **Workspaces and window width per screen on Umbriel**: **iRiS Settings › Umbriel › Displays › Workspaces** draws each screen's workspaces: press how many it keeps, as needed or fixed, stacked or side by side, looping or not; new windows open at the width you pick from drawn screens, for all screens or one. Displays also gets direct scanout, the curve ordinary colours follow with HDR on, and sharp older apps on a scaled screen (iRiS 2.33.75 from the Hub).
- **Material Settings on Umbriel**: Material shows **Settings › Umbriel** when you run Umbriel: screens, workspaces per screen, layouts, borders, tabs, title bars, glass, movement, keyboard, mouse, pointer and hot corners, with Material's own controls (Material 2.35.10 from the Hub).
- **More of Umbriel in Settings**: free space at each screen edge, dialogs that stay with their window, apps opening maximized, the shortcuts sheet at login; and, only on machines that have them, the screen a drawing tablet or touch screen belongs to, the laptop screen off with the lid closed, and the NVIDIA sync option (iRiS and Material).
- **Umbriel's scratchpad in every family**: on Umbriel, an app's menu in the Material dock and bar, the iRiS dock and the Waffle taskbar sends its window to the scratchpad or back to its workspace; a hidden one stays in the dock and a click brings it over the workspace in front. `inir scratchpad toggle|send|restore|list`, and Mod+` still shows it.
- **Hub components open from the app launcher**: a component with a window of its own is listed by its name in every family's launcher and opens with a click.
- **One key for an Island page**: `inir iris togglePage desktop` (or media, calendar, weather...) opens the Island on that page and closes it when it already shows, for a single keybind (iRiS 2.33.84 from the Hub).

### Changed
- **A new iNiR mark**: one strip folded into an N whose last leg is the i, like Niri's endless row of columns. In each family's About and the welcome it takes your scheme's colours, light or dark; the app icon and the site wear it too.
- **A miss sounds like iNiR**: a search that finds nothing or a mistyped password sometimes answers in a line of its own instead of the plain one, in every family.
- **Widgets share one palette**: every iRiS widget takes its colours from the same hues the widget palette picks (wallpaper, system, spectrum or mono) and your highlight; the player no longer wears its cover's colour, and notes, battery, photo, Screen Time, timers and weather no longer bring hues of their own (iRiS 2.33.79 from the Hub).
- **Glass you can tune**: **Glass blur** in iRiS Settings › Desktop › Widgets sets how much the glass behind every widget frosts the wallpaper; in Material each widget's Look page has **Blur strength** under its blur switch.
- **Live wallpapers rest while hidden, in every family**: videos, GIFs and the glyph wallpaper stop behind a fullscreen app or when windows cover the screen, now also under one large floating window; **Settings › Wallpaper › Pause** chooses never, behind fullscreen or when covered (the default) in Material and Waffle too, as in iRiS (Material 2.35.11, Waffle 2.34.11 from the Hub).
- **Video wallpapers loop without a cut**: a little before the end the video blends into its own beginning, so a live wallpaper never jumps back to the start (clips of six seconds or longer, in every family).
- **Hub widgets wear iRiS's widget designs**: a hub widget on the desktop can be drawn in each design of the family (iRiS, Prism) on the glass and blur every built-in widget shares, instead of a card of its own. The Radio is the first: iRiS, Prism or Material in three sizes, picked on its Look page (Radio 2.3.0 from the Hub).
- **Hub widgets get real options**: a widget's `widget.json` can list `options` with pages, conditions, colour swatches, a file or folder chooser and its sizes, drawn like the built-in widgets' in every family, with **Restore defaults**; nobody types a path or a colour code.
- **One place for your compositor in iRiS Settings**: screens, layout, windows, glass and effects, movement, keyboard and mouse now sit together in one group of the sidebar named for the compositor you run (Niri or Umbriel), each on its own page, instead of spread across Windows, Display and Keyboard & Mouse. Nothing changes value; a page shows only what your compositor and your machine can do (iRiS 2.33.74 from the Hub).
- **Another shell can stay**: setup no longer removes Noctalia, DankMaterialShell, Caelestia or BMS. It offers to (default: keep), `-y` keeps them, and with Umbriel installed iNiR defaults to Niri alone, so each shell keeps its own session.
- **When GitHub is down, iNiR says so**: setup, `inir update`, `inir doctor`, the Hub and the update check name the server that isn't answering (a 504 and the like), with GitHub's status page, instead of red lines that read as iNiR broken. Nothing changes on your system; try again in a while.

### Fixed
- **Hub widgets answer keybinds**: `inir radio toggle` and any hub widget's own command reach the running shell, and a widget can keep its commands alive with none of its faces on screen.
- **Covers follow the player at once**: switching players or tracks shows a cover already seen without waiting, a player with no cover of its own no longer keeps the last one's (a browser page's picture under a radio), and a radio station shows its logo.
- **Live streams have no timeline to slide**: a radio or a live video no longer shows a bar that runs back and forth as the player buffers; every player, the lock and the desktop widget say Live over a full line, with nothing to seek.
- **A radio shows in the player from its first second**: a station played through mpv was left out of every player when it started with little buffered, and never came back.
- **Hub widgets speak your language**: a widget's own `translations/` folder is read like a plugin's, so its text follows the shell's language instead of staying in English.
- **Menus match the panel they open from**: a dock or bar menu takes that panel’s colour and translucency instead of a solid tint, its wallpaper glass shows the wallpaper under it, and it blurs wherever the panel blurs.
- **Menus on Umbriel without a blurred box**: Material and Waffle menus no longer sit on a square of blur bigger than the menu; menus blur only with iRiS's compositor glass, shaped like the menu.
- **A first install asks what goes in**: the install command from the README set up Niri on a new machine without asking; it now opens one short list where you tick where iNiR runs (Niri, or Umbriel too), the login screen and extras. On Fedora, Umbriel comes from Terra, which setup adds when it is missing.
- **The keys over a widget answer after you move it**: in edit mode, the size and options keys that appear over a widget kept taking clicks where the widget used to be; they follow it now, in iRiS and Material (iRiS 2.33.84, Material 2.35.15 from the Hub).
- **Hub widgets in the edit shelf**: they sit in their own aisle (Radio under Media) and search finds them by what they do (Material 2.35.14, iRiS 2.33.82 from the Hub).
- **Prism Settings reopens where you left it**: closing Settings on a long page (Glyph art, under Desktop) no longer brings it back on that page's first group (iRiS 2.33.82 from the Hub).
- **Settings no longer freeze the shell**: picking the widgets' material, a Style or a Design, or switching between Prism, AIRISU and iRiS stopped the whole shell for one or two seconds; it now applies at once (iRiS 2.33.79 from the Hub).
- **Widget options that did nothing**: under Prism, the world clock's names and offsets, uptime's start, the date's day of the year, the news' source and time, the agenda's grouping and places, and the month's week start and neighbouring days now change the widget; the month's day names no longer stand a day off its dates. Rows a widget can't use hide (Outline under Prism, which draws its own edge), **Rest when paused** shows what the player really does, and an **On the frame** row that changed nothing is gone.
- **Widget looks in Material**: **Background strength** now reaches a solid plate at 100 % (past 17 % it changed nothing) and sets how deep the glass is tinted in Aurora and Angel; **Blur background** shows only in the styles that have glass. The world clock's **Time difference**, the date's **Day of the year** and the user card's **Computer name** now change the widget in every layout that draws them, and the Controls widget lists its tiles only with the iRiS face that draws them (Material 2.35.13, iRiS 2.33.80 from the Hub).
- **Recording a region on a second monitor or a scaled screen**: the video caught another part of the desktop; it now records what you selected (thanks NsCrosu, #304).
- **Waffle's taskbar ignored every click** after some starts and reloads; it answers from the first moment (thanks skrblk, #317; Waffle 2.34.11 from the Hub).
- **Material widgets wear the plates that fit them**: the world clock with one city no longer draws a card inside its plate, and the timers stand on their own card again, as before 3.0.
- **Options of Hub widgets**: an option picked in a Hub widget's sheet now reaches the widget on the desktop, the Island and Waffle alike; before, some kept showing their first choice (Afterglyph always drew the same subject). Choices already made move to the right place on their own.
- **Widget glass over a moving wallpaper**: over a video, a GIF or the glyph wallpaper, a widget's glass showed one frozen frame (or the plain picture under the glyphs); it now follows what moves behind it, in Material and iRiS (iRiS 2.33.77 from the Hub).
- A YouTube cover no longer looks blurred in the player: the shell asks for the large picture of the video instead of the small thumbnail the browser hands over.
- **A frozen shell says where**: when the shell stops answering and is restarted, it now leaves in 6 seconds instead of 15 and writes what it was doing to `inir service logs`, so a freeze can be reported and fixed.
- **Do Not Disturb read backwards in iRiS's Control Center**: its tile was lit while notifications were shown and dark while silenced. It now lights when Do Not Disturb is on, named and drawn like the Island's sign, which became a moon disc you can hover and press (iRiS 2.33.76).
- **A darker picture on Umbriel at a high refresh rate**: some HDMI screens look darker at their own modes (75 Hz, 144 Hz) than at 60 Hz, because the GPU sends those in full range and the screen reads limited. **iRiS Settings › Umbriel › Displays › Colour › Fix a darker picture** gives that screen the range it expects, only at the rates that need it (iRiS 2.33.73 from the Hub).
- **NixOS**: the flake installs iNiR like every other distro: your copy lives in `~/.config/quickshell/inir`, the families come from the Hub on the first start and switch like on Arch, and Hub items update from **Settings › Hub** or `inir update`. A rebuild after the 3.0.1 package removes what it left in your home; the page is [NixOS](docs/NIXOS.md).
- **Idle and lock timers**: restarting the shell no longer leaves an old `swayidle` behind on each restart.
- **Family switch**: the logo on the transition between families shows again.
- **Material's left sidebar on a narrow panel**: with many tabs the current one's name no longer pushes the others out of the strip; tabs that don't fit fade at the edge instead of being cut. The translator's copy, search, paste and clear buttons sit inside their cards again, and the AI chat's message buttons are square (#328, Material 2.35.12 from the Hub).
- **An update notice at every start**: a shell that stopped right after showing "update available" showed it again at each start; the notice is now remembered before it goes out (for #329).
- **Hub**: a component for every family (Fastfetch) read "For" with no name after it, as if made for another shell. It now says it works in Material, iRiS and Waffle.
- **Panels and popups open on the screen you are on**: with two or more monitors, bar popups and the session screen always opened on the first one; they follow the screen in use again (#330, qs-rs 0.1.5).
- **Picture-in-picture floats from any browser**: after updating from 2.33, a Brave or Chromium picture-in-picture window opened tiled; it floats like Firefox's (#302).
- **A picture gallery widget keeps its interval**: covering the desktop restarted the count, so a long interval almost never turned the picture; it now turns on the clock (#318).
- **Widget stacks under Prism**: a widget dropped on another was pushed aside instead of stacking, and one turn of the wheel could skip widgets in a stack (#324).
- **The Settings window wears the theme in use**: with a manual or preset theme it opened in the factory dark colours (#325).
- **The visualizer hears only what plays**: an app left out of it no longer leaks in when it shares an output with the player, and a lost source ends the bars instead of falling back to the microphone (#306, inir-accel 0.1.1).
- **Keybinds after updating from an old setup**: zsh logins lost `~/.local/bin`, so Niri's binds could not find `inir`; and an update that stopped halfway no longer retries with the old version's setup (#326).
- **Aurora and Angel on compositor glass**: the bar and panels went fully clear; they keep their tint.
- **Brightness of external monitors on Umbriel**: the sliders found no monitor to drive; screens are matched by their connector.
- **Removing a Hub plugin undoes what it changed**: a plugin that edited your files puts them back before it leaves.
- **Lists in your config stay lists**: some were saved in a shape the next start could not read, so the family cycle went back to its default; saved ones are read back right.
- **A power profile picked at login is kept**: one chosen before the power daemon answered was dropped (qs-rs 0.1.5).
- **Tray and app entries**: a tray click hands the app the right to come to the front, and app entries saved with Windows line ends are read (qs-rs 0.1.5).
- **NixOS**: `inir doctor` no longer reports the package's unit, plugins or fonts as missing, and a call while the shell is down starts it under its service (inir-cli 0.2.8 to 0.2.12).

### Issues / PRs
- Fixed [#328](https://github.com/snowarch/iNiR/issues/328) and [#330](https://github.com/snowarch/iNiR/issues/330).
- Also in this release, closed earlier: [#302](https://github.com/snowarch/iNiR/issues/302), [#306](https://github.com/snowarch/iNiR/issues/306), [#318](https://github.com/snowarch/iNiR/issues/318), [#324](https://github.com/snowarch/iNiR/issues/324), [#325](https://github.com/snowarch/iNiR/issues/325) and [#326](https://github.com/snowarch/iNiR/issues/326).
- For [#329](https://github.com/snowarch/iNiR/issues/329): the notice no longer repeats at every start, so the loop is gone; the crash under it stays open.
- Included contributions from [#304](https://github.com/snowarch/iNiR/pull/304) and [#317](https://github.com/snowarch/iNiR/pull/317).
- Parts: [qs-rs 0.1.5](https://github.com/snowarch/qs-rs/releases/tag/v0.1.5) and [0.1.6](https://github.com/snowarch/qs-rs/releases/tag/v0.1.6), [inir-accel 0.1.1](https://github.com/snowarch/inir-accel/releases/tag/v0.1.1) and [0.1.2](https://github.com/snowarch/inir-accel/releases/tag/v0.1.2), [inir-cli 0.2.12](https://github.com/snowarch/inir-cli/releases/tag/v0.2.12); Material 2.35.15, iRiS 2.33.84, Waffle 2.34.14 and Radio 2.3.0 from the [Hub](https://inir.space/hub).

### Contributors
Thanks to [@NsCrosu](https://github.com/NsCrosu) for the region recording fix, to [@skrblk](https://github.com/skrblk) for the Waffle taskbar fix, to [@winchxyz](https://github.com/winchxyz) for Afterglyph, and to [@ConorMcCabe29](https://github.com/ConorMcCabe29), [@NourieEXE](https://github.com/NourieEXE), [@TheDinnx](https://github.com/TheDinnx), [@InterstellarOne](https://github.com/InterstellarOne), [@NVitschDEV](https://github.com/NVitschDEV), [@LYOTCHOK](https://github.com/LYOTCHOK), [@Tryprogufi](https://github.com/Tryprogufi) and [@TheStinkyArchUser](https://github.com/TheStinkyArchUser) for the reports behind the fixes.

## [3.0.1] - 2026-11-08

A small release right after 3.0: `inir update` finishes on Void again, the shell keeps its windows when it reloads, and a notice on the iRiS Island leaves the frame's corner bubbles where they are.

### Fixed
- **Updating on Void**: `inir update` checks the dependencies of the distro it runs on, so a package xbps refuses (such as `niri-session`) no longer stops the update halfway.
- **Reloads keep your windows**: installing or updating a Hub item reloads the shell without tearing down and rebuilding every window (qs-rs 0.1.4); a part that really fails to load, even at the first start, still gets fresh windows.
- **iRiS Island notices**: a notice, an event or a level on the Island no longer pulls the frame's corner bubbles down with it for its seconds (iRiS 2.33.62, from the Hub).

## [3.0.0] - 2026-11-07

iNiR 3.0 rebuilds the shell from the ground up: a small base with every family as a plugin, its own prebuilt runtime, a home at inir.space, and a new Settings for iRiS. It is the work of 1,131 commits to the base and more than 1,300 across the Hub, the runtime and the `inir` command. One `inir update` brings all of it, compiles nothing on your machine, and keeps your config.

### Added

#### The new base
- **Families are plugins**: Material, Waffle and iRiS install from the iNiR Hub and update on their own; the welcome wizard offers them, and only the family you wear compiles at start.
- **iNiR Hub**: families, iRiS Designs, components, desktop widgets, colour themes and web apps in one catalogue, browsed in each family's Settings as a store (list or grid, sort, what's new per version) and at inir.space/hub.
- **Votes and reactions**: like any Hub item, react with any emoji from a small search ("pregnant" finds 🫃) and see how many installed it; what others give shows live, with no account and without your name, and one switch turns it off.
- **Components with a panel**: a Hub component can bring a surface of its own, with its own IPC and its own options file, without touching a family or your settings.
- **qs-rs**: the shell runs on Quickshell rebuilt in Rust with its own Qt, prebuilt and checked by sha256; Quickshell stays as the fallback.
- **inir-accel**: one Rust binary takes over the shell's Python and Go helpers: wallpaper colours, the iRiS palette, app themes, thumbnails, lyrics and screenshot regions.
- **The `inir` command**: rewritten in Go with shell completions; `inir doctor` runs setup's checks and repairs, `inir update` shows each stage and the release notes, plus `inir deps`, `inir hub`, `inir run` and `inir look export|import`.
- **inir.space**: the website, every guide at inir.space/docs, the Hub catalogue and this changelog in one place.
- **Umbriel**: iNiR runs on Umbriel, the Noctalia team's compositor, next to Niri; the first login there brings your keybinds and keyboard layout along.
- **NixOS**: a lean NixOS module with its Python environment and a Niri config to start from.

#### iRiS
- **Prism**: iRiS Settings built new, and the one it opens with: every option as a numbered row under a hero of light broken into its spectrum, search that opens as you type, your recent changes and the music beside it, Ctrl+Z for any change.
- **Every option in one place**: Display, Colour, Wallpaper, Sources, Widgets, Screenshots & Recording and the rest moved out of Material's pages into iRiS Settings, each area with a live scene of what it changes; Classic and Folio remain as other layouts, and the v2.33 design is one key away.
- **Designs**: another look over the same engine, picked in Settings › Style; AIRISU, the first, is coloured lacquer with its own Island, lock, Spotlight, Control Center, notifications, OSD, menus, dock and widgets.
- **Live activities**: the Island carries music, timers, calls and replies, charging, screenshots and camera or mic in use, like a dynamic island, each with its own switch and order.
- **Island designs**: Halo, Ledger, Tiles, Dial, Marquee, Duo, Headline, Rings, Aura, Status, Forecast, World, Comet, Lumen, Glyph and Tide, each with its own options.
- **Bar layouts**: the Island alone, docked into a corner, rising from a full Shelf, split into Pods, or as a menu bar that names the app and numbers workspaces.
- **The shelf**: the Island keeps what you copy, capture and drop, ready to drag out again.
- **Looks and textures**: Nothing OS, Synth and Gel looks beside Apple; Flat is the factory texture, with Light leak and Light streak as new ones; a Glyph icon pack with its own shape, fill and weight.
- **Wallpaper picker**: three layouts, favourites, local folders and web sources, with colours shown as paint strips.

#### Desktop widgets
- **Edit mode**: the desktop recedes into a card where widgets snap with magnets and guides, a shelf holds every widget, and Undo takes back any move; in iRiS and in Material.
- **Saved desktops**: Glance, Dashboard, Focus, Listening and Bare from the factory, and any desktop of your own saved as a preset.
- **Sizes**: small, medium and large for every widget, each with its own layout; content widgets still take any width and height.
- **New widgets**: lyrics, palette, photo, world clock, vitals, timers and screen time, with Countdown and Shell Line from the Hub.
- **Faces per family**: Material widgets speak Material 3 Expressive, iRiS has its own faces, and every widget says something useful when there is nothing to show.

#### Material
- **Settings**: two panes and a home of shaped tiles, global styles as a gallery, changed settings marked with their way back; the v2.33 window returns as Classic, one click away.
- **Hub page**: a dense store, as a list or a grid.
- **Type and motion**: Google Sans Flex with figures that round out by size, dock icons that swell under the pointer, and a bar and dock that wait for a rest before they hide.
- **Wallpaper picker**: a skewed deck with a full screen preview.

#### Waffle
- **Settings**: Windows 11 cards and categories, expanders that carry their switch, and keyboard focus as WinUI draws it.
- **Take style from Material**: one switch borrows Material's global style.
- **Welcome and Hub**: Waffle's own welcome steps and the Hub as a store library.

#### Everywhere
- **Live window previews**: the overview, Orbit, the dock, Alt+Tab, taskbars and task view show the real windows moving, not old stills.
- **Live pins**: pin part of a window to the screen and it keeps updating.
- **Notifications**: typed replies to apps that take one, and quiet delivery chosen per app.
- **Undo over confirm**: removals happen at once with an Undo, instead of asking first.
- **Picture-in-picture**: a PiP window from any browser floats on its own.
- **Web apps**: Qt WebEngine is a one-time download of about 110 MB, started from the Web Apps tab.
- **Fonts**: Geist, Geist Mono and Geist Pixel ship with the shell.

### Changed
- `inir update` brings the whole new iNiR: the base, your families from the Hub, qs-rs, inir-accel and the `inir` command, all prebuilt. Hub items update even when the base is current, and a version that won't load is rolled back to the one you had.
- Migrations are gone: the update itself sets right whatever an older iNiR left behind, so `inir migrate` and `./setup migrate` retired.
- The base keeps one wallpaper; the rest come with the iNiR-Walls pack setup offers, and a wallpaper you had set from the shell's own pictures is copied to your Wallpapers folder first.
- The docs live at inir.space/docs, and every family's About page points there.
- Under iRiS, Material's Settings pages keep only what iRiS Settings has no row for.
- iRiS opens flat and black from the factory, with glass and glows yours to turn on.
- Menus open on press, a press that closed one stays closed, and tooltips warm up once, then show at once beside each other.
- Only the family in use compiles at start, panels opened all day are built once and kept, and the wallpaper arrives with the first frame.
- The shell runs as `inir-shell`, out of reach of ananicy's `qs` rule, and Settings shows in docks and taskbars as iNiR Settings with its own icon.
- A live wallpaper pauses under a maximized window, and a web wallpaper plays on every monitor.
- `go`, OpenCV and numpy left the dependencies: inir-accel does their work.
- Debian builds Niri from its v26.04 tag with its session files, and takes prebuilt Niri and Quickshell where they exist.
- The welcome wizard names no family until you pick one, and Skip lands on the recommended setup.

### Fixed
- A laptop with a charge limit is no longer taken for unplugged, and a low battery notice waits for the reading to hold instead of firing on a 0 % blip.
- The night light comes back after a charger change resets the screen on some Intel laptops.
- Desktop widgets keep the sizes and plates they had in v2.33, and a family switch never rewrites their positions.
- A setting changed in Prism or any Settings no longer stalls the shell, and search no longer lags.
- Settings buttons, labels and segmented controls grow with their text, so long translations fit.
- Dates, days, months and place names follow the shell's language, and `LC_ALL` wins over `LC_TIME`.
- An edit to the config from outside wins over a save in flight, and a write that changes nothing is skipped.
- Notifications, to-dos and events saved right as they load are no longer lost.
- Notifications are no longer swallowed while the shell restarts: the Settings window stops holding a notification server of its own.
- A moved or deleted wallpaper is replaced instead of stared at.
- Text over the wallpaper reads in light and dark schemes, and widget glass blurs the picture under it.
- Borders keep see-through windows see-through.
- Brightness keys skip a monitor whose screen went away, and the wheel finds the right one.
- A fast drag on a volume slider no longer stalls it, and the mixer lists every app.
- YouTube's skip brings you back to where you were, and a resting song keeps its title.
- An app icon your theme lacks takes a clean fallback instead of a checkerboard.
- Power profile controls show only where a daemon runs, and setup installs one where nothing manages power.
- Void: a login no longer hangs when D-Bus starts elogind before its own service does.
- Debian: a Niri built from source gets niri-session and its service, so the shell starts at login.
- The iNiR block in `.bashrc` and `.zshrc` prints colours only in interactive shells.
- A reinstall keeps your settings, Niri config and dotfiles, every download retries a dropped connection, and Python packages below their minimum get upgraded.
- Machines without Bluetooth, Tailscale or a saved game mode state no longer log warnings about them.
- Waffle: a desktop renamed in Task View keeps its name.

### Contributors
Thanks to everyone who ran the prerelease every day for a month and told us what broke: this release is better for each report.

## [2.33.0] - 2026-10-08

**iRiS 0.3**

Void Linux support, the iRiS lock on the login screen, and a washi palette for iRiS.

### Added
- **Void Linux**: install, update and repair with XBPS; iNiR runs under runit or Turnstile where there is no systemd user manager. The steps are in the Void guide on the Wiki.
- **The iRiS lock on the login screen**: SDDM in three styles, Cover, Frame and Lens, under Login Screen in Settings or with `inir loginScreen style <cover|frame|lens>`.
- **Washi palette**: paper palettes and paper levels for iRiS and your apps, with an Afterglow texture, in Appearance.
- **Wallpaper scaling**: fill, fit, center, or one picture across every screen.
- **Game performance in Floating Tools**: your game's FPS in a floating overlay.
- **Update notices**: when a new iNiR is out, a notice says so, also right after login, and Not now brings it back after the interval set in iRiS Settings › Sources. In iRiS the update bubble shows up by itself, on the frame or the Island, and its card lists the incoming changes; in Waffle the notice opens the details.
- **Material**: choose which switcher Alt+Tab opens, and a design for one widget at a time.

### Changed
- iRiS Settings keeps a page's live preview in view while you scroll, and Colour, Wallpaper and Login Screen are sections of their own.
- With auto-hide on, the Island stays visible on workspaces with no windows, like the Dock (Settings › Island › Visibility).
- Firefox, LibreWolf, Floorp, Waterfox and Zen follow the wallpaper from their next launch, and Helium, Thorium and Flatpak Chromium get its colours too (App colours in Settings).
- With nothing playing, the iRiS Control Center's player opens the music app you use most.
- iNiR answers every password prompt itself; other polkit agents are no longer started, and `inir doctor` checks that prompts get an answer.
- fuzzel and dunst are no longer installed.

### Fixed
- A config read during a save no longer resets your settings.
- After a Qt update, `inir doctor --fix-abi` rebuilds Quickshell instead of leaving the shell broken.
- Secured Wi-Fi asks for its password in iRiS.
- Desktop widgets keep their places across scale changes.
- Brightness no longer loses the monitor when the bus is busy at login.
- Fedora installs work with dnf5.
- The iRiS battery bubble draws the battery and its charge, and figures in bubbles no longer run into their ring or corners.
- Day and month names in iRiS follow the shell's language.
- The iRiS power menu blurs the whole wallpaper instead of stretching its top strip.
- A failed update check no longer reports the system as up to date.
- Apps no longer miss the wallpaper's colours on machines without Steam or Spotify.
- VS Code settings with comments are no longer moved aside for an empty file.
- The password prompt Chromium browsers need for their colours shows under iNiR, once for all of them, and a dismissed one doesn't come back on every wallpaper change.
- KDE apps no longer get a nearly Thin font weight.
- Light schemes get the light variant of your icon theme instead of its white icons.
- Blur behind windows covers video and GIF wallpapers when Blur animated wallpapers is on.
- Annotation strokes draw while you drag, and the editor opens on the screen you captured.
- Notification actions sent without a label read Open.

### Issues / PRs
- Fixed [#264](https://github.com/snowarch/iNiR/issues/264), [#268](https://github.com/snowarch/iNiR/issues/268), [#271](https://github.com/snowarch/iNiR/issues/271), [#275](https://github.com/snowarch/iNiR/issues/275), [#279](https://github.com/snowarch/iNiR/issues/279), [#284](https://github.com/snowarch/iNiR/issues/284), [#286](https://github.com/snowarch/iNiR/issues/286) and [#292](https://github.com/snowarch/iNiR/issues/292).
- Included contributions from [#248](https://github.com/snowarch/iNiR/pull/248), [#283](https://github.com/snowarch/iNiR/pull/283), [#285](https://github.com/snowarch/iNiR/pull/285), [#288](https://github.com/snowarch/iNiR/pull/288), [#290](https://github.com/snowarch/iNiR/pull/290) and [#291](https://github.com/snowarch/iNiR/pull/291).

### Contributors
Thanks to [@caml07](https://github.com/caml07) for Void Linux support and the recording indicator fixes, to [@yukazakiri](https://github.com/yukazakiri) for game performance in Floating Tools and the Spotify setup, to [@NVitschDEV](https://github.com/NVitschDEV) for keeping the Island on empty workspaces, to [@NsCrosu](https://github.com/NsCrosu) for the annotation and notification fixes, to [@xdvi](https://github.com/xdvi) for the network and idle fixes, to [@drpdishant](https://github.com/drpdishant) for faster Fedora package checks, to [@greedoftheendless](https://github.com/greedoftheendless) for Qatar in the world clock, to [@everyoneexe](https://github.com/everyoneexe) for the Niri output fix, to [@ReLyf47](https://github.com/ReLyf47) for the requests behind the login screen choice and wallpaper span, to [@Shykid002](https://github.com/Shykid002) for the one behind the iRiS on-screen keyboard, and to [@InterstellarOne](https://github.com/InterstellarOne), [@noxygalaxy](https://github.com/noxygalaxy), [@Gamerhd4656](https://github.com/Gamerhd4656), [@Yokeswaran4](https://github.com/Yokeswaran4) and [@artemKerimoff](https://github.com/artemKerimoff) for the reports behind the fixes.

## [2.32.0] - 2026-09-29

**iRiS 0.2**

> **iRiS is still under construction.** Parts of it might look ass for now, and they get better every release. Point us at the worst ones on Discord.

2.32.0 turns iRiS into a desktop you shape by touching it: click the Island, the Dock, a bubble or a widget and its options grow right there, widgets stack and read the wallpaper under them, the Control Center and the lock screen are yours to arrange, Orbit lays your whole session out from the Island, and the shell and your apps switch together between dark, ink and light.

### Added
- **Customize where you look**: click the Island, the Dock, a bubble or a piece and its options grow out of it, with Themes, Look, Pieces, undo and Done on the Island and a ring that follows the shape you are editing. Prefer one panel? Studio keeps every area in a column beside the screen (Settings › Appearance › *Customize opens*). Right-click the desktop › *Customize iRiS*, or `inir iris edit`.
- **Dark, Ink and Light**: *Scheme* in Appearance follows the system or stays where you put it. Ink is washi and sumi, softer than white, and each scheme has its own tone, colour strength and frost. The scheme is the system's mode, so GTK, Qt, terminals and VS Code switch with the shell (`inir colorMode set dark|light|toggle`).
- **Colour themes for the shell and your apps**: Catppuccin, Nord, Rosé Pine, Tokyo Night, iRiS Ink and more instead of the wallpaper's palette, and *Match the shell* lends iRiS the theme's accent and material (`inir iris palette catppuccin-mocha`).
- **Menu bar layout**: a thin strip with your workspaces, the focused window and your pieces, clear over the wallpaper (its items turn dark over a light one) or on a band, with the Island hanging from it as a notch that grows into whatever it opens (`inir iris layout menubar`).
- **Island and Dock shapes**: capsule, round, squircle or square, the open Island follows, and one switch gives both the bubbles' shape (Settings › Appearance › Shape).
- **Six new themes**: Twilight and Daybreak over a clear menu bar, Horizon with one black band across the top, Lume with clear glass and iNstrument widgets, and the anime themes Magical Girl and Spirit Forest.
- **Widget stacks**: drop one desktop widget on another while arranging, or pick *Stack with*, and they share one place, turning by themselves, with the wheel or from the dots on their edge. Order, interval, taking a widget out and splitting the stack are in its quick controls (`inir widgetStacks`).
- **One design for every widget**: iRiS, Material, iNstrument or Readout from Settings or any widget's Look page, with *Match* for the ones that kept their own look and *Undo* for your old mix. iNstrument now covers music, Screen Time and Controls.
- **Widgets that read the wallpaper under them**: over a bright spot a widget turns to dark ink and deeper accents and its glass turns to frost, following it as you drag. Accents come from the wallpaper, iRiS, Spectrum or Mono with a strength you pick once, and *Lume on every widget* backs every text anyway.
- **A widget bar that finds things**: Ctrl+F or the magnifier searches by name or by what a widget does, typos forgiven; arrows, Enter and Escape work as you expect, and the arrow keys nudge the selected widget. Its quick controls are one sheet with Widget, Look, Arrange and Stack pages.
- **A Control Center you arrange**: drag, resize from a corner and add from a library with all 20 quick toggles, or start from six layouts. Right-click a display or system control to unfold brightness, Night Light warmth and schedule, dark mode, Do Not Disturb, Game mode, Stay awake and the power profile (`inir iris control edit`).
- **A lock screen you design on the real lock**: move the clock, the player and the sign-in field, start from four layouts, choose what plays behind them (video included) and give each lock widget its own design, material, corners and opacity (`inir iris lock edit`).
- **Spotlight searches the whole shell**: widgets, shell actions and every option by area, with typos, initials and short words forgiven; `/` lists iRiS's switches and themes and flips them in place, and the clipboard scrolls through its whole history.
- **Orbit**: the Island grows into your session: the workspace you are on as a strip of its windows, each a picture where Niri keeps it, with its neighbours in miniature above and below and a rail naming each by its number. Type to light up where a window is and ↵ goes to it; the window you pick lists its actions under its workspace, and Recent and set-aside windows sit below. It starts off while it matures: turn it on in Settings › Orbit, then open it from a hot corner that picks a free one itself or bind `inir orbit toggle`.
- **Keybinds in one line**: `inir bind Mod+O orbit toggle` checks the call and tells you what those keys do now; `--add` saves it to your own Niri file, where it wins over iNiR's default, and `--examples` lists ready binds for your family. Tab completion in bash, zsh and fish knows every target, function and the values each one takes, and installs itself (`inir completions install`). In iRiS, `inir iris focus`, `today` and `controlCenter` open the side panels and the Control Center by their names.
- **iRiS Settings for the whole desktop**: date and time, language, notifications and quiet hours, sounds, night light, battery, game mode, idle, screenshots and a Sources section for weather, calendars and updates, plus native pages for Niri's windows, keyboard, mouse and displays. Lay it out as a sidebar, a rail or a home.
- **Every surface on its own terms**: each iRiS surface can be solid or glass and move in its own style, cards come in four designs, the Island can auto-hide, pieces can sit before the clock, and six pieces let you choose their icon.
- **A visualizer wherever music plays**: capsules, a rising equalizer, dots, a wave or a ring on the resting Island, its player page and a new Visualizer bubble, with bands and colour in Now Playing.
- **New pieces**: VPN for NetworkManager and Tailscale (addresses, your tailnet's devices, live traffic, WireGuard and OpenVPN import, `inir vpn`), Airing counting down to the next episode from AniList, Continue to search, play and resume anime in mpv to the second with its subtitles at hand, and a bubble that shows what changed in a new iNiR version and updates from its card.
- **Connection notices in every family**: mice, keyboards, controllers, phones, drives and SD cards by name, plus Bluetooth, the charger, displays, sound output and the internet (`inir connections sample usb`).
- **Niri from Settings**: six window animation presets (Snappy, Niri, Material, Bouncy, Gentle, Instant) in every family, and window opacity and blur rules without editing KDL (`inir niriAnimations apply snappy`).
- **Wallpaper gallery sources and filters**: stills, live wallpapers or GIFs only, Konachan and yande.re beside Wallhaven, and sorting with a range for Wallhaven's top picks.
- **A family switch list**: choose which families Super+Shift+W cycles through, in any family's Settings.
- **Your avatar in the Material bar**: your picture can be the top-left icon.

### Changed
- Live wallpapers play from a copy sized to your screen and glass shares one small decoder: 1.8 GB became under 700 MB with a 4K wallpaper, and pausing holds the frame instead of rewinding.
- The desktop stops drawing when nobody can see it: music visuals, the system monitor and the Organic edge hold still behind windows, and idle GPU use went from 22 % to 9 %.
- The shell hands freed memory back to the system (about 290 MB with a live wallpaper) and no longer starts Mesa's extra GL threads.
- Live wallpapers download in 4K when MotionBgs has it; *Light* keeps HD for slower machines.
- Snappy is the default Niri animation on fresh installs, so windows open in about half the time.
- iRiS ships its own type (Inter, Inter Display and Rubik) with a weight setting.
- Glass catches light on its cut edge, so it no longer vanishes over a desktop darkened by windows, and compositor blur follows iRiS's real shape.
- Dock previews show the app's icon and a strip of its workspace's columns with its window lit; middle-click one to close it.
- The iRiS desktop menu is yours to arrange (screenshot, terminal, files, colour picker, next wallpaper and more).
- Themes dress the lock screen and the Control Center too, and a theme can lend only its colours.
- You decide what the iRiS OSD shows, in fullscreen too, and the volume limit goes up to 153 %.
- Online features (wallpaper sources, news, anime, weather, lyrics, AI chat) say when you are offline and pick up again on their own; weather keeps its last forecast.
- iRiS Settings reads better on glass: groups open on what people look for first, search reads descriptions and marks the words you typed, and the section you are in wears the accent.
- A fresh iRiS install keeps the wallpaper clear of Material's blur and dim, and cards leave a little air between themselves and the bubble that opened them.
- The music widget rests as a single tile when nothing plays, and the media card's artwork fills the card.
- The installer says when a distribution's Qt is older than 6.9 instead of failing halfway, and a first install ends by saying why to reboot.

### Fixed
- YouTube previews no longer take over what is playing, and apps that play through mpv or GStreamer show their own name in the sound lists.
- Track time and length stay right after seeks and ads in every family, and artwork no longer flickers between tracks.
- Light mode keeps its contrast: accents are solved against the surface they sit on, text on accent fills is readable, and VS Code gets a real light theme.
- Auto light or dark reads the wallpaper you actually see (PNGs with an alpha channel turned the shell light on 56 of 265 wallpapers here), and a mode you pick by hand stays.
- The shell starts without recolouring every app, and apps under frost or blur take the material the shell actually shows.
- iRiS loads again on Ubuntu, Debian and Fedora, whose Qt still reserved four names it used.
- Repeating calendar events show every time they repeat, and external calendars no longer empty out after a sync without internet.
- Fullscreen is noticed every time, so the bar hides and game mode starts on a second fullscreen window, and the next song no longer pops up over a game.
- Screen corners open on their own monitor, and Material sidebars open on the monitor you clicked.
- A crowded Material bar no longer cuts its modules in half; the music title gives way first.
- Transparent widgets are bare instead of sitting on a faint dark plate.
- Bare desktop widgets on a light scheme keep light ink over a dark wallpaper instead of turning near black, and a soft shadow holds their text where the wallpaper under them is bright.
- The keybind examples in the IPC reference use Niri's own syntax, so they can be pasted into your config.
- Icon themes follow the light or dark scheme: WhiteSur-dark's white folders no longer show up in Nautilus, Dolphin or the tray on a light scheme.
- Live wallpapers no longer restart when you uncover the desktop, and switching families no longer shows a pixelated frame.
- Big wallpaper folders no longer choke the shell (3736 processes became 31 for a 300-image folder), folders with spaces get thumbnails, and a file name can no longer run a command.
- Done and the other edit-mode buttons answer the first click, locking and unlocking iRiS no longer flash, and lock-screen widgets show up.
- Tray icons show the icon the app publishes, and Island bubbles no longer contact AniList unless you placed Airing.
- Your language shows outside the one region it was written for, language names read the same in every picker, and Spotlight's usage hints keep the command you type.
- Setup leaves your font settings alone, and `inir update` names the checkout it updates, shows the real pull error and stops flagging our own files as your changes.
- Niri window rules stay scoped to iNiR's own and keep the game mode marker.

### Issues / PRs
- Fixed [#261](https://github.com/snowarch/iNiR/issues/261), [#262](https://github.com/snowarch/iNiR/issues/262), [#265](https://github.com/snowarch/iNiR/issues/265) and [#268](https://github.com/snowarch/iNiR/issues/268).
- Included contributions from [#205](https://github.com/snowarch/iNiR/pull/205) and [#252](https://github.com/snowarch/iNiR/pull/252).

### Contributors
Thanks to [@cnvuls](https://github.com/cnvuls) for the Material animation preset and the idea behind the presets, to [@Azhar457](https://github.com/Azhar457) for the Indonesian translation, to jen9 on Discord for the idea behind widget stacks, and to [@Itstatertots](https://github.com/Itstatertots), [@kayliox](https://github.com/kayliox), [@Angel173hu](https://github.com/Angel173hu) and [@noxygalaxy](https://github.com/noxygalaxy) for the reports behind the fixes.

## [2.31.0] - 2026-09-19

2.31.0 introduces **iRiS**, the third panel family, together with its Island,
Themes, Studio, edge-aware Dock and desktop pieces. The release also folds in
the wallpaper, widget, Settings, runtime and installer work completed on
`prerelease` since 2.30.0.

### Added

- **iRiS, the third panel family.** An Island that lives on a screen edge and turns into whatever you opened, pieces you can carry around, bodies that grow out of what you clicked, and a Studio that edits the whole thing live. It is built for Niri and it is the flagship from here on, so expect it to get most of the love.
- **iRiS Themes** are whole redesigns, not palettes: 14 curated ones, plus your own as plain JSON files in `~/.config/inir/iris/themes`. Save, import, export and share them from Studio or with `inir iris theme`. A theme never touches what you placed, only how it looks and moves.
- **The Island goes on any edge.** Top, bottom, left or right (`inir iris edge <side>`, or drag it there). On a side it stands up as a capsule with a stacked clock and its bubbles above and below, and everything it opens grows inward.
- **The Dock goes on any edge too** (`iris.dock.position`, `inir iris dockEdge <side|auto>`). Auto sits opposite the Island, and if you send one to the other's edge they just trade places.
- **Pieces that share an edge with the Dock or the Island join them** instead of floating on top: the Dock gives them a section of their own after a separator, and the Island carries them as part of its body.
- **The Island can also be a full width bar** with start, center and end zones (`iris.bar.fullStart`, `fullCenter`, `fullEnd`) for the Island itself, workspaces, the focused window, the time or any piece. Settings, Island, Bar, or `inir iris zone start|center|end kinds+joined+with+plus`.
- **Glass is the iRiS material**: the wallpaper, frosted and tinted, behind every body, with text that keeps its contrast on bright wallpapers. Real compositor blur is in there too, labelled as experimental because it is.
- **Studio and Settings show what you are changing**, with live miniatures and small animated scenes for the Island edge, the bar zones, Light, Fusion, Glass and the Dock. Not a fan? Animated previews in Settings, Appearance, Previews turns them all off.
- **Multiple monitors**: every output gets its own Island, frame and Dock, while Spotlight, the Dock reveal and editing in place follow the output you are on.
- **Desktop widgets get an iRiS face system** instead of a second widget backend: glass, transparent, solid and tinted materials, per-widget controls and native faces for the everyday set. Controls and Screen Time join the desktop library too.
- **The iRiS wallpaper gallery** browses the local library, Wallhaven and live anime scenery with showcase/strip/wall layouts, pinned folders and one-at-a-time muted video previews. Live wallpaper decoding pauses when it is not useful instead of burning through frames under covered desktops.
- **iRiS keeps the expensive stuff on demand**: inactive Island pages, external Controls, Settings previews and floating bubble bodies are not kept alive just because the family is selected. The family stays feature-heavy without making every feature resident.
- **Editorial global style** adds a configurable Material-based visual system across Settings, bars, dock, dashboard, sidebars, media, notifications, wallpaper flows, desktop widgets, lock/session surfaces and shared paper components, with separate paper/accent controls instead of one hard-coded treatment.
- **Organic Edge** brings the Organic audio renderer to screen edges and desktop backgrounds with layout-aware spectrum behavior, configurable placement/composition and dedicated Settings controls.
- **Desktop composition tools** add a dashboard focus timer, decorative shape/date-badge widgets, Editorial typography compositions and a substantially expanded widget editor for placement, shape, visibility and per-widget controls.
- **Optional Kira companion runtime** adds the companion shell integration, Settings/IPC controls, expanded JRPG animation profile, locale coverage and safer optional asset-pack delivery.
- **Fresh-install experience presets** now combine curated desktop compositions, coherent visual styles and explicit graphics budgets so new installs can choose a complete starting point instead of assembling every subsystem manually.
- **Kalaallisut (`kl_GL`) localization** is now available as a complete selectable locale.
- **Day progress desktop widget** shows a borderless instrument ring of 60 minute ticks with quarter hour labels, a comet-tipped elapsed arc and the current time/percentage at the center, with style (ring/arc/ticks), text size, icon, labels and date toggles plus the shared per-role palette.

### Changed

- **First-run setup is family-aware.** The family is chosen before its setup pages; iRiS gets its own Themes, live chassis preview and real Island/Dock placement controls instead of inheriting Material ii profiles and controls that do not own iRiS.
- **Settings architecture and search** now use the rebuilt Material ii host/navigation model, generated search registry, clearer focus/readability states and consistent embedded/window lifecycle behavior.
- **M3 bar layout editing** has been rebuilt for clearer module placement and better compression on constrained widths while preserving the existing bar ownership model.
- **Localization tooling and runtime switching** now separate source coverage from locale parity, improve translations across the shipped catalogs and scope locale discovery to actual translation files.
- **Organic audio behavior** is more layout-aware across bars and screen edges, follows the active playback sink more reliably and uses less fragment work for edge rendering.
- **Runtime work is more demand-driven**: resource polling is scoped to visible consumers, countdowns share a second-aligned clock, hidden/reduced-motion widget animations stop unnecessary work and Settings search reuses edit-distance state.
- **Default Niri animation timing** is slower and more deliberate on fresh/default configurations.
- **Fresh CachyOS installs** enable `niri-focused-booster` when the official package and DMEM cgroup interface are available. Existing installations are left alone.

### Fixed

- **The iRiS desktop menu stays available with desktop widgets disabled.** Turning off the widget canvas no longer removes bare-desktop right-click actions such as Wallpaper, Studio, Search and Settings.
- **Update/crash recovery** now refreshes Niri-owned session environment from the running compositor and limits `cleanup-orphans` to Quickshell processes owned by `inir.service`, fixing the two failure paths reported in [#257](https://github.com/snowarch/iNiR/issues/257). Doctor also surfaces a failed/start-limit shell service with the normal concise `inir logs` path instead of requiring full framework logs.
- **Terminal update completion** now captures the real `setup update` exit status without relying on `PIPESTATUS`, so successful VM updates no longer end with Bash unary-operator errors and a false failure summary.
- **Uninstall restoration** now restores pre-iNiR Kitty and Foot configuration, removes generated terminal theme links safely, preserves a final uninstall backup and removes only iNiR-owned shell integration ([#256](https://github.com/snowarch/iNiR/issues/256)).
- **Niri lock recovery** now survives an interrupted Quickshell/session-lock lifecycle without leaving the next shell instance in a broken lock state.
- **Niri display Settings** no longer write compositor configuration merely by loading the page, persist actual display edits correctly and keep success/error feedback from disrupting the Settings workflow.
- **Fullscreen/Game Mode behavior** is reactive again: visualizers suspend correctly, Orbit hot corners stay out of fullscreen/game sessions, Overview can reclaim shell navigation, and Ricelin Pill uses the same native Top-layer fullscreen stacking as Dock/Classic/M3 while reserving Overlay only for explicit surfaces, OSD and toasts.
- **Dock interactions** recover canceled pointer activations and keep previews/context menus stable long enough to interact with them without leaving stale menus behind.
- **Bar popups** are clamped to their output bounds instead of rendering partially off-screen.
- **Wallpaper/network content retries** handle booru array responses correctly and retry transient Wallhaven service failures instead of failing permanently on a temporary response.
- **Sidebar geometry** preserves its bottom navigation rail width and correctly centers the collapsed footer summary.
- **Audio visualizer source selection** keeps Cava attached to playback sink monitors instead of silently following the wrong PipeWire path.
- **Locale discovery** no longer treats unrelated JSON files as selectable languages.

### Issues / PRs

- Fixed [#256](https://github.com/snowarch/iNiR/issues/256) and [#257](https://github.com/snowarch/iNiR/issues/257).
- [#258](https://github.com/snowarch/iNiR/issues/258) remains under review in contributor PR [#259](https://github.com/snowarch/iNiR/pull/259) and is not part of 2.31.0.

## [2.30.0] - 2026-09-03

This release brings the **wallpaper transition pipeline** to a stable base, expands **desktop tools** and **media controls**, and closes a long list of setup, runtime and Settings issues across ii and Waffle xd

2.30.0 is not meant to be the final shape of any of this. It is the base I am choosing to build on for the next stage of iNiR. There will be bugs, regressions and things that need to be reworked as development continues, but this release is where I am starting that next stage.

### Added

- **Multilingual OCR** now includes Japanese and Chinese modes, Japanese dictionary lookup, optional Anki export and downloadable study resources.
- **Desktop widgets** now include calendar, pixel clock, timer and to-do tools with persistent state and matching Settings controls.
- **Wallpaper shader transitions** add a larger internal transition set, random shader selection and shared controls in ii and Waffle.
- **Organic audio rendering** is now available in the Visualizer and Media Player with configurable response, range, glow, idle motion and presentation controls.
- **Dashboard and sidebar organizers** can open expanded calendar, agenda and to-do views.
- **Niri monitor arrangement** is available directly from Monitor Settings and persists the output layout.
- **App-level filters** can exclude applications from notifications and visualizer audio sources.

### Changed

- **Orbit** navigation, workspace motion, shelf density and preview refresh were refined, with bounded preview memory and cleaner presentation lifetimes.
- **Wallpaper ownership** is now explicit. Internal shader transitions stay inside the QML renderer while AWWW remains synchronized underneath, removing the visible handoff between renderers.
- **Wallpaper preview, apply and cancel** now share one state machine, coalesce rapid navigation and avoid repainting an already presented preview.
- **Wallpaper fill and backdrop rendering** keep the final crop and quality more consistently across low resolution and mixed aspect ratio images.
- **Visualizer and Media Player** now share the same Cava normalization, palette and Organic rendering path while keeping independent quick controls.
- **Setup and Doctor** use more distro-appropriate dependency paths on Arch, Fedora and Debian, with repository-first providers and cleaner fallbacks. Nix packaging and runtime tool resolution were updated too.
- **Niri launcher integration** is portable across repo-link and login sessions, and the generated IPC registry matches the current command surface.
- **Session startup** now gives Niri ownership of compositor environment state, waits for the real runtime and handles suspend locking more safely.
- **Settings** now opens in Advanced mode by default and app filtering is available consistently in ii and Waffle.
- **Mascot defaults** and optional pack guidance were aligned so fresh installs stay opt-in and existing configurations are not rewritten unexpectedly.
- **YT Music** runtime authentication and dependency handling were hardened across supported distributions.
- **M3 dock and bar layout** behavior was refined so context menus, workspace placement and module ordering remain usable under tight width and custom ordering.
- **Organizer expansion controls** now live in the calendar, events and to-do widget headers instead of changing the sidebar navigation rail.
- **Release and Arch package metadata** are aligned on version 2.30.0, and obsolete allocator tuning was removed from the runtime.

### Fixed

- **Wallpaper shader previews** no longer flash the currently applied wallpaper between frames, and rapid preview changes no longer expose AWWW underneath the transition.
- **Wallpaper transition geometry** no longer shows provisional resize, recenter or crop states before the final image geometry is ready.
- **Preview and screenshot capture** no longer replace the user clipboard or pollute cliphist, while normal Niri screenshot notifications keep their icon.
- **Fedora and Debian dependency repair** no longer treats Arch package names, command IDs or Flatpak IDs as native packages, and Fedora prefers packaged AWWW providers before source builds.
- **SDDM setup** no longer overrides the distro greeter backend or input method.
- **Nix installs** now resolve preview tools from the service environment and keep Niri and optional mascot packaging consistent.
- **Overview desktop app drag** works again and Dashboard layout no longer regresses while moving items.
- **Visualizer wave and bars controls** keep their sensitivity, smoothing, color and bar settings after the Organic work.
- **Pixel Clock, setup output and Niri night light** behavior was cleaned up without changing user configuration.
- **Taskbar application state** no longer enters a recursive binding loop.
- **Bar auto-hide, tray interactions and constrained layouts** are more stable, and workspace modules can move through the full supported ordering range.
- **Material text fields and system widgets** render more cleanly, CPU and GPU temperatures are separated, stale notification image handles fall back safely, and idle Custom Image shape tooltips stay hidden.
- **Crosshair chrome and masked user services** now handle their edge cases without clipping outside the rounded frame or breaking setup/runtime repair.
- **Repo-link installs** keep launcher and service files synchronized with the live checkout instead of leaving stale runtime copies.
- **Managed Python dependency documentation** now matches the runtime sources used by the project.

## [2.29.3] - 2026-08-25

A polish release for Pill controls and surfaces, settings navigation, TUI app themes, and several runtime fixes including privileged graphical apps and audio feedback stability.

### Added
- **TUI app themes**: Discord/Vesktop gains an iNiR TUI flavor on top of System24, and Spotify gains an `InirTUI` Spicetify flavor based on the upstream `text` theme. Settings can switch Spotify between Sleek and TUI while preserving wallpaper-driven iNiR colors; Text receives semantic iNiR accent/border/header/highlight roles and readable playback-control contrast without forking its layout.
- **Pill controls and app mixer**: battery display can use icon, percentage or both; Now Playing gets a wide hover-row capsule with wheel volume control instead of relying on the tiny side bud; monitor-aware sizing plus roomier calendar/weather, launcher, tray, workspace and shared search controls improve 1080p+ usability; Super+Space can open either iNiR Overview or the Pill launcher; a Ricelin settings index links directly into iNiR settings pages; and Mixer uses Ricelin-style vertical output/app faders with resolved desktop-entry names/icons, wheel volume, mute controls, a horizontally scrollable app rail, and a separate System view.
- **Floating Pill**: Pill can remain visible and hover-expand above normal windows without reserving the top edge. Fullscreen still hides and unmaps the overlay to preserve game performance.

### Changed
- **Pill and Ricelin settings**: Pill setup is now grouped by interaction, readability, surfaces, hover row, clock/glyphs and advanced geometry with a live shape preview; Pill and every Ricelin Island surface now consume one body-opacity/glass material with shared blur, radius, shadow and sheen, including nested PanelSurface consumers.
- **Pill sizing**: Scale now honors values below the monitor readability presets, and the previously working compact width, height, icon and spacing ranges are available again without changing the current defaults.
- **Settings navigation**: dense multi-purpose pages use task-oriented sections, and search activates the owning section before focusing a result across standalone and overlay hosts.

### Fixed
- **Audio and media feedback**: right-sidebar volume writes are coalesced to prevent freezes and Pill media wheel feedback follows the effective player stream without jumping to zero; explicit track changes still show the media OSD while automatic changes can stay suppressed during games or fullscreen sessions.
- **Privileged graphical apps**: GParted and Ventoy retain the Wayland/XWayland session environment after Polkit authentication; Ventoy uses its Qt frontend instead of forcing an inaccessible root X11 connection.
- **Pill notifications**: blank or whitespace-only notification actions are ignored instead of rendering empty action buttons, and the unread indicator remains anchored to the capsule.
- **Text fields**: shared fields no longer expose native Material outline fragments beneath custom global-style surfaces.

## [2.29.2] - 2026-08-24

A focused polish release for Regalia, wallpapers, startup reliability, bar behavior, and recent runtime regressions.

### Added
- **Regalia global style**: a theme-reactive luxury material system with shared surfaces, controls, glass support, a Settings editor, and coverage across bars, dock, sidebars, search, dialogs, overlays, widgets, and Waffle selection parity.
- **Online wallpaper browser**: Wallhaven-first discovery with Wikimedia Commons, Konachan and yande.re; monitor-aware aspect/resolution filtering, weekly ranking, ricing-focused collections, provider favicons, tag-hover control, configurable results per page, and cleaner paging/navigation.
- **M3 clock overrides**: per-widget time/date font family and pixel-size controls.
- **Sidebar edge reveal**: optional full-height left/right hover zones open the physical sidebar on that monitor, follow Shell Layout slot swaps, and auto-close transient reveals after the pointer leaves.

### Changed
- **Startup loading**: critical panels and deferred services are split more aggressively to reduce first-frame contention.
- **Dock ordering**: running applications keep first-open order; combined mode keeps pinned apps canonical while they are running, and notification badges clear when their app is opened.
- **Window identity**: shared application identities are resolved per window instead of collapsing unrelated windows together.

### Fixed
- **Boot greeting and lock-on-startup**: deferred panel loading no longer misses startup triggers; lock-on-startup is compositor-independent and runs once per real shell session rather than per hot reload.
- **Bar auto-hide**: M3 keeps its reveal zone on the physical screen edge even with outer gaps; Pill/Pill Bar use a short hover grace across their top gap; both styles honor shared hover-region and push-windows settings. Super-only peek remains available where the compositor exposes held-Super state.
- **Media player volume**: mouse-wheel volume now controls the player’s actual PipeWire stream when MPRIS volume is missing or ineffective, with shared behavior across bar/vertical/Waffle consumers.
- **Wallpaper switching with custom themes**: setting an online wallpaper updates the wallpaper path even when a static/custom color theme is active, without replacing that palette.
- **Regalia polish**: shared text fields/text areas no longer stack Material focus chrome with Regalia; the right-sidebar profile banner uses concentric insets and shared surfaces keep consistent hover/focus treatment.
- **Waffle controls**: shared button icons remain centered and use the common transition timing token instead of a local animation duration.
- **Monitor lifecycle**: disconnects and idle power-off no longer produce output flicker.
- **Updates and migrations**: required migrations still run when the checkout is already current; migration quoting handles apostrophes correctly.
- **Runtime stability**: guarded null accesses in QML delegates, cleaned orphaned `swayidle`, repaired the Spicetify wrapper asset, preserved VS Code JSONC settings during theme generation, and stopped Steam notifications from stealing focus on Niri.

## [2.29.1] - 2026-08-11

A smaller release focused on making the desktop editor easier to trust, fixing a few rough runtime edges, and closing the reports that surfaced after 2.29.0.

### Added
- **Workspace indicator colors**: the active workspace can now use an automatic theme color or a custom color from Bar Settings. Foreground contrast stays readable automatically. Fixes [#215](https://github.com/snowarch/iNiR/issues/215).
- **Reusable Nix expressions**: the package, NixOS module, and Home Manager module can now be imported without flakes; the flake remains a thin entrypoint. The Nix wrapper also carries Material Symbols so shell icons work without a separate host font install. Fixes [#216](https://github.com/snowarch/iNiR/issues/216).
- **Desktop widget palette presets**: Quick Controls and Widgets Settings share the same Default/Primary/Secondary/Tertiary presets, with detailed role overrides available when needed.

### Changed
- **Desktop widget editing**: dragging, resizing, grid snapping, manager navigation, filters, and locked-widget handling now use the same panel-aware layout rules. Widget selection no longer shifts the layout.
- **Widget colors**: System Monitor and other desktop widgets now use the shell's existing semantic roles instead of inventing local wallpaper colors. This keeps accent identity and warning states consistent across themes.
- **Cava controls**: shell visualizers and terminal Cava now share stereo/channel state and expose the same spectrum, palette, response, smoothing, geometry, and opacity controls.
- **Fingerprint authentication**: lock-screen fingerprint polling now follows Quickshell's real PAM lifecycle, starts after late device discovery, survives locked-state resets, and retries without duplicate sessions. Hardware acceptance remains tracked in [#211](https://github.com/snowarch/iNiR/issues/211).

### Fixed
- **XWayland app launches**: apps such as Steam, Wine, and Warp recover the live `DISPLAY` instead of inheriting a stale shell environment. Fixes [#217](https://github.com/snowarch/iNiR/issues/217).
- **Notification hot reload**: notification wrappers, actions, urgency, text, and animations survive QML reloads without transient type/null warnings.
- **Blurry dialogs**: shared dialogs keep text and icons on fixed pixel-aligned geometry while their background animates, fixing soft text in Close Confirm, Audio, Wi-Fi, Bluetooth, Hotspot, Night Light, Events, and Polkit.
- **Audio device dialogs**: device menus close with their parent sidebar, and mixer rows tolerate PipeWire nodes disappearing during teardown instead of leaving a popup or QML warning behind.
- **M3 tray colors**: the M3 tray uses its own semantic tint setting again instead of inheriting the classic tray value.
- **Update hover card**: long branch names, commits, versions, and status messages stay inside the popup.
- **Desktop and popup polish**: managed desktop menus use the correct screen coordinate space, Cookie popup motion stays inside fixed window geometry, and Wallhaven hover actions require clearer intent.
- **Session/runtime cleanup**: XEmbed tray supervision, screenshot clipboard ownership, SDDM avatar lookup, and legacy GTK4 dark-preference handling are more reliable.

### Issues / PRs
- Fixed [#215](https://github.com/snowarch/iNiR/issues/215), [#216](https://github.com/snowarch/iNiR/issues/216), and [#217](https://github.com/snowarch/iNiR/issues/217).
- Continued work on [#211](https://github.com/snowarch/iNiR/issues/211); end-to-end fingerprint acceptance still needs enrolled hardware.

### Contributors
- [@MacaylaMarvelous81](https://github.com/MacaylaMarvelous81) caught the missing Material Symbols font while working on [#218](https://github.com/snowarch/iNiR/pull/218).
- [@TildeEthDoUsPart](https://github.com/TildeEthDoUsPart) corrected the Dashboard IPC hint in [#212](https://github.com/snowarch/iNiR/pull/212).

## [2.29.0] - 2026-08-06

Four days after 2.28.0, the multi-monitor work became a coherent desktop
instead of a collection of surfaces that happened to share a process. This
release makes monitor ownership explicit, adds managed desktop references and
finishes the startup, media and visual fixes that were already in flight.

### Added
- Managed desktop items for applications, files, folders and URLs. Applications
  can be dragged from Overview; image drops can create a file reference, place
  the Custom Image widget or use the converter queue.
- Per-output desktop-widget visibility, placement, size and lock overrides in
  both Settings families, including disconnected-output reset controls.

### Changed
- Sidebars, Overview and wallpaper pickers now open on the invoking or focused
  output. Overview defaults to active-screen-only behavior.
- Monitor Settings puts panel-family surfaces before the less common desktop
  widget overrides, which now start collapsed in both Settings families.
- The mixed-media gallery supports images, GIFs and videos, editable intervals
  up to one hour, and stable quick controls for long file names.
- Bar spectrum rendering uses one shared Cava process, defaults to the primary
  output and adapts Classic, Islands, Scenic, Frame, M3 and Pill layouts.
- The media OSD is compact and resolution-aware, shows explicit transport
  feedback, and keeps the old cover until the next image is decoded.
- Super+G is named **Floating tools** in Settings and search. Floating Image has
  a native chooser and yields the overlay layer while the chooser is open.

### Fixed
- Sidebars no longer open on every monitor, and desktop widgets no longer share
  accidental geometry or power state across outputs.
- Native tray applications wait for the StatusNotifier watcher at login, and
  the legacy XEmbed proxy starts without the old delay.
- AMD backlight devices are detected explicitly and brightness writes are
  throttled during slider animations.
- Material 3, Classic and vertical bar controls keep readable foregrounds on
  difficult wallpaper palettes; media-button hover colors use their real
  button surface.
- Wallpaper selection, desktop-item drops and context menus keep the correct
  output and owner through focus, drag and teardown changes.
- Desktop-item menus open at the pointer, launch without replacing the label
  with a temporary status, and use the nearest free desktop-widget grid cell
  for drops, moves and monitor transfers.
- Floating media controls now create one surface on every selected output;
  choosing all outputs no longer presents the player on only one monitor.
- Floating Image handles local files, remote URLs, empty sources and corrupt
  cache entries without publishing invalid image paths.
- Repo-link service installs use a rendered unit instead of a broken portable
  symlink, and invalid GTK settings files are backed up and rebuilt safely.

### Issues / PRs
- Fixed [#185](https://github.com/snowarch/iNiR/issues/185), [#187](https://github.com/snowarch/iNiR/issues/187), [#188](https://github.com/snowarch/iNiR/issues/188), [#209](https://github.com/snowarch/iNiR/issues/209), [#210](https://github.com/snowarch/iNiR/issues/210), [#213](https://github.com/snowarch/iNiR/issues/213), and [#214](https://github.com/snowarch/iNiR/issues/214).
- Closed already-shipped reports [#172](https://github.com/snowarch/iNiR/issues/172), [#190](https://github.com/snowarch/iNiR/issues/190), [#195](https://github.com/snowarch/iNiR/issues/195), and [#202](https://github.com/snowarch/iNiR/issues/202).

### Contributors
Reports from [@developercrocodiles](https://github.com/developercrocodiles), [@tflori](https://github.com/tflori), [@Vanbayt](https://github.com/Vanbayt), [@InterstellarOne](https://github.com/InterstellarOne), and [@polska4au](https://github.com/polska4au) shaped the keyboard, tray, brightness, spectrum, gallery and multi-monitor fixes.

## [2.28.0] - 2026-08-02

The seven weeks since 2.27.0 were not quiet. The shell grew a cat, a
dashboard, several new bar styles and a live layout editor, and a long tail
of things got fixed by people with better eyes than ours. That work ships as
2.28.0.

### Added
- Four desktop widgets add a shaped local image or GIF, drag-and-drop image
  conversion, four configurable world clocks, and a profile card with weather
  and session actions. They use the shared placement, resize, opacity and edit
  controls.
- A compact wallpaper launcher adds a fast, searchable carousel with static
  and animated libraries and matching ii and Waffle settings. It reuses the
  grid's wallpaper cards, switches libraries with Tab, and keeps keyboard,
  pointer and IPC navigation on the same selected item. Browsing previews each
  wallpaper live on the desktop — static images and animated ones alike — using
  the same renderer that will display it once applied, so what you see while
  navigating is exactly what you get. Closing without applying restores the
  previous wallpaper. It also scans the folder your current wallpaper lives in,
  so it is always listed even when it sits outside the wallpaper directory, and
  opening it makes it your active picker until you switch back to the grid.
  Previews use your configured wallpaper transition rather than a fixed one, a
  video wallpaper opens the picker on Animated, and switching libraries
  crossfades instead of cutting. Carousel cards retain the original inset card
  treatment and use 2x mipmapped thumbnails for clean downscaling.
- Video wallpapers now crossfade instead of cutting to black. Switching between
  two videos keeps the outgoing clip playing until the incoming one has decoded
  a frame, both when previewing and when applying.
- Meet Kira, the iNiR mascot: a retro pixel-art cat girl who can live across
  the shell or stay completely out of your way. Everything about her is
  opt-in and off by default; her art pack is a separate ~32 MiB download
  under `./setup` › Extras. What she actually does when you let her loose is
  best discovered in Settings › Mascot.
- Chaos mode exists. It's off by default. `inir mascot romp` if you're
  brave, `inir mascot tidy` when you regret it.
- A Mascot settings page in both families: every behavior, reaction and
  placement is configurable, 17 placement groups share a curated collection
  (GIFs included), and custom images and phrases are yours to add. The 354-pose
  pack is mapped through the runtime catalog. Manual surface choices now show
  the exact selected catalog art instead of being replaced by an automatic
  full-body fallback. Her conversational register can follow the current mood
  or stay casual, dry, composed or chaotic.
- The right sidebar opens on a profile card instead of a flat row: a banner
  image, your avatar, `user@distro`, uptime, and action buttons that no
  longer crowd the text. Reordering sections and switching to the compact
  layout moved into an overflow menu. The banner can be your live wallpaper,
  custom image/GIF/video media, a solid plate, or nothing; Settings › Sidebars ›
  Right sidebar header also switches back to the classic uptime row. Animated
  wallpapers and custom GIF/video banners play only while the sidebar is open,
  and multi-monitor setups use the wallpaper from the sidebar's own screen.
- A live Shell Layout editor: drag the bar, dock, sidebars or Waffle taskbar
  to another screen edge and drop it there; dropping on an occupied edge
  swaps both surfaces. Sidebars and the dock resize live. Settings › Shell
  Layout drives the same controller, `inir shellLayout` scripts it.
- Bar corner clicks now open whatever panel actually sits on that edge after
  a sidebar swap.
- Desktop-widget editing got smarter: movable panels step aside while you
  edit (their zones follow them back), stacked widgets resolve from a Layers
  button, resize handles preview live. `inir background setEditMode` for
  scripts.
- AI providers expose live model catalogs instead of hardcoded lists:
  health, modalities, free/local state, and a picker that filters
  Recommended, Free, Local, Vision and Coding rather than asking you to type
  model IDs.
- Voice input is provider-neutral: local whisper.cpp first, then whatever
  transcription backend you have connected. Keys stay in the keyring.
- `inir dev list/open/close/current` navigates shell surfaces and settings
  pages by name.
- Every shell sound is swappable in Settings › General › Sounds, with
  preview, per-event files, a master volume and an `audio playEvent` IPC.
- ZZZ, the sixth global style: poster plates, square or round shape mode,
  wallpaper-hue-locked surfaces, routed through the whole shell.
- A dashboard hub panel: three configurable columns of greeting, agenda,
  notifications, todo, notes, media, weather, system usage and the GitHub
  heatmap. `dashboard` IPC target.
- Bar styles islands, scenic and frame join Classic, with a preset gallery
  of live mini-mockups.
- A configurable Material 3 bar adds tonal widget groups, an in-bar dock,
  media and system resources, delayed tooltips, tray menus, and matching
  Settings controls. Window focus indicators now follow Niri focus changes
  without dropping out after repeated switches.
- The pill bar, a fifth bar style: a morphing centre island that rests as a
  clock and grows into workspaces, mixer, launcher, recorder and the rest as
  you hover, docks flush in game mode, and hosts its own OSD and toasts.
  Nearly every part of it is configurable, down to each kanji. Design
  language adapted from Ricelin, credited in the README. `pill` IPC target.
- Screen recording now supports no audio, system audio, microphone or a live
  system-plus-microphone mix. Both settings families expose source selection,
  runtime fallback state and the same profile used by the recorder surfaces.
- The island skin can dress the dock, both sidebars and search; Settings ›
  Interface › Islands tunes radius, opacity, shadow and frosted-glass blur
  in one place, and Settings › Appearance › Ricelin gathers the whole
  washi-and-flame dialect on one page. All of it opt-in.
- A workspace edge strip: compact grouped rail with stable landscape previews,
  selected-card app summaries, explicit workspace and window focus controls,
  drag-to-move, hold-to-close and MPRIS media controls. It centers itself inside
  the free edge lane, yields bars, docks and same-edge sidebars, and dismisses
  from the visible surface instead of trapping the pointer in transparent space.
  Narrow outputs keep the rail and drop the flyout. `workspaceStrip` IPC target.
- YT Music rebuilt on InnerTube: cookie-less search, home, radio and synced
  lyrics; playback stays on mpv/MPRIS.
- An autostart manager that reads and writes niri's own
  `config.d/50-startup.kdl` instead of inventing a second startup system.
- A news tab in the left sidebar: Google News RSS, city follows Weather, no
  API key.
- New desktop widgets: system uptime and a news ticker, plus a toggle
  overview and per-widget reset in Settings › Widgets.
- `appearance.colorInvert` generates a genuinely complementary palette.
- Flexible bar spacers with per-instance weight (#174).
- Intel GPU readings in the resource monitor via `intel_gpu_top`.
- Pinned clipboard entries: Ctrl+P keeps the token you paste all week at the
  top, and pins survive the history rotating past them. Both families.
- Notification counts on dock icons, and scrolling an icon walks that app's
  windows.
- Quiet hours: popups stay silent in your nightly window, history still
  collects them for the morning. Both families.
- Sidebars are modular: reorder the right sidebar's sections, resize its
  flexible zones and arrange left tabs (Settings › Sidebars › Arrange), and
  both sidebars can contract to fit their content instead of holding blank
  panels.
- The snip menu remembers your last action and shape; recording never
  sticks as the default.
- Laptops get separate idle timeouts on battery. Desktops never see the
  option.
- Search the waffle notification history, once you have enough of it to
  bother.
- An AI settings page in both families (setup checklist, one-click
  providers, system prompt, tools, privacy, voice input), and the AI sidebar
  gains conversation history and voice dictation. Waffle previously had none
  of these controls at all.
- World Clock toggle in Settings › Panels, region-adaptive accent sampling,
  and Waffle menu icon alignment.
- Video and GIF wallpapers pause on battery power — every surface that
  plays them (desktop, backdrop, lock screen, both families) freezes on the
  current frame while unplugged. On by default; Settings › Background turns
  it off if you'd rather spend the charge.
- The desktop media widget has three synchronized lyrics layouts, including
  compact, split and expandable views. Lyrics are fetched only while a lyrics
  surface is visible.

### Changed
- Focused Settings groups pages into category cards, opens with an account
  header, and shows an index of the current page's sections beside it.
- Pill notifications and OSD can stay inside the resting capsule instead of
  expanding into a larger card. The alternate mode lives in both Pill settings
  sections.
- Fresh installs now start with the useful signals people expect: weather is
  available in the bar and dashboard, notification sounds are enabled, and
  decorative desktop widgets remain off so the wallpaper stays composed.
  Minimum, Balanced and Full in Welcome refine that baseline without enabling
  provider-backed integrations or overlapping desktop widgets. Workspace Strip
  remains an explicit preview opt-in instead of a default module.
- Alt-Tab now uses Niri's native Recent Windows surface with tuned preview
  timing, highlight padding and corner radius. The iNiR switcher stays available
  as an opt-in module and no longer owns the distributed Alt-Tab keys.
- Welcome fits the screen it opens on. Every step scrolls, the card is sized
  from the display instead of a fixed percentage, and the stepper thins out on
  short laptop panels rather than pushing controls out of reach. Each step now
  carries one heading, and the second step is a starting point you pick before
  appearance and layout, so nothing you choose gets overwritten later.
- The assistant behaves like a shell feature, not an API client: provider
  cards hide endpoints and raw model codes, shell tools run through a
  bounded registry with typed approvals, and arbitrary bash moved behind an
  explicit Advanced mode. Provider setup represents connections;
  `ai.extraModels` is for genuinely custom endpoints.
- Idle CPU, GPU and memory dropped across both families: closed panels
  unload, visualizers stop rendering when unseen, textures decode at the
  size their effects need, and Niri 26.04+ can take over blur. Settings ›
  Effects owns backends, overrides and low-power switches.
- Widget settings cards are organized by task now: Widget, Placement,
  Appearance, Surface, instead of one long pile.
- The desktop clock was rebuilt on the Cookie ink hierarchy, and edit-mode
  quick controls stay inside the screen.
- Kira moves as one character: full-body art everywhere, four new animation
  loops, speech bubbles at her shoulder instead of floating off on their
  own, and reduced motion pauses her.
- Islands wear the same gradient card in every global style; ZZZ used to
  leave the centre groups naked over the wallpaper.
- Hidden bar modules no longer reserve ghost space in their group.
- The right sidebar notification list lost its search field; it crowded the
  list and the waffle center already searches.
- Settings pages slide directionally, retain the five most recently visited
  pages instead of rebuilding every category on return, and start
  non-essential sections collapsed.
- Closed sidebars keep their lightweight Wayland hosts ready for a clean Niri
  entrance, then release their content trees after five idle minutes. Quick
  reopen keeps its state; leaving one closed all afternoon no longer does.
- `inir doctor --perf` now reports the observed Qt Quick renderer, render loop,
  DRM nodes, VA-API and Qt Multimedia state, open media files, and mapped Niri
  layers instead of stopping at process memory.
- The Bar layout-presets grid is gone; each click rewrote five keys and
  could stall the shell. The layout editor covers the same ground.
- Style switches batch their config writes; aurora and angel no longer
  force-enable transparency. Widget plates keep a minimum scrim so text
  stays legible on any wallpaper, and ZZZ separates surfaces by fill
  contrast instead of outline strokes.
- External apps now follow the global style, not just the wallpaper palette.
  ZZZ and Cookie Shapes build their own surface ramps instead of using the
  Material containers, so GTK, Qt, terminals, editors and the rest were left
  on a palette the shell had stopped using. Switching styles re-themes them
  in place without re-extracting colours from the wallpaper.
- iNiR is now GPL-3.0, not MIT. It started as a fork of end-4's
  illogical-impulse, which is GPL-3.0, and that license carries into every
  derivative. The README states the copyright and the upstream terms, and the
  Arch and Nix packages declare GPL-3.0 as well. Nothing changes for you as a
  user: iNiR was free software before and stays free software.
- Public documentation now lives in the GitHub Wiki as plain Markdown. The
  repository keeps the source pages and a local sync helper instead of a
  second MkDocs and GitHub Pages build pipeline.

### Fixed
- `Super+Q` now keeps the window captured when the keybind fires through the
  confirmation and immediate-close paths instead of consulting a later cached
  focus snapshot that could target another window.
- GTK file choosers and other long-lived portal dialogs now reload generated
  colours when the palette changes. Font synchronization also reconciles GTK,
  KDE and XSettings at startup, and `inir doctor` reports missing configured
  families instead of allowing silent fallback.
- App theming ran four times per action instead of once. Three code paths
  each spawned their own pass over every target, so a single wallpaper or
  theme change sent four parallel waves through GTK, chromium, spicetify and
  the rest. The theming logs also grew without limit — 25 MB on a long-lived
  install — and are now capped.
- Picking a global style from Waffle settings applies the same bar corner
  style as ii instead of leaving whatever was set. Cookie Shapes reached the
  command palette and stopped inheriting Material's corner style.
- `inir ipc globalActions` answered "Target not found" until the command
  palette had been opened at least once in that session.
- Backspace inside a settings field no longer navigates away and discards
  what you typed. Panel opacity keeps the panel readable at its lowest value.
- Entering fullscreen no longer stretches the Pill bar across the display.
  Automatic Game Mode hides the resting capsule and still lets transient Pill
  feedback appear; the wide game face is reserved for explicit manual mode.
- The Pill bar now honors the same output allowlist as the classic bar instead
  of creating reserve and overlay surfaces on every connected monitor.
- Desktop-widget power saving is scoped to the widget's own output on Niri. A
  fullscreen window on one monitor no longer pauses widgets on another;
  explicit manual Game Mode remains global.
- Workspace indicators rebuild cleanly after config reloads instead of feeding
  transient undefined values into typed QML properties. The indicator row also
  waits for the final workspace count before laying out, so a reload no longer
  flashes a row wider than the bar reserved for it.
- Settings kept accepting changes that were never written after a failed save.
  A config write that the file layer rejected left the shell believing a write
  was still in flight, which silently froze every later save and every reload
  until the next restart. Writes now always resolve, retry twice, and say so in
  the log when they cannot.
- Wallpaper grids no longer rebuild against a half-loaded folder. Opening a
  subfolder in Quick settings, Waffle Background or the wallpaper selector used
  to briefly show the previous folder's thumbnails, or an empty grid, before
  settling.
- The Material 3 bar resource meters stopped updating after a few minutes.
  The widget never registered as a permanent reader, so system polling
  auto-stopped underneath it while it was still on screen.
- Clipboard history survives rapid copying. Overlapping refreshes are queued
  instead of racing each other, and a read that loses to `cliphist` mid-write
  is retried rather than logged as a failure.
- Typing an icon name in Bar settings no longer saves on every keystroke.
  Each prefix was persisted and resolved as a real icon, filling the log with
  failures for names nobody asked for.
- Optional Kira art updates are staged and verified before installation, keep
  the shell-owned manifest untouched, and repair missing or corrupt assets even
  when the published release tag has not changed.
- A missing or malformed Kira manifest no longer makes every mascot placement
  disappear. Core surfaces keep a safe fallback pose, and the distribution
  check now rejects payloads without a valid runtime manifest.
- Screen Time tracks the whole enabled session instead of starting when its
  sidebar page first opens, initializes correctly when enabled after startup,
  pauses after five minutes without input, keeps multi-day ranges current
  without rereading history every poll, and serializes range requests instead
  of mixing their results. Hour selection is reliable inside the scrolling
  sidebar, long app
  names stay inside the panel, and disabling the ii widget now stops tracking
  as the switch implies.
- Dense Settings categories no longer rebuild on every revisit. The selected
  page loads synchronously, recent pages stay in a bounded LRU cache, and the
  previous page remains visible until the replacement is ready.
- Video wallpapers use cached first frames in the boot greeting and wallpaper
  pan editor instead of being passed to `Image` and producing decode errors.
- Wallpaper launcher cards retain their original inset and accent treatment;
  video entries use high-resolution cached frames instead of a second embedded
  playback pipeline, eliminating jagged card previews and coloured edge strips.
- Hybrid-GPU users who disable GPU monitoring keep VAAPI decoding on the Mesa
  iGPU instead of silently forcing every Qt Multimedia video through software;
  explicit user overrides remain untouched.
- Cancelling or applying a wallpaper while an awww preview is still running no
  longer lets that stale preview finish last and repaint the wrong image.
- Material and Aurora backdrop styles no longer keep two video decoders loaded
  for the same wallpaper when only one style can be visible. A backdrop with
  animation disabled now uses its cached representative frame and releases
  FFmpeg entirely instead of retaining a paused fullscreen decoder.
- Kira keeps the same art family throughout each companion visit, and her
  downscaled sprites use smooth mipmapped filtering instead of serrated edges.
- Applications launched through `ShellExec` now run as detached transient
  services. The shell no longer retains one waiting Bash wrapper per app, so
  app lifetime and memory accounting stay outside `inir.service`.
- Bar rebuilds log clean, and orientation changes no longer install two
  animations on the same corner radius.
- Sidebars survive rapid close/reopen cycles, can stay open together, honor
  the selected entrance animation, and remember searches, conversations and
  navigation state after closing.
- The first region-selector shortcut after startup no longer opens and
  immediately dismisses itself.
- Screenshot buttons no longer inherit stale snip state from the last
  record or Lens use.
- AI tool calls complete now, on every provider: oversized tool results,
  silently dropped follow-ups and unparsed OpenAI-format `tool_calls` are
  all gone, and search is only offered where it exists.
- AI catalog models stop failing with raw authentication errors; public
  catalogs browse without keys and per-request failures no longer poison a
  stored key.
- AI chat fits the normal sidebar width without code blocks widening it,
  and the model popup stays inside the chat surface.
- The clipboard stops pasting raw browser HTML in front of your text
  (migration 032), always refreshes and opens at the most recent entry, and
  pinning is finally two-way, in both families.
- Fullscreen windows actually hide the wallpaper under them, per monitor,
  and Kira no longer floats over fullscreen Niri windows.
- Writing a whole config section (what Reset to defaults does) no longer
  drops the keys the payload left out.
- Settings remembers where you were when pages unload, including the
  standalone window.
- Explicit Island or Ricelin surfaces no longer mix visual dialects with
  ZZZ chrome, Aurora glass or Angel borders.
- Thumbnail generation no longer inflates the shell service's memory
  indefinitely, and non-ASCII filenames finally get thumbnails at all: the
  hash was percent-encoding code points while every consumer encoded UTF-8
  bytes (#199).
- Native dock blur is visible and shape-accurate.
- Cookie desktop-widget backgrounds obey their opacity, border and radius
  controls, and appearance controls across all widgets do what they claim
  (no more sliders showing `10000%`).
- VRR is a three-way choice now: off, on demand, or always (Settings ›
  Compositor › Displays), and on demand ships the window rule that makes it
  do anything at all (#202).
- Typing in the overview search no longer breeds calculator processes,
  about 33 qalc spawns a second at its peak (#199).
- Bar workspace clicks and scrolls target that bar's own monitor (#199),
  and mic volume tracks outside changes after being adjusted in the shell
  (#199).
- A wrong wifi password no longer breaks the retry prompt, and the wifi
  icon stops claiming full strength after disconnecting (#200).
- Screen changes stop leaking brightness monitors that respawned ddcutil
  (#200), and the Super-tap daemon survives keyboards coming and going
  (#200).
- The high-memory warning could never fire: wrong process, nonexistent
  function. `inir memory stats` reports real numbers now (#199, #203).
- Fresh installs create the notes and notification stores; AI wallpaper
  categorization handles quoted filenames; thumbnail logs moved out of
  `/tmp` (#199, #200).
- Dead mpvpaper restore-script machinery removed from wallpaper switching;
  it also embedded unescaped filenames in an executable script (#201).
- KDE's paused browser bridge no longer duplicates the desktop media card
  while a browser is publishing the real track.
- `inir doctor` trusts niri's validator exit status instead of grepping for
  a word current releases stopped printing.
- Bar SIGSEGV when a new PipeWire stream appeared (#190): binding loop
  replaced with imperative recomputation.
- Dark/light choice persists through palette regeneration (#178, partial),
  overview search text no longer clips with scaled fonts (#179), screen
  recording honors the configured acceleration mode (#181), and `flake.nix`
  ships a working NixOS/Home Manager payload (#186).
- Lock screen no longer crashes on screen sleep or disconnect, and `lock`
  IPC honors `lock.useHyprlock` (#176).
- Wi-Fi state parses correctly on non-English locales (`LANG=C`).
- The Reddit sidebar panel is gone; the API returns 403 without a per-user
  OAuth app. Migration drops `sidebar.reddit`.
- `workspaceStrip` seeds on fresh installs and family switches; region
  selector and angel theme editor recover from loader mistakes; YT Music
  processes start lazily; background widgets fix a binding loop, an empty
  media widget and a stuck popup size; AI chat and the command palette stop
  leaking QML objects on teardown; and the ZZZ style pass cleaned up its
  last unwashed corners.

### Issues / PRs
- Fixed [#174](https://github.com/snowarch/iNiR/issues/174), [#178](https://github.com/snowarch/iNiR/issues/178), [#179](https://github.com/snowarch/iNiR/issues/179), [#181](https://github.com/snowarch/iNiR/issues/181), [#190](https://github.com/snowarch/iNiR/issues/190), [#202](https://github.com/snowarch/iNiR/issues/202).
- Included contributions from [#176](https://github.com/snowarch/iNiR/pull/176), [#186](https://github.com/snowarch/iNiR/pull/186), [#199](https://github.com/snowarch/iNiR/pull/199), [#200](https://github.com/snowarch/iNiR/pull/200), [#201](https://github.com/snowarch/iNiR/pull/201), [#203](https://github.com/snowarch/iNiR/pull/203).

### Contributors
Thanks to [@owarizz](https://github.com/owarizz) for a long run of correctness and resilience fixes: thumbnail hashing, the qalc spawn loop, multi-monitor workspace switching, the mic binding, the wifi retry prompt, the brightness monitor leak, the Super-tap daemon, the memfd counter, and the removal of the dead mpvpaper restore-script machinery ([#199](https://github.com/snowarch/iNiR/pull/199), [#200](https://github.com/snowarch/iNiR/pull/200), [#201](https://github.com/snowarch/iNiR/pull/201), [#203](https://github.com/snowarch/iNiR/pull/203)); [@xdvi](https://github.com/xdvi) for the lock screen crash guard and `lock.useHyprlock` handling ([#176](https://github.com/snowarch/iNiR/pull/176)); and [@Pigbuy](https://github.com/Pigbuy) for repairing the NixOS and Home Manager payload in `flake.nix` ([#186](https://github.com/snowarch/iNiR/pull/186)).

Thanks also to [@Gergish001](https://github.com/Gergish001) for the flexible spacer request ([#174](https://github.com/snowarch/iNiR/issues/174)), [@dvytvs](https://github.com/dvytvs) for the VRR flickering report that turned the switch into a three-way choice ([#202](https://github.com/snowarch/iNiR/issues/202)), and [@tvvano16-dotcom](https://github.com/tvvano16-dotcom) ([#178](https://github.com/snowarch/iNiR/issues/178)), [@KiriVaelorn](https://github.com/KiriVaelorn) ([#179](https://github.com/snowarch/iNiR/issues/179)), [@vkleshnin](https://github.com/vkleshnin) ([#181](https://github.com/snowarch/iNiR/issues/181)) and [@Haretsu-Kimagure](https://github.com/Haretsu-Kimagure) ([#190](https://github.com/snowarch/iNiR/issues/190)) for the reports behind the dark-mode, overview search, recording acceleration and PipeWire crash fixes.

## [2.27.0] - 2026-06-11

Screenshots grew a native annotation editor, the AI chat got a real model picker, the overview learned to be an app grid, and browser media finally shows up in the players list.

### Added
- **Native annotation editor**: the screenshot Edit action opens an in-shell QML editor instead of shelling out to swappy/satty (which remain available as a fallback toggle).
- **Smart flexible spacers**: `bar.layout.spacerMode` — smart (elastic on the edges, fixed gap inside centre pills), always elastic, or fixed width. Configurable from Settings next to the spacer width.
- **Unified snip menu** on `Ctrl+Shift+S`: copy, edit, search, OCR, and record from one surface. Migration 030 updates the keybind.
- **All-apps grid in the overview**: optional replacement for workspace previews — a scrollable grid of every installed app, alphabetical or grouped by category.
- **Searchable AI model picker**: the model pill in the AI chat morphs open into a searchable, provider-grouped list with key/local indicators, plus provider presets.
- **Detailed weather forecast panel** in both panel families.
- **Browser MPRIS via plasma-browser-integration**: browser tabs show up as media players. Migration 029 wires it up.
- **Opt-in auto light/dark** scheme from wallpaper brightness.
- **Background vignette and bar effects** rendered over the workspace.
- **Experimental NixOS support** (flake), plus assorted settings fixes that rode along.

### Changed
- Settings navigation category headers use the accent color with animated transitions instead of divider lines.
- `make install` rewrites the systemd cleanup path, and repo-linked installs protect the systemd unit from local rewrites.

### Fixed
- App launcher desktop entry execution.
- OSD now shows on all selected outputs, not just one.
- Dock kept showing a pinned app as running (indicator + preview) after its last window closed, until an unrelated focus change. Window state is now published reactively per app.
- AI model picker popup rendered without a background (it was stacked under the empty-state placeholder) and could overflow the sidebar edge.
- GTK3 apps were partially unthemed: the generated gtk.css used `!important`, which the GTK3 CSS parser rejects declaration by declaration.
- Media player popups flashed (full delegate recreation) on every track change.
- Bar media scroll now also drives the player's PipeWire stream volume when the player has no MPRIS volume support, and no longer applies a stale value after the active player changes.
- NixOS/Home Manager flake modules failed evaluation (options merged via mkMerge); `homeManagerModules` alias added.
- Clipboard selected-item text stays readable on any palette.
- Theme apply no longer leaves a resident Chrome process behind.
- CustomIcon no longer tries to load empty sources.
- Annotation editor export.

## [2.26.0] - 2026-06-05

Release with the new bar layout, Screen Time, World Clock, the settings polish pass, better diagnostics, and a pile of fixes that should have been boring but weren't.

### Added
- **Modular bar layout**: five zones (`left`, `centerLeft`, `center`, `centerRight`, `right`) with a drag editor in Settings. Existing users keep the classic layout unless they change it. Migration 028 is intentionally disabled, because rewriting user bars during update is how desktops become modern art.
- **Screen Time**: optional app usage tracking in the right sidebar and waffle Action Center. Includes daily totals, 3/14 day ranges, hourly charts, and per-app drill-down for each hour.
- **World Clock widget**: sidebar-left widget with live IANA timezones, local highlighting, seconds/date toggles, and Settings UI for add/remove/reorder.
- **Bar media marquee**: long track titles scroll smoothly, pause on hover, and resume when the cursor leaves.
- **Wallpaper shuffle controls**: Settings can enable automatic wallpaper shuffle, interval, optional folder, and whether colors regenerate on each shuffle.
- **`inir logs --debug`** and better `inir logs --full` handling for when normal logs are being shy.
- **Settings navigation IPC**: `settingsNav` can jump to a page, report current page, or return page count.
- **Local doc/code verifier**: `scripts/verify-docs.sh` checks public docs against IPC/service/config facts so the wiki stops drifting into folklore.
- **Filled speaker icons** for volume states.

### Changed
- Settings got the full polish pass: denser pages, compact rows, tighter headers, subtle groups, compact chips, a responsive card layout, Ctrl+F search focus, faster collapse, less preload cost, and category/nav motion that no longer feels half-asleep.
- Bar geometry is configurable: height, opacity, modular order, taskbar placement, and safer active-window sizing.
- Motion/style tokens are more consistent across the shell: physical Class-B motion, centralized hover colors, snappier press feedback, cleaner aurora hover fills, and less random one-off animation sludge.
- Dock/taskbar window tracking is stricter on Niri. Stale Wayland handles are dropped instead of keeping closed apps around like bad memories.
- App icon resolution now preserves app branding for Cursor, Windsurf, Vesktop, Electron apps, and absolute icon paths.
- Right sidebar compact mode now includes Screen Time when the feature is enabled.
- Right sidebar and BottomWidgetGroup stay loaded across open/close so reopening stops feeling like waking a laptop from 2009.
- Notepad tabs persist across restarts and tab switches.
- Widget power logic stops pausing desktop widgets for every random window.
- Setup/dist paths keep Millennium opt-in instead of dragging it in by default.
- Niri defaults stop using the legacy shell spawn-at-startup path.
- Docs and wiki pages were refreshed for modules, config keys, services, IPC, setup, panel families, wallpaper, and release notes.

### Fixed
- Disabled bar layout migration 028 so updates do not delete old layout keys or rewrite existing user config.
- Fixed Screen Time persistence and hourly attribution when a tick crosses an hour boundary.
- Fixed Screen Time showing in sidebar layouts while tracking was disabled.
- Fixed notification layout/polish loops and clipboard copying in ii notification popups.
- Fixed bar active-window titles resizing center modules.
- Fixed bar spacing between network and bluetooth indicators.
- Fixed bar taskbar height/focused-state alignment.
- Fixed dock previews and taskbar previews using `file://` icon paths correctly.
- Fixed dock item open/close transitions for different orientations.
- Fixed dock preview closing/focus indicators when apps close.
- Fixed SongRec discarding successful recognition results from newer compact JSON output.
- Fixed doctor/ABI rebuild paths that could hang or leave vague advice.
- Fixed BottomWidgetGroup and compact sidebar preload/height issues.
- Fixed media popup placeholder binding loop.
- Fixed media popup shadow radius matching the target shape.
- Fixed waffle clipboard double-loading and notification hover propagation.
- Fixed Waffle CalendarWidget radius to use the shared Looks token.
- Fixed boot-time theme, icon, and power-profile application when config is not fully ready yet.
- Fixed AppSearch desktop entry matching so token overlap does not grab the wrong app as easily.
- Fixed libopus codec label in the recorder/settings checks.

### Notes
- Screen Time is opt-in. It stores local JSON under the iNiR state path and does not send anything anywhere. Revolutionary concept, apparently.
- `quickshell` from official repos is still the intended package path; the AUR compile treadmill can rest.

## [2.25.2] - 2026-05-27

Performance and polish release. Boot time dropped ~31% (QML parsing 2.83s → 1.95s) by splitting `qs.services` into core + deferred modules and deferring 17 singletons past the first frame. The shell now auto-dims when power saving kicks in, launched apps stop showing up as "inir" in task managers, and most UI transitions got the organic morphing treatment — nothing pops in or out anymore.

### Added
- **MemoryPressureService** *(#164)*: self-healing garbage collection for the JSGC heap leak. Monitors RSS at 5-minute intervals, triggers a `gc()` sweep when growth exceeds 40 MB between samples, and notifies the user instead of auto-restarting — they decide when to restart. IPC target `memory` for external integration.
- **Shell desaturation effect**: new `Appearance.shellDesaturation` token (0.0–1.0) that applies a configurable grayscale effect to all shell panels. Desktop widgets show a visual desaturation when paused by the power manager, so the user can tell at a glance which surfaces are sleeping.
- **Widget power management**: desktop widgets now pause expensive operations (blur, cava, animations) when compositor windows overlap them. New Settings → Power Saving section in both families lets users control the behavior. WidgetSurface blur layer is gated on visibility to skip offscreen FBO passes entirely.
- **Boot greeting screen**: a short branded splash on first frame while deferred services load in the background. Fades out once Tier 2 services are ready.
- **Shared CavaService** *(#160)*: single cava process shared across all visualizer widgets instead of spawning one per widget. Gated on playback state — process only runs when music is actually playing. Drops expensive bitmap fonts from the cava config.
- **App process scoping** *(#167)*: all apps launched from the shell (`ShellExec`, `AppLauncher`, setup recipes, overlay actions) now run inside their own `systemd-run --user --scope` unit. Mission Center, `systemd-cgls`, and other process inspectors correctly attribute them instead of lumping everything under `inir.service`.
- **Centralized monitor visibility** *(#154)*: Settings → Modules now has a unified panel for enabling/disabling shell surfaces per monitor. Replaces the scattered per-panel visibility toggles.
- **Niri xdg-activation focus-stealing fix**: migration 027 adds `debug { honor-xdg-activation-with-invalid-serial }` to the niri config, fixing focus not transferring to newly launched apps. Also baked into defaults for fresh installs.
- **Split desktop entries**: `inir.desktop` split into separate entries for the shell session and the standalone settings window, so app launchers show both options.

### Changed
- **Boot pipeline**: services split into `qs.services` (61 core singletons — loaded immediately) and `qs.services.deferred` (17 singletons — loaded after first frame). Panel loading uses `source:` + `activeAsync:` instead of blocking `active:`, and four tiers (T0 core, T+0 panels, T+500ms deferred, T+1500ms late) replace the old two-phase boot. Net: QML parsing from 2.83s to ~1.95s, total boot from ~3.2s to ~2.77s.
- **Settings UI redesign**: category nav rail with animated selection indicator, directional page transitions (slide left/right based on navigation direction), search field morphs into results view, no-results state uses a pill instead of blank space, loading states morph into content.
- **Organic morphing pass**: overview entrance/exit uses opacity + scale + translate instead of instant show/hide. Alt-switcher active indicators animate between positions. Selection chips, dock dots, taskbar indicators, and the clock hour hand all use squish morphing. Family transitions are now continuous — no frames where both families are visible simultaneously.
- **Wallpaper blur gating**: blur layer is now disabled entirely when the wallpaper is hidden behind fullscreen windows, and the QML blur pass is skipped when the compositor already provides equivalent blurring. Saves ~30 MB VRAM on average.
- **VRAM reductions**: blur downsampling factor increased, unused FBO passes eliminated, WidgetSurface blur layer only allocates when both visible and enabled.
- **ABI mismatch handling**: in service mode, the shell now attempts a noninteractive rebuild before failing, and shows manual instructions when sudo isn't available. Conflicting packages are removed before quickshell-git installs. Doctor shows full build progress during interactive ABI rebuilds.
- **Distribution**: Fedora 44+ and Debian package lists updated. Arch `awww` package name corrected. `millennium-bin` moved to optdepends on the dist path too (already done for inir-shell in 2.25.1).

### Fixed
- **GTK4 theme parser warnings** *(#170)*: CSS generation now uses `@define-color` custom properties instead of inline color functions. Removed `!important` declarations and `alpha()` calls that GTK4's parser doesn't support — no more `Broken CSS` warnings in the journal.
- **Clock second hand missing** *(#166)*: `secondPrecision` was a gate for the smooth-sweep animation, not for showing the second hand at all. The hand now always renders when the clock style includes it; `secondPrecision` only controls whether it ticks or sweeps. Bar digital clock no longer shows `:ss` when seconds display is off.
- **Launcher apps rendering blurry**: `GDK_SCALE`, `QT_SCALE_FACTOR`, and related DPI environment variables are now unset before launching child processes. They were inherited from the shell's own scaling and caused apps to double-scale.
- **Clipboard layout jump on hover**: hovering a clipboard entry caused a layout reflow from the action buttons appearing. Now uses opacity transition without changing dimensions.
- **Screenshot Esc key scope**: pressing Escape while in the region selector now only closes the screenshot UI, not unrelated background panels that were listening on the same key.
- **Image search broken**: migrated from defunct SauceNAO endpoints to Bing visual search, fixed curl quoting for URLs with special characters, added upload endpoint rotation for reliability.
- **Lock screen memory** *(#163)*: waffle lock surface images now set `cache: false`, preventing Qt from accumulating texture copies across lock/unlock cycles.
- **JSGC pressure**: reduced garbage generation in lock screen, clipboard history, and settings overlay by avoiding unnecessary property re-evaluations and gating timers.
- **Orphaned helper processes**: `inir stop` and service restarts now send SIGTERM to child processes (cava, awww, etc.) that outlived their parent scope. `inir doctor --perf` extended with orphan detection.
- **awww daemon lifecycle**: health check switched from socket probe to a lightweight query, daemon started per-display in its own systemd scope instead of a single shared instance.
- **Persistent storage first-run**: `mkdir` for the persistent state directory now uses `Process.execDetached()` instead of blocking the shell on first launch.
- **Duplicate Mod+Shift+L keybind** *(#151)*: lock and layout-cycle were both bound to the same combo. Layout-cycle moved to a non-conflicting keybind.
- **GTK CSS `!important` and `alpha()`**: removed invalid CSS constructs from the generated GTK3/4 stylesheets that triggered parser warnings in GTK4 apps.

### Issues
- Fixes [#166](https://github.com/snowarch/iNiR/issues/166), [#170](https://github.com/snowarch/iNiR/issues/170).
- Addresses [#160](https://github.com/snowarch/iNiR/issues/160), [#163](https://github.com/snowarch/iNiR/issues/163), [#164](https://github.com/snowarch/iNiR/issues/164), [#167](https://github.com/snowarch/iNiR/issues/167).
- Resolves [#151](https://github.com/snowarch/iNiR/issues/151), [#154](https://github.com/snowarch/iNiR/issues/154).

## [2.25.1] - 2026-05-20

Quickshell 0.3 + Qt 6.11.1 compatibility release. Fixes the #1 regression (settings not persisting) and several related issues surfaced by the update.

### Fixed
- **Config writes not persisting across reload** *(#150)*: QS 0.3's JsonAdapter no longer emits `onSaved` when nested JsonObjects are mutated via JS assignment. Now uses `writeAdapter()` as primary (emits proper QObject property signals for 2400+ consumers) with an in-memory JSON mirror as fallback when `onSaved` doesn't fire within 2s. Mirror is initialized from disk on load and updated synchronously on every `setNestedValue`.
- **Static wallpaper (JPG/PNG) crash** *(#146)*: disabled `mipmap: true` on WallpaperCrossfader Image slots. Qt 6.11's multithreaded mipmap generator has a race condition causing segfaults on large images. Mipmap is unnecessary for screen-sized rendering.
- **AwwwBackend binary detection failures** *(#148)*: probe now checks `/usr/bin/awww` directly instead of relying on login shell (`bash -lc`). Fixes false "binaries unavailable" on setups where PATH isn't populated in login shells.
- **ABI check crash-loops the service**: when running as systemd service (`--session`), the ABI mismatch handler now attempts a noninteractive rebuild before exiting. Prevents indefinite crash loops after a Qt patch bump.
- **Parallax pixelation**: wallpaper `sourceSize` no longer multiplied by parallax scale — was causing CPU upscaling and blurry rendering. GPU handles the zoom cleanly.
- **Parallax widget positions**: widget canvas now uses `Translate` transform instead of oversized anchors. Widgets stay screen-sized and correctly positioned regardless of parallax state.
- **Widget border bleeding background**: separated border into its own Rectangle overlay in WidgetSurface. Qt's antialiasing on transparent Rectangles with borders no longer causes visible fills.
- **Widget blur toggle re-enabling on reload**: fallback value was `true`, causing the toggle to flip back ON every config reload. Now defaults to `false`.
- **Widget blur activating on upgrade**: `useBlur` schema default changed from `true` to `false` so existing users don't get blur forced on after updating.
- **Edit mode cursor flicker**: resize handle MouseArea now only tracks hover when the widget itself has focus, preventing cursor shape changes when hovering the bar.
- **Binding loops**: fixed in AbstractBackgroundWidget (overflow guard) and BarMediaPopup (visible expression).
- **Notification layout**: fixed `padding` reference ambiguity and `contentColumn` anchors in NotificationItem.
- **Installer blocked by steam**: `millennium-bin` moved from hard dependency to optional. Installs no longer fail on systems without multilib/steam.
- **Backdrop mipmap spam**: disabled `mipmap` on wallpaper-sized Backdrop images (blurred anyway, was generating excessive QSGPlainTexture warnings).

### Added
- **Flatpak app launcher fallback** *(#149)*: `AppLauncher.launch()` now tries `DesktopEntries.heuristicLookup()` for single-word commands. Flatpak apps with `.desktop` files launch correctly even when the binary isn't in PATH.
- **ShellId pragma for QS 0.3**: pinned `pragma ShellId inir` so symlinked configs don't get different shell IDs after QS stopped canonicalizing paths.
- **`inir logs --full`**: new flag reads the binary qslog directly, bypassing `QT_LOGGING_RULES` filtering. Essential for debugging since journalctl hides real errors.
- **Sidebar date format**: GlanceHeader now respects `Config.options.time.dateFormat` when configured, falling back to style-appropriate defaults.

## [2.25.0] - 2026-05-16

2.25 is the desktop widgets release. They finally work — edit mode, custom widgets, resize, persistence, the whole thing. The color pipeline got its biggest architectural change in a while with app-palette, and the shell now actually reads the wallpaper to pick text colors instead of guessing. Also, Steam theming moved to Millennium because Adwaita for Steam is dead.

![Desktop widgets edit mode](docs/assets/desktop-widgets.png)

### Added
- **Desktop widgets v2**: complete rewrite of the widget system. Edit mode (shown above) with a manager panel, IPC-driven config persistence, resize handles, zone placement, custom widget pipeline with a real SDK (`setSource` for required props, schema key declaration), and popover chips redesigned with `SelectionGroupButton` + `GridLayout`. Fixed approximately 15 critical bugs along the way — VME segfaults, stale-text config overwrites, loader feedback loops, edit controls eating their own clicks, widgets spawning at top-left, zone placement breaking on resize. The kind of PR that needs therapy afterward.
- **Audio visualizer desktop widget**: waveform/spectrum visualizer as a background desktop widget. Configurable type and position across all presets.
- **App palette** (`app-palette.json`): semantic intermediate color layer between raw Material You tokens and external apps. Provides contrast-safe tokens (`app_background`, `app_surface`, `app_headerbar_bg`, `app_selection`, `app_border_subtle`, etc.) derived from M3 surface/primary with readable-contrast enforcement (WCAG 4.5:1 minimum). All shell/python theming modules (GTK, Chrome, Spicetify, editors, Zed, Pear Desktop, SDDM, terminals, system24) and matugen templates now prefer app-palette with graceful fallback.
- **Brightness-aware widget text**: desktop widgets analyze the actual wallpaper region behind them (grayscale average) to pick light/dark text with accent tinting, instead of relying on the global dark/light mode. New `--color-only` mode in the image analysis script does position-aware color without the full region search. Widgets re-analyze on drag end and wallpaper change.
- **Recording OSD redesign**: redesigned Recorder widget with a real timer, status bar, and game mode section. Auto-hide behavior with `Mod+Shift+R` keybind. Multi-indicator support with `mediaEnabled` toggle. MediaIndicator and MediaOSD layout polished.
- **Clipboard navigate mode**: keyboard navigation in the clipboard panel. HTML display cleanup, copy operation preserves cursor position. Also added HTML and Unicode sanitization helpers so pasted content doesn't inject garbage.
- **Sidebar requested-widget navigation**: any component can now request a specific sidebar tab by type (e.g. `"notepad"`) through `GlobalStates.sidebarRightRequestedWidget` without reaching into Persistent state. Both sidebar layouts listen and switch accordingly. Bar notepad button uses this instead of hardcoded tab indices.
- **Notepad context menu**: right-click context menu in the notepad widget, themed selection colors, and persistent selection so you don't lose your highlight when the sidebar loses focus.
- **Cava configuration**: Settings UI for cava process parameters (sensitivity, bars, framerate, stereo) with live apply. Both ii and waffle settings families. Cava colors now generated from the theme palette.
- **Configurable wave visualizer opacity**: global wave opacity in Advanced Settings (cava section) + per-widget override in the desktop visualizer edit popover. Media player wave visualizers inherit the global value automatically.
- **Settings UI for file paths**: screenshot/recording filename formats, wallpapers directory, and booru download paths now editable from Settings.
- **Lock screen widget customization**: configurable widgets on the lock screen.
- **Notepad tabs in sidebar**: right sidebar notepad now supports multiple tabs.
- **Background widget auto-fade**: desktop widgets fade when compositor windows overlap them, keeping them unobtrusive during work.
- **Widget edit mode polish**: scrim overlay, repainted grid canvas, zone occupancy indicators with widget icons and direction arrows, placement strategy badges on widget labels. Drag behavior fixed — release guard, zone snap removed (zones cover entire screen so auto-snap was always wrong).
- **Custom AI provider management** *(#134)*: add, edit, and delete custom AI providers from Settings → Services. Auto-detects API format from endpoint URL. New Anthropic Messages API strategy (SSE streaming, x-api-key auth) and OpenAI Responses API strategy. Extra models moved from hardcoded to `config.json` entries with cross-process sync via `configChanged` signal. Settings UI reworked with `ConfigSelectionArray` format selector, format icons and badge pills on provider list items, and improved empty state. Sidebar AI indicators (model, tool) are now clickable — prefill the corresponding `/command` to trigger autocomplete. Settings gear shortcut and dynamic placeholder text.
- **Setup recipes framework** *(#138)*: auto-discovered `/setup-*` launcher actions backed by self-contained, idempotent shell scripts in `scripts/setup/`. Metadata scanner (`_scan.sh`) emits JSON for QML — adding a `.sh` file is enough, no QML changes or restart needed. Shared `_lib.sh` helper with distro detection, progress notifications, and package helpers. First recipe: `spotify.sh` (AUR/Flatpak install, Spicetify + Marketplace). Gated behind `enableSetup` config toggle.

### Changed
- **SDDM pixel theme migrated to Qt6** *(#137)*: `QtGraphicalEffects` → `Qt5Compat.GraphicalEffects`, metadata rewritten from `[Desktop Entry]` to `[SddmGreeterTheme]` format with `QtVersion=6`.
- **Steam theming moved to Millennium**: Adwaita for Steam is deprecated; theming now goes through Millennium's Material-Theme plugin. Updated translations across all locales.
- **Aurora configurable glass transparency**: style editor now exposes glass opacity. Fixed live reactivity that was broken because Config.revision wasn't being used as a dependency.
- **Doctor TUI overhaul**: animated steps with palette-aware badges, dot threshold, tagline centering. All deps now required (wlsunset added). Font list cleanup. Quickconfig buttons theme-adaptive. Compact output.
- **switchwall performance**: batched 24 individual jq config reads into a single mapfile call (62ms → 3ms). Integrated scheme auto-detection into `generate_colors_material.py` (eliminates separate process spawn, saves ~585ms). Net: ~904ms → ~760ms per wallpaper change.
- **Wallpaper selector performance**: eliminated per-item `magick identify` spawn (thundering herd — N concurrent magick processes on directory open). Lowered thumbnail size from 512px to 256px (4x less memory). Increased batch workers from 1 to 4. Removed per-item OpacityMask FBO.
- **applycolor module runner**: replaced unbounded fork-all with a sliding window (nproc/2, capped at 4) using `ionice -c 3` + `nice -n 10`. New manifest-based enablement skips disabled targets entirely instead of spawning them to self-exit.
- **Dock shadow opacity**: per dark/light mode tuning (0.18/0.35) with spread reset for cleaner appearance.
- **Quick Settings wallpaper section**: Transparency and Colors-only toggles now side-by-side, reducing vertical footprint so the wallpaper thumbnails are more prominent.
- **Debug logging gated behind QS_DEBUG**: ~72 informational `console.log` calls across 29 files converted to a `_log()` helper that only prints when `QS_DEBUG=1`. Error and failure logs remain unconditional.
- **Bar top-left icon defaults to distro logo**: the icon button now shows the detected distro logo instead of a generic symbol.
- **Aurora and Angel default opacity/blur increased**: raised defaults for a more polished out-of-the-box look.
- **Control panel weather**: location toggle replaced with a minimal clickable eye icon to match the adjacent refresh button aesthetic.

### Fixed
- **Dock stale toplevel ghost entries**: NiriService window matching could produce false matches on zero-score entries, and `sortedToplevels` could contain stale compositor entries not present in live ToplevelManager. Both now guarded.
- **Preset theme colors not propagating to external apps** *(#144)*: `FileView.setText()` dropped async writes when `applyPreset()` fired 2-3x rapidly on startup. Replaced 6 FileView instances with a single debounced bash script that writes all generated files atomically. Also added `kde-cli-tools` as a dependency and doctor check — required for Dolphin's "Open With" dialog when `QT_QPA_PLATFORMTHEME=kde`.
- **VSCode theme pipeline**: switched to local extension with `_watch:true` for hot reload — no more toggle hack, no `settings.json` injection on every wallpaper change. Cursor / Windsurf / Antigravity / VSCodium now actually load the theme: forks only register extensions listed in their `extensions.json`, not just present on disk. Strip restores the user's previous theme and removes the registry entry. Legacy `inir.inir-theme-1.0.0` directories cleaned up.
- **Wallhaven panel completely broken**: missing `import Quickshell` in the service. Every code path that called `_log()` aborted with `ReferenceError: Quickshell is not defined` — searches, tag suggestions, tag counts, detail fetches. Same bug found and fixed in `controlPanel/WallpaperSection.qml` (scheme variant chip), then a codebase-wide audit verified no other QML files use the `Quickshell` global without importing the module.
- **Desktop widgets growing off-screen**: media widget gaining an extra MPRIS player (and any other dynamic-height widget) used to push past the screen edge in `free` placement, forcing the user to reposition by hand. Position is now re-clamped automatically when (pos + size) > screen size, without overwriting the saved config — the widget snaps back to its original spot once the content shrinks again.
- **App grids not reflowing on resize**: waffle start menu's pinned + all-apps grids had hard-coded `columns: 6` plus fixed-width buttons, so resizing the menu either clipped buttons (too narrow) or left empty space on the right (too wide). Replaced with `Flow` inside a centered wrapper — columns adapt to width, row stays centered.
- **Overview search row left-clumped when results widen the panel**: `ToolbarTextField` had only an `implicitWidth` so when result cards stretched the container, the input + icons stayed at 360px and everything clumped left. `Layout.fillWidth` lets the input absorb the extra space and keeps the row balanced. Also fixed a copy-paste bug in the result list's `OpacityMask` (`height: x.width` → `.height`) that clipped results vertically.
- **`got operation finished from dropped FileView operation` boot spam**: three independent races where async FileView ops were being cancelled by overlapping reads/writes. `Persistent.qml`'s `writeAdapter()` raced its own `onFileChanged` reload (now gated by `_writeInFlight` like `Config.qml`, with `saveFailed` handling so a failed write doesn't leave the gate stuck). Multiple panel consumers calling `ResourceUsage.ensureRunning()` in their `Component.onCompleted` each triggered a poll, racing 5 `reload()` ops every call (now primes once). `MaterialThemeLoader`'s `reapplyTheme` / `_applyVariant` / `onFileChanged` all called `themeFileView.reload()` directly during boot when the theme pipeline rewrites the JSON several times (now routed through a single 50ms debounce). Drops down from 5+ warnings to 3 residual benign ones.
- **Media artwork sync across shell**: shared resolver now correctly drives all surfaces.
- **Sidebar dynamic padding and angel border**: restored when the border-disable flag was set.
- **Audio mic mute/volume**: backed with `wpctl` instead of unreliable QML PipeWire bindings for the mic path.
- **Booru providers**: waifu.im tag search (case sensitivity), t.alcy.cc fixes, `/toggle-tags` behavior, zerochan rating filter.
- **Recording OSD HoverHandler crash**: undefined `hovered` access.
- **OSD hotZone behavior**: removed autoHideHotZone, keep mask on pill at all times.
- **Notification popup card shadows**: removed shadow that was visually incorrect on transparent backgrounds.
- **Overview dashboard weather layout**: Material 3 chips with Flow layout instead of broken grid.
- **Screenshot clipboard pollution**: previews no longer pollute the clipboard with intermediate screenshot data.
- **Opus audio codec options**: clarified labels in Settings UI.
- **Translation generation hitting ARG_MAX** *(#140)*: `gemini-translate.sh` passed the full `en_US.json` (~228 KB) as a shell argument, exceeding the kernel's 128 KB per-argument limit. Refactored to use jq `--rawfile` and pipe payload to curl via stdin.
- **Weather location leaked in logs**: city name and coordinates were logged in plaintext when `hideLocation` was off. Now always redacted regardless of the UI toggle — logs are persistent and can be shared accidentally.
- **Cava settings UI showing non-functional options**: removed colorSource, gradientCount, barWidth, barSpacing, foreground, and background controls from both ii and waffle settings. These had no consumers — CavaProcess only passes sensitivity/bars/framerate/stereo to the cava process; visual parameters are per-widget by design.
- **Cava config restart race**: `stop()` now waits for process exit before regenerating config and restarting — was the root cause of needing to toggle multiple times for changes to take effect.
- **Lock screen battery percentage**: now shows correctly. Intel CPU temp sensor priority fixed.
- **Notification popup lifetime**: fixed urgency comparison and added configurable `maxPopupLifetime`.
- **Weather widget shape tooltips**: all tooltip variants were triggering at once instead of only the active shape.
- **ConfigSelectionArray undefined assignment**: `onYChanged` could fire before children were populated, assigning `undefined` to a `bool`.
- **Spicetify theme not applying on wallpaper change** *(#138)*: `apply-spicetify-theme.sh` now always calls `spicetify apply` when the watch process is not running, fixing stale theme bundles after wallpaper switch.
- **Spicetify setup recipe failing on existing installs** *(#138)*: stale backup deadlock (version mismatch preventing both restore and backup), wrong `spotify_path` pointing to spotify-launcher expanded dir instead of `/opt/spotify` (AUR). Recipe now auto-detects the correct path and does progressive recovery (backup → restore backup → nuke stale state → retry).
- **Setup recipes not executable via CLI**: `globalActions run` IPC handler required 2 arguments but CLI passed 1. Split into `run(actionId)` and `runWithArgs(actionId, args)`.
- **SDDM Qt VirtualKeyboard hijacking input**: Qt6 greeter loads `qtvirtualkeyboard` by default, stealing all keyboard events from the theme's own input handling and "press any key" transition. Set `InputMethod=` (empty) in the SDDM drop-in config to disable it — our custom `VirtualKeyboard.qml` handles on-screen input.
- **SDDM config not updating on `inir update`**: the installer's `elevate tee` for `/etc/sddm.conf.d/inir-theme.conf` could fail silently during updates, swallowing sudo errors as "non-fatal". Reworked to compare desired vs existing config (skip write if identical), always update settings when ii-pixel is already the active theme, and surface failures with a manual fix command instead of hiding them.
- **Update indicator popup overflowing the bar panel**: monospace commit hashes and branch names pushed the popup past the panel edge. Capped popup content width at 280px with an `Item` wrapper that reports constrained `implicitWidth` to `StyledPopup`, and added `elide` to branch/progress text fields.

### Issues / PRs
- Fixed [#140](https://github.com/snowarch/iNiR/issues/140), [#144](https://github.com/snowarch/iNiR/issues/144).
- Included contributions from [#134](https://github.com/snowarch/iNiR/pull/134), [#137](https://github.com/snowarch/iNiR/pull/137), [#138](https://github.com/snowarch/iNiR/pull/138).

### Contributors
Thanks to [@EldoDvae](https://github.com/EldoDvae) for the SDDM Qt6 migration ([#137](https://github.com/snowarch/iNiR/pull/137)), [@Aurorainic](https://github.com/Aurorainic) for custom AI provider support ([#134](https://github.com/snowarch/iNiR/pull/134)), and [@yukazakiri](https://github.com/yukazakiri) for the setup recipes framework and Spicetify fix ([#138](https://github.com/snowarch/iNiR/pull/138)).

## [2.24.0] - 2026-04-30

2.24 is a practical one: screen recording got real controls, keyboard indicators stopped being noisy, media players behave across ii and waffle, and the update flow is finally visible instead of doing spooky background theater.

### Added
- **Settings UI Easy Mode**: optional curated mode that hides 7 advanced pages from the nav rail (Background, Tools, Services, Advanced, Modules, Waffle Style, Compositor) and trims expert-only sections inside the remaining pages. New `settingsUi.easyMode` config key, opt-in via the title-bar toggle (school/tune icon) in both overlay and window settings, also surfaced in Modules → Settings UI. Search results filter to essentials too. Fresh users pick Easy or Advanced on the welcome wizard. Default Advanced — nobody's existing layout shifts on update.
- **Welcome wizard refresh**: 5 steps got a polish pass. Step 1 gains a "What you'll dial in" preview card (Theme & wallpaper / Layout / Features / Tips) so users see value before they decide to skip. Skip button moved to a top-right ghost link with a tooltip pointing at `inir welcome` so it's recoverable. Step indicator gets per-circle labels and a "Step X of N" counter, past circles are clickable to jump back. Features step expanded with weather widget, bar auto-hide, time-format selector (system/24h/12h) and show-seconds toggle. Ready step replaces the CLI tip card with a "Try it now" action card (pick wallpaper, test notification, show shortcuts cheatsheet, open quick settings — all one-click via existing IPC), and the troubleshooting callout is now a clickable card linking to the wiki guide. Wizard surface uses `colLayer1Base` so Material/Cards styles stay solid even with content transparency on.
- **`inir welcome` CLI**: re-runs the welcome wizard. For users who skipped on first run and now want to flip Easy/Advanced or replay the Try-it-now actions. Reuses the same launch lock pattern as `inir settings-window`.
- **Terminal-visible shell updates**: clicking Update on the iNiR update overlay now launches `setup` in the user's configured terminal (resolved via `AppLauncher.commandFor("terminal")`, falls back to kitty) so the full TUI is visible — progress lines, success/warn/error banners, the snapshot ID, dependency checks, the lot. Output is also tee'd to `update.log` for the diagnostics flow. Auto-closes on success, pauses with "Press Enter to close" on failure so the error doesn't disappear in a flash. Toggle in Settings → Services → "Open terminal during update" or `shellUpdates.openTerminalOnUpdate` in config.json. Default on, off restores the previous silent-background behavior.
- **Animated update phase indicator**: every step in `setup update` now shows a dot row (●●●◉○○○), the step counter `[N/7]`, and either a braille spinner (atomic ops like the git pull, migrations, and shell restart) or a clean header followed by the existing verbose output (file sync, dependency check, python venv). Each spinner step ends with `✓ msg (Xs)` so the elapsed time is visible. Falls back to plain static lines when the output isn't a TTY (e.g. piped to a log file). New helpers `tui_step_start` / `tui_step_done` / `tui_step_fail` / `tui_step_warn` / `tui_step_skip` in `sdata/lib/tui.sh` and `_step_phase_start` / `_step_phase_done` / `_step_phase_header` wrappers in `setup` that write the same `update-status` markers as before.
- **`setup update --simulate`**: walks the seven update phases with the new TUI visuals, sleeps in place of the real ops, writes the same status markers as the real flow. No git pull, no rsync, no migrations, no shell restart — useful for previewing the visuals or exercising the resume-from-status-file logic without touching the install. Shows a "Simulation mode" banner and a final elapsed-time summary. Aliased as `--dry-run`.
- **OSK keep-on-top toggle** *(#135)*: new toolbar button on the on-screen keyboard. When enabled, the OSK re-stacks above launcher / sidebars / overview / settings / etc. as those overlays open, via a brief wlr-layer-shell remap. Default off. Requested by ImDarkos.
- **Bluetooth device-aware icons**: bar, verticalBar and sidebar quick toggles now show a Material Symbol that matches the connected device — headphones, keyboard, mouse, smartphone, watch, gamepad, printer, and friends. Falls back to the generic glyph for unknown devices. Same treatment in the waffle family via the existing `bluetoothDeviceIcon` helper.
- **YAMIS monochrome iconset as an extra**: dirn-typo's `yet-another-monochrome-icon-set` (GPL-3, ~23 MiB). Cloned in user scope, never overrides the active icon theme — pick it from Settings → Appearance → Icon theme. Default-on for fresh installs (auto on `-y`), available via `./setup extras` for existing users, ff-pulled on update if already installed.
- **`inir colorpicker` CLI**: top-level command for the wallpaper color picker, documented alongside the rest of the CLI.
- **Keyboard status indicators across ii and waffle**: Caps Lock, Num Lock, and layout changes now have native shell popups plus compact bar/taskbar indicators, backed by the shared layout service and kernel LED state instead of compositor-specific hacks. Settings live in Settings → General → Time and Waffle Settings → General → Time & Language. Num Lock is available but defaults off now, because keyboards love lying about it on startup.
- **Date format controls finally exposed in settings**: long and short date formats are now editable in both settings families, so clocks can use locale-friendly patterns like `dddd, MMMM dd` without hand-editing config files. The vertical bar keeps its compact numeric day/month display instead of exploding on free-form short-date formats.
- **Screen recording presets and encoder controls**: Settings → Tools → Screen recording and Waffle Settings → Interface → Screen recording now expose quality presets, acceleration mode, fallback behavior, codec, FPS, bitrate, CRF, encoder speed, pixel format, audio codec/source/backend/sample rate, and detected encoder capability. The recorder probes `ffmpeg`, audio sources, render devices, VAAPI/NVENC availability, and picks safer defaults instead of assuming one GPU path fits every machine. Bold strategy avoided.
- **Discord-ready recording compression**: optional post-recording compression creates a separate shareable copy while keeping the original untouched. Target size, max dimension, encoder speed, audio bitrate, and "only if needed" controls live under the same recording settings in both settings families. The compressor uses two-pass H.264 budgeting with a safety margin for Discord's 10/25/50 MB limits, so long clips stop becoming accidental file-transfer boss fights.

### Changed
- **Audio mic via PipeWire native**: removed the 2s `wpctl` polling for mic state and now reads/writes through QS PipeWire bindings directly. Sink-side `wpctl` paths kept as a defensive fallback for USB / device-route edge cases.
- **Standalone-window environment isolation**: settings, waffleSettings, welcome and killDialog now use `INIR_STANDALONE_WINDOW=1` instead of piggybacking on `QS_NO_RELOAD_POPUP`. Fixes the main shell being incorrectly identified as a settings process — which suppressed reload toasts and skipped external theme application. Standalone windows also disable file watching now (single-shot UI doesn't need hot-reload).
- **Keyboard layout handling on Niri**: layout availability now comes from `niri msg -j keyboard-layouts`, so the switcher and panel indicator only show when there is actually more than one layout. The bar spacing also collapses when no keyboard indicators are visible.

### Fixed
- **Media artwork updates across all players**: the shared resolver now drives ii, waffle, overview, sidebars, lock screens, OSDs, control panel, and media popup presets. It keys cache files by artwork URL plus title/artist/album, keeps the current art visible while the next image resolves, cache-busts local `file://` display sources so Qt actually reloads them, and refuses empty cache files. Yes, Qt still needed convincing that the same path can contain new pixels.
- **Plasma Browser Integration / YouTube artwork flashing**: browser-provided temp art like `/tmp/plasma-browser-integration_artwork_*.jpg` is copied into iNiR's cover-art cache before being shown. When Plasma deletes the temp file, the player no longer flashes back to the fallback icon like it got jump-scared.
- **Media controls using one real control path**: bar clicks, vertical bar clicks, sidebars, overview, control panel, lock media, waffle widgets, waffle action center, waffle lock, OSDs, and media popup presets now route previous/next/toggle through `MprisController`. That gives normal MPRIS, YtMusic, and filtered active-player selection the same behavior everywhere, instead of each widget inventing its own tiny chaos engine.
- **YouTube previous/next when Plasma says "nah"**: on Niri, browser YouTube players can fall back to focusing the matching browser window, sending YouTube's Shift+P / Shift+N shortcuts through `wtype`, then restoring focus. It is guarded behind Niri, `wtype`, a matching browser window, and an unlocked session; lock screens won't start steering random browser windows because that would be unhinged.
- **Manual media player selection in the compact sidebar**: selecting another player now survives playback-state churn until that player disappears. The player switcher also uses the default context-menu delegate again, so switching does not depend on a broken `type: "item"` model entry.
- **Media buttons pretending unavailable actions exist**: previous/next buttons now bind to the same capability checks as the controller, including the browser fallback. If a player cannot go next, the UI stops putting on a little theater performance.
- **Media popup startup crash**: `PlayerBase` owns its `Connections` objects as properties now, avoiding the `Cannot assign to non-existent default property` crash from loose `Connections` inside a `QtObject`.
- **Non-waffle media players picking the wrong browser/MPRIS duplicate for cover art**: sidebar, media popup presets, control panel, overview, lock screen, and volume mixer now follow the same deduped active-player selection as the bar popup, so they use the art-capable entry instead of the empty sibling.
- **Shared media cover art flashing back to the fallback icon during track changes**: ii/shared players now keep valid art visible while rechecking/downloading, skip empty-path retries, and ignore aborted checker/downloader exits.
- **Bar resources stuck at "100% memory, 0% rest" until the sidebar opened**: `ResourceUsage.qml` defaulted `memoryTotal=1` with no zero-guard, so the percentage binding evaluated to 100% before the first poll. The poll waited a full `updateInterval` (3s) and `FileView.text()` returned empty on that first call anyway. Now `ensureRunning()` primes `_pollSensors()` synchronously and initial totals start at `0` with a percentage guard.
- **Quickshell grabbing the NVIDIA dGPU on hybrid laptops** *(#136, [discussion #133](https://github.com/snowarch/iNiR/discussions/133))*: even with `resources.monitorGpu=false` skipping the polling (#106), the Vulkan loader still `dlopen`'d `libnvidia-*` during device enumeration, opening the `/dev/nvidia*` fds visible in the issue's lsof. New `apply_gpu_policy()` in the launcher detects hybrid via DRM `boot_vga` and, when the toggle is off, sets `VK_LOADER_DRIVERS_DISABLE=*nvidia*`, `MESA_VK_DEVICE_SELECT=pci-<iGPU>`, `__GLX_VENDOR_LIBRARY_NAME=mesa`, `__VK_LAYER_NV_optimus=non_NVIDIA_only`, `VDPAU_DRIVER=none`, and a few related vars before `QGuiApplication` initialises. One Settings toggle controls both halves. Hard opt-out: `INIR_GPU_FORCE_DEFAULT=1`.
- **Hot-reload SIGSEGV**: shipped Quickshell upstream patch (`patches/quickshell/fix-extension-uaf.patch`) moves extension deletion in `EngineGeneration::destroy()` to after root destruction, fixing the use-after-free in `IpcHandlerRegistry`. Also added `QS_DISABLE_CRASH_HANDLER=1` to the systemd unit so failed reloads stop dumping ~1 MB crash reports into `~/.cache/quickshell/crashes/` on every iteration.
- **Duplicate settings / welcome instances on rapid keypress**: `flock` guard in `open_detached_qml_window()`.
- **Token compliance across settings UI**: hardcoded white / black / orange replaced with the matching token (`colOnLayer0`, `Looks.colors.fg`, `colWarning`). Spinbox schedule never saving (wrong signal name) and disabled toggles rendering as checked are also fixed in the same pass.
- **Material lock screen red-screen artifact on Niri**: material lock kept three legacy `FastBlur` paths (Image, AnimatedImage, Video) alive in the QML tree even when the safe `MultiEffect` pipeline was the actual renderer. Some GPU drivers fail to compile the FastBlur shader and leak a red buffer through, even on invisible items. Switched material lock to the same source → `MultiEffect` shape waffle already used, then gated `source` and `layer.enabled` of the FastBlur paths on `!useSafeBlurPipeline` so they go fully inert on Niri. Hyprland behavior unchanged.
- **Session sleep crashing the shell**: the lock-before-sleep flow had a broken sleep path that took down `inir.service` whenever the system tried to suspend with the lockscreen on. Suspend requests now go through the shared `Session` flow; hibernate visibility kept honest.
- **Color generation firing 2-3× per action, apps coming out washed**: three overlapping bugs. `ThemeService.onReadyChanged` reset the live-regen signature on every Quickshell instance — including the standalone settings window — firing a phantom `regenerateAutoTheme()` on open. Explicit `regenerateAutoTheme()` calls left the debounce primed to fire again ~700 ms later because the signature wasn't synced. And `switchwall.sh` ran `applycolor.sh` internally while the shell's `MaterialThemeLoader` watcher ran it again on the same `colors.json` change — two parallel module waves racing each other through GTK / chromium / spicetify / pear-desktop. Now the signature primes up front, `setAutoRegenTimer` routes through `regenerateAutoTheme`, and the script-side `applycolor.sh` is gone — `theming_modules.log` shows one run per user action instead of 8-12+ per second.
- **Settings overlay → window mode toggle was a no-op**: clicking "Window" in the material settings overlay flipped `overlayMode` then started a 500 ms timer to launch `inir settings-window`. The `LazyLoader` in `shell.qml` unloads the overlay component the instant `overlayMode` flips — including that timer. Spawn never fired. Now mirrors the window→overlay shape: spawn first (process survives the QML scope), then close.
- **Updater treating diverged branches like routine pulls**: prerelease VMs and local-dev checkouts could be reset to the remote without warning. The flow now classifies behind / up-to-date / ahead / diverged separately and refuses destructive recovery on diverged branches.
- **`setup` and `doctor` reporting vague maintenance guesses**: both commands and the launcher now show the actual repo checkout, launcher path, and service state. The repair help path stops dumping users into generic usage text.
- **`screen-off` respecting idle inhibitors**: any app keeping the session awake (browsers playing audio, mpv, video calls) prevented the timeout from firing. Screen-off now keys off user input only; lock and suspend keep the inhibitor-respecting default. Power on/off routes through `CompositorService` IPC for free Hyprland support and surfaced failures.
- **Duplicate `hideWhenFullscreen` key in waffles.background defaults**: copy-paste leak after the backdrop block. Both occurrences were `true` so behavior was unchanged, but JSON parsers warned and any future divergence would have silently lost one assignment.
- **Update progress display vanishing after the shell restart mid-update**: clicking the bar's update indicator opened the overlay, clicking Update kicked off `setup update` detached, and once the script reached step 7 (`systemctl --user restart inir.service`) the new shell instance came up with `isUpdating=false`. The bar X/7 indicator stopped, the overlay didn't reopen, and the user was left wondering whether the update was running or wedged. `ShellUpdates.qml` now reads `update-status` 1s after init: in-flight `progress:N:M:msg` markers (N < M) restore `isUpdating`, step/total/message and resume the existing poller + watchdog so the bar pill resumes counting; final-step markers (N >= M) are treated as completed and cleared; `success` is cleared as stale state; `failed:N` surfaces `lastError` and clears so it doesn't replay every restart.
- **Bar update popup content looking shifted/off-center**: `ShellUpdateIndicator` had the popup `ColumnLayout` attached directly as `StyledPopup` content but not centered in the popup background, so rows hugged the top-left and looked offset relative to the card. It now uses the same `anchors.centerIn: parent` pattern as the other bar popups (battery/resources), so content lands where it's supposed to.
- **Settings Easy/Advanced mode tooltip being both too wide and backwards**: the title-bar mode toggle tooltip near the top-right controls could spill off-screen, and the later copy tweak still described the current state instead of the action, which was just rude. The tooltip now opens to the left and says what the click actually does: switch to Easy mode or switch to Advanced mode. Also removed the redundant Easy pill badge from the overlay header since the top-right toggle already does the job.
- **Update terminal closing immediately on success**: the terminal launched for `setup update` would vanish the instant the update finished, giving nobody a chance to read what happened. Now stays open with a short summary and waits for the user to close it manually.
- **Dock hover-reveal trigger grabbing the whole screen edge**: when the dock was hidden in hover-reveal mode, the reveal `MouseArea` could stretch into a giant invisible edge strip instead of matching the dock footprint. The hitbox now uses the real dock width/height and only the anchors needed for the current edge, so reveal tracks the dock area instead of some random side of the monitor.

### Issues / PRs
- Fixed [#135](https://github.com/snowarch/iNiR/issues/135), [#136](https://github.com/snowarch/iNiR/issues/136).

### Contributors
Thanks to **ImDarkos** ([#135](https://github.com/snowarch/iNiR/issues/135)), **ST-SARAVANAPRIYAN** ([#136](https://github.com/snowarch/iNiR/issues/136)) and **standwlkdljea** ([#106](https://github.com/snowarch/iNiR/issues/106)).

## [2.23.0] - 2026-04-25

Calendar sync landed, the wiki got a proper bulk update, YT Music stopped being weird about pasted URLs, and text inputs finally learned the ancient art of right click.

### Added
- **Calendar sync across the shell**: external ICS/iCal feeds now have a real runtime path instead of "maybe someday". Added `CalendarSync` service, pure-JS ICS parsing, cache/state wiring, ii calendar day-detail view, waffle calendar event integration, merged external events in the Events tab, and settings UI for both panel families.
- **Bigger docs pass**: added a proper wiki/doc set for architecture, runtime, modules, services, panel families, wallpaper, theming presets, audio/media, autostart, global actions, and compositor behavior. Also added dedicated calendar integration docs.
- **YT Music URL flow that behaves like a normal app**: pasted YouTube, YouTube Music, and Spotify URLs now resolve inline in the sidebar instead of silently doing random background stuff. Single tracks get metadata before playback, playlists populate visible results, and direct music.youtube links resolve correctly.
- **Text input context menus**: shared right-click menus now exist for the shell's text fields and text areas across settings, ii widgets, waffle text fields, and the YT Music sidebar. Undo/redo/cut/copy/paste/select-all, no mystery meat.

### Fixed
- **Arch install dependency drift** *(#128)*: `eza` is now included in the Arch dependency lists, so the default alias setup stops pointing users at a command that was never installed.
- **Updater stuck forever on "Updating..."** *(#129)*: early-success paths now write success state before returning, so package-managed or already-updated installs stop pretending they're still mid-flight.
- **Chrome policy spam on Linux** *(#131)*: dropped the unsupported `BrowserColorScheme` enterprise policy instead of feeding Chrome a setting it just rejects.
- **SDDM on Qt 6** *(#127)*: switched the theme import to use `qt5compat`, which is what SDDM actually expects in that environment.
- **YT Music related-mix queue race**: related mixes now ignore stale resolver output from the previous track instead of quietly building the next playlist from the wrong song.
- **Shared text input i18n regression**: the new context menu labels now go through `Translation.tr()` instead of hardcoding English inside a common widget.

### Changed
- **Release hygiene**: versioned project metadata was bumped together across docs, Arch packaging, and installer fallback paths.
- **Release helper script**: added `scripts/release.sh` to extract notes from `CHANGELOG.md` and drive the tag/release step without hand-copying markdown every time.

### Contributors
Thanks to [@neotesk](https://github.com/neotesk) for the Qt 6 / SDDM compatibility fix in [#127](https://github.com/snowarch/iNiR/pull/127).

### Issues / PRs
- Fixed [#128](https://github.com/snowarch/iNiR/issues/128), [#129](https://github.com/snowarch/iNiR/issues/129), and [#131](https://github.com/snowarch/iNiR/issues/131).
- Included contribution from [#127](https://github.com/snowarch/iNiR/pull/127).

## [2.22.1] - 2026-04-22

Hotfix round. Half the install pipeline was quietly broken and nobody noticed because existing users don't re-install. Fresh CachyOS users noticed though — loudly.

### Added
- **Branch awareness**: non-main branches now visually stand out everywhere — bar update indicator, settings about page, update overlay, `inir version` CLI, and `setup update`. Tertiary-colored hints, no blocking, just so people know they're off the release track.
- **Conflicting shell detection**: install and doctor now detect all known Quickshell-based shells (noctalia, DankMaterialShell, caelestia, bms) and handle removal in the correct order — meta-package first, then shell, then runtime. CachyOS users who picked Niri from the installer no longer have to manually fight package conflicts.

### Fixed
- **20-60 second gray screen on fresh boot**: two `systemctl --user show-environment` D-Bus calls ran sequentially at startup, each blocking 10-30s when the user manager wasn't warm yet. Now cached with a single 3s-timeout call. Worst case dropped from a full minute of staring at nothing to ~3 seconds.
- **Shell never auto-starting on boot**: fresh installs never created the systemd service file. `sync_user_inir_service_from_repo_if_present()` only updates existing files and bails on missing ones. Added a fresh-install code path that creates the service from template.
- **Shell starting on KDE/GNOME** *(again)*: `detect_compositor_service()` still fell back to `graphical-session.target` in several code paths even after 2.22.0's [Install] section removal. KDE activates that target too. Nuked every remaining fallback — if we can't detect your compositor, we refuse to wire the service.
- **Install silently dying at phase 3**: migration 023 had top-level `set -euo pipefail` and `exit 0`. The migration system loads via `source`, so those killed the parent setup process. Everything after migrations never ran. Rewrote to use the standard function pattern.
- **ExecStopPost path wrong on repo-sync installs**: service sync only rewrote `ExecStart`, leaving `ExecStopPost` pointing to `/usr/bin/inir`. Cleanup-orphans failed silently on every shutdown.
- **SDDM theme skipped with `-y`**: non-interactive installs explicitly skipped the SDDM theme. Now installs automatically.
- **Bar resources freezing after 15s**: ResourceUsage auto-stops polling after 15s. The bar never renewed its subscription, so CPU/RAM/temp went stale until you opened a sidebar. Persistent panels now use `keepAlive()`/`releaseKeepAlive()`.
- **Doctor launching duplicate shell**: symlink path vs resolved path mismatch in `qs -p` calls. Now resolves symlinks first.
- **VSCode/Cursor/OpenCode theming broken**: orphaned `strip_neovim_spec()` referencing undefined variable crashed the editors module with `set -euo pipefail`, killing all editor theming.
- **Phantom dock icons for uninstalled apps**: pinned apps with no `.desktop` file (e.g. Firefox on Fedora) no longer show ghost icons. The pin stays in config so the icon comes back if you install the app later.

### Changed
- **Removed stale legacy config**: `dots/.config/illogical-impulse/config.json` was a 349-key relic from the end-4 era. Fresh installs always used `defaults/config.json` (856 keys) — the fallback was dead code that would have delivered a broken config if it ever triggered.

## [2.22.0] - 2026-04-21

The "community contributions edition". Turns out people actually use this thing and want to make it better. Who knew.

### Added
- **Lock screen overhaul**: multiple clock styles (default, minimal, analog, binary), configurable position, dim overlay with adjustable opacity, notification icons that expand to show details, on-screen keyboard, grouped notifications by app with count badges. Both ii and waffle families. Full settings UI integration.
- **Recording OSD**: draggable overlay pill that shows elapsed time during screen recording. Collapsed/expanded modes with audio/mic toggles. Glass background for aurora/angel styles. Disabled by default, enable in Settings > Tools > Screen Recording.
- **Chromium theme pipeline**: auto-generates a Chrome/Chromium theme from wallpaper colors, integrated into the color generation pipeline.
- **Recording notification toggle**: suppress start/stop notifications independently from the OSD in settings.

### Fixed
- **Shell starting on KDE/GNOME**: removed `[Install]` section from systemd unit. inir now wires via compositor-specific `.wants/` symlinks instead of `WantedBy=graphical-session.target`. Migration 022 moves existing users.
- **Cursor theme inconsistency across apps**: niri config, gsettings, and `environment.d` could all hold different cursor themes. Changing cursor in settings now syncs all three sources so Electron/XWayland apps match.
- **Animation token misapplication**: 21 animations across 16 files were using `elementMoveEnter` (400ms) instead of `elementMoveFast` (200ms) for fast feedback like popup opacity, hover states, and dock previews. Also fixed a timer interval incorrectly gated by `animationsEnabled`.
- **Systray overflow behavior**: overflow popup was auto-closing while a right-click context menu was still open, orphaning it. Now suppresses auto-close when a menu is active. Also increased the base close timeout from 700ms to 1500ms and the context menu hover grace period to 450ms.
- **Time format not following user preference**: lock screens and sidebar clock now use `DateTime.time` instead of hardcoded `Qt.formatTime`.
- **Qt font clobbered on wallpaper change**: kdeglobals now reads the current gsettings font before writing, preserving user font choice.
- **`inir status` false negative**: setup script wasn't resolving symlinks before passing paths to `qs -p`, so dev setups always reported "not running".
- **Recording notification config ignored**: jq `//` operator treats `false` as falsy, so `false // true` returned `true`. Boolean config reads now use explicit null checks.
- **Notify-send always firing**: bash `&&` binds tighter than `&`, so the is_truthy guard was being backgrounded unconditionally. Switched to if/then/fi.
- **Clipboard duplicates from browsers**: copying from a browser stored both the HTML and plain text versions as separate entries. Switched to type-specific wl-paste watchers (`--type text` and `--type image`) per cliphist upstream recommendation. Migration 023 patches existing users.
- **Single-window auto-expand unreliable**: rewrote from a timer-retry-focus loop into direct event-driven checks from niri window/workspace handlers. No more needing to switch workspaces for it to trigger.

### Changed
- **Animation tokens**: migrated hardcoded animation durations and easing curves across ~30 files to use Appearance design tokens, gated by `animationsEnabled`.
- **Neovim theming**: replaced inline lua generation with external `inir.nvim` plugin via `neovim_themegen.sh`.
- **Systemd hardening**: coredumps disabled (LimitCORE=0), DISPLAY exported to systemd env on start.
- **SDDM service**: enabled during install phase.
- **Audio fallback**: wpctl now falls back to next available sink when USB audio disconnects.
- **Environment bridge**: `ensure_systemd_graphical_env` now exports `ELECTRON_OZONE_PLATFORM_HINT`, `QT_QPA_PLATFORM`, and cursor vars to the systemd session, fixing Electron apps crashing when launched from the shell instead of a terminal.

### Contributors
Thanks to [@kirisaki-vk](https://github.com/kirisaki-vk) for the time format fix and Qt font preservation, [@orcusforyou](https://github.com/orcusforyou) for the systray timeout fix, and [@yukazakiri](https://github.com/yukazakiri) for the chromium theme pipeline and neovim plugin migration.

## [2.21.1] - 2026-04-16

### Added
- **Steam notification positioning**: Steam notification toasts now appear at bottom-right corner instead of default position.

### Fixed
- **Systemd service environment race**: `WAYLAND_DISPLAY` and `NIRI_SOCKET` now properly imported before shell start, preventing Qt XCB fallback and empty socket path crashes on fresh boot.
- **FadeLoader race condition**: Right sidebar and overlay panels could crash during rapid open/close cycles due to component lifecycle timing issues.
- **Applications settings state sync**: Browser selection ComboBox now properly reflects current config value. XDG default browser integration fixed.
- **Wallhaven HTTP requests**: Switched from Qt NetworkAccessManager to curl to bypass User-Agent restrictions that were blocking API requests.
- **Mic slider state sync**: Microphone volume slider and mute state now stay in sync with source changes. Volume persistence fixed across source switches.
- **Bar sidebar hover hitbox**: Sidebar open/close hover detection now scoped to button area only, preventing false triggers from adjacent bar elements.
- **NIRI_SOCKET boot race**: NiriService now waits for valid socket path before attempting connection, eliminating empty path errors on session start.
- **IPC keybind failures at boot**: Grace period bug and missing retry logic caused keybind registration to fail silently during shell startup. Now retries with exponential backoff.

### Improved
- **Documentation audit**: Fixed broken wiki links, updated stale module lists, clarified internal terminology, improved config documentation clarity.
- **Wiki index rendering**: Grid card separators changed from `***` to `---` for proper Material theme rendering.

### Changed
- **Boot-time optimization**: Reduced service initialization contention and hardened maintenance flow error handling.
- **Theming defaults**: Neovim theming disabled by default. Added missing wallpaper theming toggle controls to settings UI.
- **NVIDIA telemetry**: Hybrid dGPU suspend-aware polling, fixed GPU detection on multi-GPU systems *(#106)*.

## [2.21.0] - 2026-04-12

### Added
- **WiFi hotspot toggle**: Shared `HotspotToggle` model (nmcli-based) with SSID, password, and band configuration. ii family gets classic + android toggle styles with `HotspotDialog` and ServicesConfig settings. Waffle family gets ActionCenter toggle with `HotspotControl` panel and settings in WGeneralPage + WModulesPage. Config keys: `hotspot.ssid`, `hotspot.password`, `hotspot.band`.
- **Panel tracking for user-disabled panels**: `knownPanels` now distinguishes "user deliberately disabled" from "new panel added by an update". First boot seeds with all existing panels; subsequent boots only auto-enable genuinely new ones. Family switch also updates the tracking list.

### Fixed
- **Light preset themes reverting to dark** *(#116)*: `applySchemeVariant()` was not forwarding the dark/light mode to `switchwall.sh`, causing it to fall back to gsettings (typically `prefer-dark`). Light presets with a palette variant active would flash light then immediately revert to dark. All 9 call sites now pass `--mode` explicitly.
- **GameMode panel hiding**: Removed fullscreen counter and hysteresis threshold — auto-detect now directly maps focused-window-fullscreen to GameMode active state. `shouldHidePanels` is always false: auto-detect applies performance optimizations only (disable animations/effects/blur), matching manual mode behavior. Fixes bar and dock disappearing after exiting fullscreen *(#115)*.
- **Angel glass hover/active brightness**: Mix ratios were inverted — `colGlassCardHover` was 70% foreground (blindingly bright), now 12%. `colGlassCardActive` was also 70%, now 22%. Same fix for popup variants. Affects both ii and waffle families.
- **Waffle useMaterial toggle with glass styles**: Removed `effectiveUseMaterial` which forced material colors when glass was active, making the toggle inert for aurora/angel users. Implemented proper 3-path dispatch: material-derived colors, glass Win11 colors with elevated transparency, or flat Win11 colors.
- **Wallpaper selector 100% CPU**: Fullscreen `MultiEffect` blur (blurMax:64 at native resolution) ran every frame while skew view was open. Gated the blur pipeline on `viewMode !== 'skew'` — measured drop from 100% to 0-1% idle.
- **Audio output device switch**: Volume protection guard retained the old sink's state when switching devices, causing false "Illegal increment" errors and volume resets. Protection state and in-flight ramps now reset on sink change.
- **Sidebar placeholder anchoring**: `MaterialPlaceholderMessage` components in AiChat, Anime, and Wallhaven were missing `anchors.fill: parent`.
- **YTMusic mpv process orphaning**: `_stopMpv()` used `signal(15)` which left `running=true`, causing the next `running=true` assignment to no-op and orphan the old mpv process. Switched to `running=false`. Added belt-and-suspenders `pkill` on start, stop, and shutdown. Also fixed exponential title concatenation from MPRIS feedback loop.

### Improved
- **YTMusic UI overhaul**: HoverHandler+TapHandler replaces MouseArea for track items, rounded thumbnail corners, theme-compliant duration badges, compact flat player card layout, audio quality selector (best/medium/low), manual cookies.txt path support, and error messages with stderr hints.
- **Waffle settings visual refresh**: Icons now render inside subtle accent-tinted pill backgrounds. Section headers across all pages gain contextual icons. ~50 generic `desktop` icons replaced with semantically appropriate Fluent icons (eye, shield, pulse, lock, etc.). Search index entries added for GameMode toggles.

## [2.20.0] - 2026-04-11

Community contributions edition. Turns out people actually use this thing and want to make it better. Who knew.

### Added
- **YTMusic "Up Next" notifications** ([@SecArt1](https://github.com/SecArt1)): When a track auto-advances, a transient notification shows what's coming next. Suppressed during gamemode and fullscreen. Configurable via `sidebar.ytmusic.upNextNotifications` and `sidebar.ytmusic.suppressUpNextInFullscreen`. *(PR #111)*
- **Zed editor Go-based theme pipeline** ([@yukazakiri](https://github.com/yukazakiri)): Zed theming split into its own module (`31-zed.sh`) with a compiled Go generator for significantly faster theme generation. Supports variant-based themes and input signature caching to skip redundant rebuilds. *(PR #98)*
- **Neovim/LazyVim wallpaper theming** ([@yukazakiri](https://github.com/yukazakiri)): Generates an `aether.nvim` colorscheme plugin that maps Material 3 palette to Neovim highlight groups. Includes file watchers for live hot-reload when colors change. *(PR #103)*
- **Equicord theme support** ([@yukazakiri](https://github.com/yukazakiri)): System24 theme generation now discovers Equicord config directories alongside standard Discord client paths. *(PR #100)*

### Fixed
- **Battery info display** ([@orcusforyou](https://github.com/orcusforyou)): Fixed wrong battery percentage and status shown in the Overview dashboard and Control Panel. Turns out displaying the correct number matters. *(PR #95)*
- **Spicetify playback theme refresh** ([@yukazakiri](https://github.com/yukazakiri)): Playback CSS color blocks now properly rewrite on theme changes instead of going stale. *(PR #101)*
- **YTMusic double-advance race condition**: Fixed a timing bug where the old mpv process exiting during the play-delay window would trigger a second `playNext()`, sending two "Up Next" notifications and skipping a track. The `_userInitiatedPlay` guard now stays active until the new mpv confirms started.
- **Zed theme rebuild detection**: The Go binary now checks timestamps of `main.go`, `common.go`, and `go.mod` before running, preventing a stale binary from silently succeeding and caching the input signature.

### Improved
- **pt-BR translations** ([@Guilherme4Colamarco](https://github.com/Guilherme4Colamarco)): 651 human-written translations replacing auto-generated ones, plus 38 new keys. Fixed broken `%1` format string placeholders that had spaces injected by machine translation. Total coverage: 3435 keys. *(PR #97)*

### Contributors
Shoutout to [@yukazakiri](https://github.com/yukazakiri) for basically adopting the color pipeline this release (4 PRs!), [@SecArt1](https://github.com/SecArt1) for the YTMusic notify feature, [@orcusforyou](https://github.com/orcusforyou) for catching the battery display bug, and [@Guilherme4Colamarco](https://github.com/Guilherme4Colamarco) for making pt-BR speakers not suffer through Google Translate's interpretation of UI strings.

## [2.19.0] - 2026-04-11

### Added
- **Live update progress**: Setup writes structured progress markers (`progress:STEP:TOTAL:MSG`) during updates. ShellUpdates.qml polls the status file every 2s, parsing step/total/message into reactive properties. UI shows a spinner with step counter (e.g. 3/7) during updates. Watchdog staleness detection prevents infinite timeout on stuck updates.
- **Sidebar drop, swing, and elastic animations**: Three new sidebar open/close animation types in addition to the existing slide/fade/pop/reveal — drop (vertical slide from above with fade), swing (horizontal scale from edge), and elastic (overshoot bounce with scale). Widget stagger animation intensity reduced for subtler startup.
- **YTMusic session resume**: Playback state (URL, position, title, etc.) persisted to config every 5s while playing. On shell restart, the last session is restored automatically if playback was active. New `Config.setNestedValues()` batch function prevents multiple config-change emissions during multi-key writes.
- **WAYLAND_DISPLAY auto-detection**: `apply_qt_runtime_env` now probes `/run/user/<uid>/wayland-*` when `WAYLAND_DISPLAY` is unset — prevents Qt XCB fallback crash on boot-time systemd starts where the compositor hasn't exported the variable yet. `ensure_systemd_graphical_env` added to the bare `start` code path.
- **Waffle theme settings parity**: Color strength slider, soften colors toggle, and terminal color adjustment sliders (saturation, brightness, harmony, background brightness) with reset button added to WThemesPage — matches ii's ThemesConfig feature set.
- **Waffle font selector widget**: New `WSettingsFontSelector` component — searchable popup over all installed system fonts with featured fonts pinned at top. Used for desktop clock font selection, replacing the previous hardcoded 5-option choice group.

### Changed
- **Dock indicator dots redesign**: Focused dot is now wider (pill shape) with accent color per visual style (angel/inir/aurora/material). Unfocused dots are narrow and dimmed. Fallback dim dot shown for inactive apps when `showAllWindowDots` is off. Config properties hoisted to root for reuse. Vertical-mode anchor overrides removed (unused in current dock modes).
- **Module list sync**: iiShellUpdate added to ii family, iiTilingOverlay moved from waffle shared to ii-only, iiControlPanel removed from waffle shared. Module lists in ModulesConfig.qml synced with shell.qml. DockAppButton pear-desktop app ID updated. `enablePearDesktop` enabled by default.
- **Pear Desktop package detection**: Auto-detect whether `youtube-music` (CachyOS) or `pear-desktop` (AUR) is installed instead of hardcoding one name. CDP port changed from 9222 to 9223 to avoid spicetify conflict.
- **Fresh install defaults**: Material settings UI defaults to overlay mode. Waffle activation watermark enabled by default. Waffle widgets panel slimmed to DateTime + Weather + Media (System, QuickActions, ColorScheme disabled). Wallpaper transition type defaults to random instead of crossfade. Waffle desktop clock font defaults to Roboto Flex.
- **Fresh install packages**: gowall-bin and mission-center added to Arch AUR packages. mission-center added to deps-map for all distros (flatpak fallback). SDDM theme prompt defaults to yes.
- **Waffle background settings order**: Desktop Clock card moved to end of WBackgroundPage — wallpaper controls, effects, and backdrop come first.

### Fixed
- **Dock preview popup stability**: ScriptModel `objectProp` with stable `previewKey` prevents delegate recreation on model rebuild (fixes icon flash). 500ms close grace period prevents popup closure when resizing after closing a window moves the cursor outside bounds. Removed stale `syncVisibleWindows`/`maybeCaptureMissingPreviews` machinery — replaced by simple `onLiveToplevelsChanged` auto-close. Closing animation removed for immediate response.
- **SDDM theme.conf self-heal**: Detects missing `[General]` section or `background=` directive in corrupted theme.conf and restores the canonical template before applying color values.
- **Config bool false values in color pipeline**: jq's `//` operator treats `false` as null, causing `config_bool` to return the fallback instead of the actual `false` value. Uses explicit null check now.
- **Setup flag ordering**: `-y`/`-q` flags moved before the `update` subcommand in the re-exec path so the global parser picks them up. POSIX TTY detection (`[ -t 0 ]`) added as defense-in-depth — non-interactive mode auto-forced when no terminal is attached.
- **GameMode fullscreen detection**: Focused window lookup switched from stale `activeWindow` to `NiriService.windows` array — catches F11 without focus change. Fixed `stateReader.path` where `Qt.resolvedUrl()` on an absolute filesystem path mangled the path, preventing FileView from emitting signals and disabling all detection connections. Input mask across Bar, Dock, VerticalBar, WaffleBar, and Overlay replaced with explicit zero-size emptyMask Item.
- **Systemd KillMode**: Switched from `KillMode=control-group` to `KillMode=process` so apps launched by the shell (mpv, browsers, etc.) survive shell restart.
- **Overview search layout without dashboard**: Workspace grid loader now hides from Column layout during search, preventing vertical centering breakage and results pushed to top of screen.
- **Overview wallpaper without effects**: Workspace thumbnails render unblurred with OpacityMask fallback when `Appearance.effectsEnabled` is false — previously no wallpaper showed at all.
- **Media player selection**: Fixed player selection logic and scroll volume consistency.
- **Waffle dark mode toggle**: Was calling switchwall.sh directly, bypassing MaterialThemeLoader's force-apply gate — preset themes silently ignored mode changes. Now routes through `MaterialThemeLoader.setDarkMode()`.
- **Double palette type regeneration**: Palette type changes in both ii and waffle settings fired switchwall.sh immediately AND through ThemeService's 260ms debounce, causing a race condition. Removed redundant direct calls — ThemeService's `liveRegenSignature` handles auto-theme regeneration automatically.
- **Terminal color adjustment defaults**: ThemesConfig preview and spinbox fallbacks mismatched Config schema — saturation showed 40% instead of 65%, brightness 55% instead of 60%, harmony preview used 0.15 instead of 0.40.
- **Waffle taskbar task manager icon**: Icon name `monitoring` didn't exist in the fluent icon set, rendering blank. Changed to `pulse`.

## [2.18.0] - 2026-04-09

### Added
- **Systemd shell startup**: Shell startup migrated from niri `spawn-at-startup` to a systemd user service (`inir.service`). Migration 021 handles the transition — removes compositor startup lines, installs and enables the service. `KillMode=process` prevents systemd from terminating child apps on shell restart.
- **CLI discoverability overhaul**: Rich `--help` with dynamic IPC target listing by panel family, per-target `--help`, typo suggestions, function validation. New shell completions for bash, zsh, and fish. IPC registry generated from source with `generate-ipc-registry.py`.
- **Waffle settings redesign**: Complete Fluent-styled redesign of Quick Settings, Background, Themes, Interface, Modules, Bar, Shortcuts, and Waffle Style pages. New shared components: `WSettingsSection`, `WSettingsSlider`, `WSettingsInfoBar`, `WSettingsChoiceGroup`.
- **Gowall wallpaper editor**: New gowall page in waffle settings with theme browser, preview, and apply. Apply routes by active panel family. Shim dir prevents gowall from spawning image viewers after processing.
- **Pear Desktop theming**: New color module (`80-pear-desktop.sh`) with live CSS injection via Chrome DevTools Protocol. Config toggle `enablePearDesktop` with settings UI integration.
- **All-apps grid view**: Grid layout with letter jump strip added to waffle start menu.
- **Overview active-screen-only**: New `overview.activeScreenOnly` config option — shows overview only on the focused monitor in multi-monitor setups.
- **Equicord Discord client support**: Vesktop theme generation now includes `~/.config/equicord/` and `~/.config/Equicord/` paths.

### Changed
- **GameMode rewrite**: Replaced size-based fullscreen heuristic (60px margin) with niri's native `is_fullscreen` flag. New `shouldHidePanels` property — panels only hide when auto-detected AND focused window is fullscreen. Manual GameMode never hides panels. Eliminates false positives on maximized windows with small gaps.
- **Context-aware panel hiding**: Bar, Dock, and VerticalBar use `GameMode.shouldHidePanels` instead of blunt `GameMode.active`. Panels return when user opens Niri overview. Input regions (mask + exclusiveZone) nullified during gamemode to prevent invisible mouse traps.
- **Unified external theming**: Manual preset themes now fan out through the same `applycolor.sh` pipeline as wallpaper auto-generation. 120ms debounced timer ensures FileView flush before script execution. All targets (terminals, editors, chrome, spicetify, steam, pear) stay in sync.
- **GTK/Qt theme overhaul**: Selection colors changed from raw accent to blended surface tones. New hover/active/focus interaction states for buttons, menus, and entries. Added `Colors:Header` section for Darkly. qt6ct/qt5ct config generation hardened.
- **Parallax defaults**: Disabled by default for fresh installs. Zoom values normalized to 1.0 — headroom is now applied internally by the parallax engine.
- **ThemeService family awareness**: Detects `panelFamily` change and re-runs full color pipeline even for manual themes. Waffle wallpaper apply now triggers color regeneration.
- **Terminal color generation**: WCAG contrast-aware tone search prevents low-contrast terminal output. Tone capping prevents whitewash on bright colors. Force-dark terminal mode generates isolated `terminal.json`.
- **Discord theme rename**: Vesktop/midnight themes renamed from `ii-midnight` to `inir-midnight`. Subtler hover/active states, refined mention gradients, softer borders. Legacy CSS auto-cleaned on next color generation.
- **Compact sidebar media**: Redesigned media player and controls cards layout.
- **Bar/dock stale monitor guard**: Screen filter fallback prevents stale monitor names (e.g. after VRR re-enumeration) from hiding all panels.
- **Steam/Pear reload safety**: Removed `pkill` fallbacks for steamwebhelper and youtube-music. Apps are never force-killed — CSS deploys to disk and applies on next app restart.

### Fixed
- **Gowall waffle apply bleeding into ii**: Apply now routes by active panel family and restores waffle color regen.
- **Looks.ensureMinOpacity null guard**: `Qt.color()` returns null, not an invalid object — guard updated.
- **Gowall opening image viewer**: Shim dir with no-op `kitty`/`xdg-open` prevents unwanted window spawns.
- **WaffleWidgets layer**: Changed to `Top` with missing `WButton` import added.
- **Broken fluent icons in WInterfacePage**: Missing `WButton` import restored.
- **Glass opacity floor**: Enforced minimum for waffle aurora/angel surfaces.
- **Overview vertical centering**: Replaced anchor-based centering with calculated `topMargin` approach to prevent subpixel blur and erratic positioning.
- **Volume OSD on gamemode activation**: Prevented spurious OSD trigger during gamemode state change.
- **Slider handle-track desync**: Fixed during drag interaction, added tabular numbers for consistent width.
- **Parallax sizing and crossfader artifacts**: Reworked transition logic and hardened skew selector sync.
- **Click-outside backdrops**: Declarative visibility prevents orphaned input capture layers.
- **Niri output key rejection**: Compositor settings backend now rejects unsupported output keys.
- **Volume controls after output switch**: Fixed, with easyeffects crash avoidance.
- **Alacritty migration**: Hoisted misplaced `live_config_reload` key.
- **Duplicate inir instances**: Guard on `inir run`, kill foreground wrappers on stop, loop `qs kill` for multi-instance cleanup.
- **Foot terminal colors**: Switched to `[colors-dark]` section to drop deprecation spam.
- **Keyboard layout save key**: Fixed save path, stopped language fallback to `en_US`.
- **Theme regen consistency**: Aligned regeneration across settings, family switch, and external targets.
- **Preset theme color propagation**: Fixed propagation to external apps and family switch regen.
- **Fullscreen surface handling**: Unmap all shell surfaces during fullscreen for direct scanout.
### Removed
- **`overview.centerLauncher`**: Config option removed — overview always uses calculated vertical centering.
- **`spawn-at-startup` compositor entry**: Shell startup ownership moved to systemd user service.

## [2.17.4] - 2026-04-05

### Added
- **Complete Internationalization**: 14 new languages fully translated with 3400+ keys each (es_AR, fr_FR, de_DE, it_IT, pt_BR, ru_RU, uk_UA, hi_IN, ar_SA, he_HE, zh_CN, ja_JP, ko_KR, vi_VN).
- **Translation Auto-Updater**: Added `translations/tools/auto-translate.js` script to bulk translate missing keys via Google Translate API without hitting limits.

### Changed
- **Bug Report Template**: Updated GitHub issue templates to require explicit Qt, Quickshell, and Distro version fields for better debugging.

### Fixed
- **Niri Display Config State**: Fixed combo box bindings breaking after user interaction. State is now imperatively resynced after output data refreshes, and reads are deferred by 300ms to avoid stale values.
- **Settings Status Banner UI**: Improved the error/info status banner in NiriConfig with distinct colors (error/primary), larger icons, and solid-styled Dismiss/Retry buttons.

## [2.17.3] - 2026-04-04

### Added
- **Configurable sidebar animations**: Sidebars now support 4 animation types — slide (default), fade, pop, and reveal — selectable from Settings > Panels. Uses Material Design motion tokens with enter/exit transitions.
- **Lock screen video/GIF support**: Video and animated GIF wallpapers now render on the lock screen with first-frame fallback. Animation is off by default (Settings > Lock Screen toggle). Supports both ii and waffle families including the Niri-safe variant.

### Fixed
- **YTMusic track selection race**: Clicking a song while another was playing could advance to the next track instead of the selected one. Added `_userInitiatedPlay` guard to suppress spurious `playNext()` from the old mpv's exit handler during the 200ms handoff window.
- **Cloudflare WARP toggle misalignment**: WARP toggle in the classic quick panel broke grid alignment because its `contentItem` lacked the Item wrapper other toggles use.
- **Classic quick toggles left-aligned in compact mode**: Grid was anchored to left/right edges in compact mode instead of centering. Now always horizontally centered.
- **Waffle lock screen GIF detection**: `wallpaperIsVideo`/`wallpaperIsGif` were checking the thumbnail-resolved path instead of the raw source path, which could miss animated wallpapers when a thumbnail was set.

## [2.17.2] - 2026-04-04

### Added
- **Arch dependency tracker meta-package**: New `inir-deps` package registered during setup so pacman orphan cleanup does not remove iNiR runtime dependencies.
- **Post-install extras flow**: `./setup extras` now exposes optional installs for iNiR-Walls and ii-pixel-sddm after initial setup.
- **Curated software catalog sidebar tab**: Added software discovery surface with bundled catalog data and AppCatalog service wiring.
- **Material background clock controls**: Added full clock customization for the ii background widget (schema/defaults/settings + widget surfaces).

### Changed
- **Arch install hardening**: Dependency install flow now handles known Noctalia package conflicts before iNiR package resolution.
- **Path model normalization**: Runtime/services/settings/welcome surfaces now consume centralized XDG-derived paths from `Directories.qml` instead of scattered literals.
- **Setup UX flow**: Fresh install keeps optional content opt-in (SDDM/iNiR-Walls), update path handling and theme actions were hardened, and the setup TUI received the new Ink visual refactor.
- **README localization refresh**: Main README and localized docs/readme pages were rewritten/synced for current project messaging.
- **Technical docs sync**: IPC, theming, package, and project-map docs were aligned with real runtime/distribution behavior.

### Fixed
- **Wallpaper status resolution**: Setup now reads `theme-meta.json` via `.wallpaper` with `.source_path` fallback so active wallpaper no longer shows as `none` when metadata uses source-path shape.
- **iNiR-Walls feedback**: Extras flow now shows visible clone/download progress and no longer suppresses user-facing install logs.
- **Theming target wiring**: Spicetify target config key corrected to `appearance.wallpaperTheming.enableSpicetify`, and terminal theming applies with safer terminal ancestry detection.
- **Runtime interaction edge cases**: Cheatsheet key handling and wallpaper coverflow monitor targeting/cleanup were corrected for more reliable focus and close behavior.
- **YTMusic playback/state reliability**: Fixed media source switching sync and autoplay recovery when mpv hangs at EOF.
- **Background media widget blur placement**: Corrected half-pixel placement artifact that caused blur instability.
- **Settings/overlay alignment polish**: Fixed variable-width action tab underline alignment, removed settings nav scrollbar rail bleed, and prevented overlay-mode hover bubble from shifting nav alignment.
- **Anime schedule watch fallback**: Migrated fallback target to 9animetv for broken/legacy watch links.

## [2.17.1] - 2026-04-02

### Added
- **SDDM session popup selector**: Session switcher on the login screen now opens a popup list instead of blindly cycling through entries.
- **CLI command forwarding**: `inir config`, `inir info`, `inir backup`, and `inir logs` forwarded through the launcher to the setup TUI.
- **TUI library expansion**: Rich chooser menus, task progress tracker, key-value detail views, and section helpers for setup subcommands.

### Fixed
- **Dock/taskbar icon resolution**: Reverse-lookup maps in AppSearch match Electron, AppImage, and reverse-domain window IDs to their desktop entries (#105).
- **Backdrop hideWallpaper gate**: `hideWallpaper` now respects `backdrop.enable` instead of firing unconditionally (#104).
- **Repo-link version detection**: `get_installed_version()` and `get_installed_commit()` return live git state for repo-link installs instead of stale `version.json`.
- **Migration 009 modular config**: Handles both monolithic `config.kdl` and post-018 `config.d/40-environment.kdl` layouts for the dbus log spam fix.
- **SDDM theme idempotent copy**: Checksum comparison skips the copy when source and target are already identical.

### Changed
- **PKGBUILD optdepends**: Added `gowall-bin` and `nm-connection-editor`; synced `.SRCINFO`.

### Removed
- **CI workflow**: GitHub Actions workflow removed — not viable on current repo plan.

## [2.17.0] - 2026-04-01

### Added
- **Shell entry animation**: Panels slide in on startup with a 400ms delay, and hide during wallpaper coverflow transitions for a cleaner visual flow.
- **Family transition overlay**: Snapshotted color preservation during panel family switches, native iNiR logo, and cleaner Material Design text styling.
- **Steam theming rewrite**: Template-based pipeline with CDP (Chrome DevTools Protocol) live injection replaces the old Adwaita for Steam approach. Includes visual quality overhaul and real-time color updates.
- **Python-only color pipeline**: Unified Material You color generation using pure Python, removing the external `matugen` binary dependency entirely.
- **MaterialPlaceholderMessage widget**: New M3-style empty-state component replaces `PagePlaceholder` across 17 modules for consistent placeholder messaging.
- **Version divergence warning**: `inir` CLI warns when installed code version doesn't match the running runtime, preventing stale-code confusion after updates.
- **Config directory compatibility layer**: Transparent bridge for the legacy config path, easing future migration without breaking existing setups.
- **v1→v2 manifest upgrade protection**: `setup update` detects and preserves user modifications to runtime files when upgrading manifest versions.
- **Wallpaper selector rewrite**: Skew view rebuilt with blur backdrop overlay, refined exit animation, and shell panel hiding during selection.
- **Alt-tab switcher improvements**: Responsive geometry adapting to window count, Vim-style keybindings (`hjkl`), and `Shape` drop shadows.
- **Control panel enhancements**: State-driven open/close animations, compact mode, and config-driven section visibility.
- **Color strength and accent color config**: Extended schema with `color-strength` and `accent-color` options for finer theming control.
- **Scheme variant control**: Material scheme variant (Content, Expressive, Fidelity, etc.) selection wired into QML theme services.
- **Waffle display scaling**: `dp()` function applied across waffle panel layout dimensions for DPI-aware sizing.
- **CI, code of conduct, and security policy**: GitHub Actions workflow, community standards, and vulnerability reporting process.

### Changed
- **INIR_VENV rename**: Environment variable `ILLOGICAL_IMPULSE_VIRTUAL_ENV` renamed to `INIR_VENV` across all scripts and services (migration 020).
- **Auto scheme detection tuning**: Expressive and Rainbow scheme variants are now much rarer in automatic selection, favoring more predictable palettes.
- **Spotify behavior**: Minimize to tray instead of close; moves to workspace 99 on shell exit to preserve session.
- **Dual-path PopupToolTip**: Tooltip system refactored for both inline and popup rendering paths with migrations across consumers.
- **GTK/KDE/Qt external app theming**: Enhanced template rendering for GTK3/4, KDE kdeglobals, and Qt Darkly color schemes.
- **README and CONTRIBUTING rewrite**: Documentation refreshed for clarity and accuracy.
- **Shebang standardization**: All shell scripts use consistent `#!/usr/bin/env bash` with project-wide shellcheck configuration.
- **iceicerice legacy backend removed**: Old theming backend fully excised in favor of the unified Python pipeline.

### Fixed
- **Workspace numbers per monitor**: Bar workspace indicators now stay local to each screen instead of showing global workspace IDs (#90).
- **Calculator sizing and focus**: Sidebar calculator no longer jitters on resize; focus management stabilized (#99).
- **Niri center lone columns**: Default Niri config centers single columns instead of left-aligning them (#91).
- **Crash restart loop**: Background launcher wrapper detects rapid crash loops and stops respawning after a threshold.
- **Bar module toggle orientation**: Settings toggle for ii bar modules remains orientation-safe regardless of bar position.
- **Migration 017 keybind dedup**: Full launcher path matching prevents false positives in keybind deduplication.
- **kde-material-you-colors wrapper**: Proper process detachment prevents blocking the color pipeline.
- **Spicetify color mapping**: Improved token mapping and prevented Spotify from auto-opening during theme application.
- **YouTube Music OAuth**: Restructured OAuth section out of advanced popup to fix layout overflow.
- **Qt session env preservation**: `inir` CLI no longer unsets Qt environment variables inherited from the session.
- **Theme race conditions**: Serialized shell script writes to `config.json` with `flock`; theme switching sequences properly gated.
- **GTK CSS symlink safety**: Color pipeline breaks symlinks before writing GTK4 CSS files to prevent cross-contamination.
- **Update version persistence**: Handles empty `version.json` gracefully in update tracking.
- **Avatar binding break**: QtObject resolver pattern prevents property binding loops in avatar component.
- **Settings DropShadow import**: Qualified `DropShadow` with `GE` alias in SettingsOverlay to resolve import ambiguity.
- **Hardcoded path resolution**: Distribution scripts use dynamic paths for AUR and system-wide install compatibility.
- **Running instance detection**: Launcher detects running instance by path to resolve identity mismatches between dev and installed copies.
- **Waffle fluent icons**: Expanded icon mappings for common applications in waffle taskbar.
- **PropertyCache warnings**: Resolved duplicate IPC handler registrations and stale property cache warnings.
- **Waffle UI bugs**: Six fixes across widgets, settings, theming, and family transition in waffle panels.

### Removed
- **matugen binary dependency**: Fully replaced by the Python-only color generation pipeline. External `matugen` package is no longer required.
- **Adwaita for Steam script**: `apply-adwsteam-theme.sh` removed, replaced by template-based Steam theming.
- **iceicerice theming backend**: Legacy color backend removed after migration to unified pipeline.
- **Unused config key**: `adwSteamColorTheme` removed from config schema.

### Performance
- **Color output chroma scaling**: Chroma adjustments applied to output tokens instead of seed color for more predictable palette behavior.
- **Doctor diagnostics**: Added missing dependency checks, dynamic Qt path detection, and clearer fix guidance messages.
- **Bootstrap hardening**: Setup bootstrap and update flow made more resilient against partial failures.

## [2.16.0] - 2026-03-26

### Added
- **AUR-ready Arch packaging**: Complete PKGBUILD ecosystem (`inir-shell-git`, `inir-shell`, `inir-meta`) with 51 dependencies and 37 optional dependencies, `.SRCINFO` generation, and AUR publish workflow. Installs runtime to `/usr/share/quickshell/inir/` with package-managed metadata.
- **Compositor/Niri settings page**: New settings page with scrollable tiling presets, gaps, window rules, decoration, and animation controls.
- **Target-driven palette generation**: Theming pipeline supports target-driven Material You palette extraction for more precise color matching.
- **Font verification in doctor**: `setup doctor` now checks for critical fonts (Material Symbols, Roboto Flex, JetBrains Mono NF, Oxanium) and offers automatic installation.
- **Centralized app command execution**: App launcher routes all launch commands through a unified execution path with compositor-aware dispatching.
- **Expanded Niri controls in settings**: Tools surface split with additional Niri-specific compositor controls.
- **Qt/Quickshell ABI mismatch detection**: Three-layer detection (startup check, restart guard, doctor probe) prevents crashes from Qt↔Quickshell version incompatibility.

### Changed
- **Hardened shell transitions**: Improved family transition animation stability and runtime robustness.
- **Hardened doctor/metadata fallback**: Doctor diagnostics and runtime metadata discovery use safer fallback paths and handle missing metadata gracefully.
- **Restart loop prevention**: Launcher detects rapid crash loops and stops respawning after a configurable threshold instead of spinning indefinitely.
- **Repository hygiene**: AI-driven guidance documents and module architecture docs removed from version tracking; gitignore updated for agent artifacts.

### Fixed
- **Close-window double-close race**: `Mod+Q` no longer fires duplicate close commands on Niri.
- **Font token alignment**: Corrected font token references and config schema synchronization across Appearance and settings surfaces.
- **XDG path safety**: Hardened XDG path construction in distribution and setup scripts.
- **Dead code cleanup**: Removed unused code paths and stale references found during comprehensive audit.

## [2.15.0] - 2026-03-23

### Added
- **Wallpaper pan/zoom**: Reposition and zoom wallpapers within the fill-crop frame with interactive drag-and-scroll settings UI (`background.pan.{x, y, zoom}`).
- **Gowall wallpaper effects**: New `GowallService` and settings editor for wallpaper color manipulation — convert with builtin/custom/Material themes, invert, pixelate, and live preview.
- **Material scheme variant selector**: Choose between Content, Expressive, Fidelity, Monochrome, Neutral, Rainbow, and Tonal Spot color schemes in Control Panel, Waffle Widgets panel, and theme settings pages.
- **InputChip widget**: M3-style compact tag component with optional icon, label, and removable close button.
- **Fields of the Shire theme presets**: New dark and light nature-inspired theme presets with warm earthy tones.
- **Niri keybinds overhaul**: Expanded default keybinds with session dialog, power-off monitors, browser launch, column layout/resize, consume/expel, monitor navigation, media controls, and comprehensive inline documentation.

### Changed
- **Wallpaper selector rewrite**: Skew view rebuilt with rapid-nav velocity tracking, adaptive wheel thresholds (trackpad vs mouse), focus pulse animations, increased cache buffer (600→1400), and adaptive width animation.
- **VSCode theme generators**: Python and Go generators now use HSL color manipulation for richer, more readable syntax highlighting with saturation boosting and contrast-aware token colors.
- **Dock preview**: Live toplevel tracking with stable per-window keys and smart capture-signature deduplication to avoid redundant screenshots.
- **Vertical bar aurora/angel**: Blur layer separated into sibling Item with screen-sized wallpaper image for correct corner alignment; added angel inset glow and partial border.
- **Quick settings redesign**: Hero wallpaper preview with style-aware card, next/random overlay buttons, and improved layout.
- **Waffle system button**: Battery percentage text shown next to icon; network icon filled.
- **Waffle Looks.qml**: Danger/warning colors derived from Material tokens instead of hardcoded values.
- **Color pipeline improvements**: GTK theme application, terminal config generation, material color generation, and Kvantum theming all refined.
- **Launcher restart flow**: `start_background()` uses nohup for proper process detachment; restart via `inir start` instead of direct `qs` exec.

### Fixed
- **Settings direct mutations**: Converted legacy `Config.options` property assignments to `Config.setNestedValue()` in InterfaceConfig (overlay, crosshair, dock settings) and Translator (language persistence).
- **ThumbnailImage path resolution**: Fixed non-absolute path handling and improved URI encoding compliance for thumbnail cache lookup.
- **Scheme variant on manual themes**: Settings pages now use `MaterialThemeLoader.applySchemeVariant()` with seed color for non-auto themes instead of only running `switchwall.sh`.
- **Distribution scripts**: `robust-update.sh`, `snapshots.sh`, and `uninstall.sh` use path-based `qs -p` targeting consistent with the launcher.
- **Super overview daemon**: PID detection matches both legacy `qs -c inir` and path-based `qs -p <path>` process forms.

### Removed
- **OpenCode theme preset**: Removed from ThemePresets (opt-in only via `enableOpenCode` config).

## [2.14.0] - 2026-03-20

### Added
- **`inir` launcher CLI**: Unified daily-use command (`inir run`, `inir restart`, `inir settings`, `inir overview toggle`, etc.) replacing direct `qs` invocation. Supports direct IPC shorthand, maintenance delegation, systemd service management, and version inspection.
- **Per-monitor workspaces (Niri)**: Each bar can show workspaces for its own monitor (`bar.workspaces.perMonitor`).
- **Waffle quick action switches**: Individual toggles for Files/Terminal/Settings/Wallpaper/Screenshot/Screen Record/Session in the Widgets panel.
- **Waffle background clock widget**: Configurable clock overlay on the desktop background with font, position, and style settings.
- **Waffle Interface settings page**: New dedicated page for waffle-specific UI customization.
- **Configurable browser action**: `apps.browser` config key for the global "open browser" action.
- **Colors-only wallpaper mode**: Extract Material You colors from a wallpaper without displaying it (`appearance.wallpaperTheming.colorsOnlyMode`).
- **Systemd service asset**: `inir.service` for managed startup via `inir service install/enable`.
- **Desktop entry**: `inir.desktop` for XDG application launchers.
- **DMS-style install surface**: Root `Makefile` with `make install`/`make uninstall` for system-level deployment.
- **Arch Linux packaging**: First-class PKGBUILDs for `inir-shell`, `inir-shell-git`, and `inir-meta` under `distro/arch/`.
- **Modular Niri config**: Default Niri configuration split into `config.d/` fragments (input, layout, window-rules, environment, startup, animations, binds, layer-rules, user-extra).
- **Migration 016**: Converts legacy `qs`/`ii`-era Niri keybindings to the `inir` launcher.
- **Migration 017**: Deduplicates hardware keybinds (brightness/media) that accumulated from prior migration bugs.
- **Migration 018**: Automatically splits monolithic Niri configs into the modular `config.d/` layout.
- **Install/update metadata model**: Runtime metadata now records `installMode`, `updateStrategy`, `repoPath`, `source` for package-aware lifecycle management.
- **Manifest-driven file sync**: Install and update flows now use `sdata/runtime-payload-dirs.txt` and `sdata/runtime-root-files.txt` instead of hard-coded rsync patterns.

### Changed
- **Dark mode toggles**: Routed through `MaterialThemeLoader` to ensure a reliable `colors.json` reload after switching.
- **Style selection**: No longer forces `appearance.transparency.enable` when selecting styles.
- **Color system modularized**: `applycolor.sh` rewritten from monolithic script to modular dispatcher with individual modules (terminals, GTK, Qt, Spicetify, SDDM) and shared runtime library.
- **Shell RC namespace**: Setup-managed shell integration files moved from `~/.config/ii/` to `~/.config/inir/`; existing RC includes are migrated in place.
- **Setup behavior for packaged installs**: `setup status`, `setup update`, `setup rollback`, and `setup uninstall` now detect externally-managed installs and provide appropriate guidance instead of assuming repo-based updates.
- **Shell lifecycle commands**: Internal kill/restart/IPC flows use path-based `qs -p <path>` targeting instead of config-name-based `qs -c inir`.
- **Alt-Switcher refactor**: Major refactoring of both ii and waffle alt-switcher components with expanded configuration options.
- **Niri keybinds documentation**: Complete rewrite of `docs/KEYBINDS.md`.

### Fixed
- **Cloudflare WARP toggle**: Periodic status polling to stay in sync.
- **EasyEffects sink control**: Volume/mute resolves to the physical sink when EasyEffects is the default sink.
- **Wallpaper transitions**: New wallpaper changes fast-forward an in-progress transition; background widget placement is debounced.
- **VS Code Material Code theming**: Respects `appearance.wallpaperTheming.enableVSCode`.
- **Waffle user avatar**: More reliable fallback loading.
- **Waffle settings UI**: Improved loading indicator and multiple polish fixes.
- **Weather location privacy**: Toggle now synchronized across all shell surfaces (bar, overview, lock screen, sidebar, control panel) instead of only affecting the Control Panel card.
- **Weather payload parsing**: Updated to handle current `wttr.in` nested response shape (`data.current_condition`).
- **GameMode toast suppression**: Fullscreen/gamemode states now suppress desktop toasts.
- **Waffle "Colors only" preview**: Persists and previews correctly; clears stale preview state when disabled.
- **Migration target file creation**: Required migrations that create their own target file are no longer skipped.
- **WaffleConfig direct mutation**: Legacy settings writes converted from direct `Config.options` mutation to `Config.setNestedValue()`.
- **Stale `qs -c inir` references**: Setup scripts (robust-update, snapshots, uninstall) and daemon now use path-based targeting consistent with the launcher.
- **Sandbox leak in uninstall**: `Darkly.colors` paths now use `XDG_DATA_HOME` instead of hardcoded `$HOME/.local/share`.

## [2.13.2] - 2026-03-13

### Added
- **Keyboard-Pro Action Mode**: Comprehensive keyboard-driven command palette accessible via `/` prefix in the overview launcher. Navigate the entire shell without a mouse.
- **Category tab bar**: SecondaryTabBar with animated indicator for All, System, Appearance, Tools, Media, and Settings categories.
- **Arrow key navigation**: Left/Right arrows and Tab/Shift+Tab cycle categories; Up/Down navigate action list; Enter executes.
- **Media playback actions**: Play/Pause, Next Track, Previous Track via MprisController integration.
- **Volume controls**: Volume Up and Volume Down actions via Audio service.
- **Screen recording toggle**: Start/stop wf-recorder from the action palette.
- **Clipboard history action**: Open clipboard manager directly from action mode.
- **Music recognition action**: Trigger SongRec music identification from the palette.
- **Notepad action**: Quick-open the sidebar notepad.
- **EasyEffects toggle**: Enable/disable audio equalizer from action mode.
- **Wallpaper Coverflow action**: Open the coverflow wallpaper selector alongside the existing grid selector.
- **Zoom controls**: Zoom In, Zoom Out, and Reset Zoom actions for accessibility.
- **On-Screen Keyboard toggle**: Show/hide OSK from action mode.
- **Panel family switching**: Switch between ii and waffle panel families from the palette.
- **Paru package manager support**: All package actions (install, remove, update) detect and use paru as AUR helper alongside yay.
- **Todo feedback**: Adding a todo now shows a desktop notification confirming the task was added, with usage hint when no text provided.

- **Keyboard navigation hints footer**: Shows keybind hints (↑↓ Navigate, ↵ Run, Tab/←→ Category, Esc Close) at the bottom of the action panel for discoverability.

### Changed
- **Wallpaper selector split**: "Change Wallpaper" action now explicitly labeled as Grid or Coverflow, each closing the other before opening.
- **AUR badge theming**: Replaced hardcoded `#1793d1` color with `Appearance.colors.colPrimary` / `Appearance.inir.colPrimary` tokens for proper style-aware rendering.
- **System update action**: Now auto-detects yay/paru/pacman instead of using a hardcoded command.
- **Package install action**: Uses runtime AUR helper detection (`yay > paru > sudo pacman`) instead of hardcoded `yay`.
- **Tab bar spacing**: Added horizontal margins (12px) and increased indicator padding (12px) for proper visual separation between category tabs.
- **Package action refactor**: Deduplicated package install/remove logic into `_executePackageActionStatic` with value capture before component destruction.

### Fixed
- **iNiR style icon**: Replaced invalid "spark" Material Symbol with "terminal" for the Style: iNiR action.
- **Left/Right arrows in search input**: Removed Left/Right arrow key interception from SearchBar to prevent conflict with text cursor movement. Category cycling from search now uses Tab/Shift+Tab only; Left/Right remain available from the action list delegates where there is no text cursor conflict.
- **Up arrow on first item**: Pressing Up on the first action list item now returns focus to the search input via `returnToSearch` signal.
- **Escape key**: Pressing Escape from within the action list now closes the overview.
- **ReferenceError on action execute**: Refactored `onClicked` to capture action/package references before closing the overview, preventing use-after-destroy crashes.

## [2.13.1] - 2026-03-12

### Added
- **Backdrop wallpaper transitions**: Both ii and waffle backdrops now use `WallpaperCrossfader` for smooth wallpaper transition animations matching their workspace counterparts.
- **Animated blur toggle**: New `enableAnimatedBlur` config key for GIF/video wallpapers in both families.
- **Blur transition suppression**: Blur fades out before wallpaper transitions so the change is visible even with windows open, then fades back in after transition completes.
- **Waffle backdrop effects controls**: Vignette, saturation, contrast, and animated blur controls added to waffle backdrop settings.
- **Waffle transition config**: Independent transition settings for waffle wallpapers (`waffles.background.transition`).
- **Spicetify wallpaper theming**: Opt-in Material You color scheme for Spotify via Spicetify with live watch mode — colors update on wallpaper change without restarting Spotify (PR #80 by @yukazakiri).
- **Migration 013**: Auto-patch kde-material-you-colors wrapper on update.
- **Migration 014**: Malloc arena optimization (`MALLOC_ARENA_MAX=2`, `MALLOC_MMAP_THRESHOLD_=131072`) for reduced glibc memory overhead.
- **Migration 015**: Clean orphan config keys (`blurStatic`, `videoBlurStrength` → `thumbnailBlurStrength`) from existing user configs.

### Changed
- **Blur decoupled from awww renderer**: Blur now reads from the crossfader texture regardless of who renders the visible wallpaper, fixing blur not working when parallax is disabled.
- **blurStatic removed**: Blur only activates when windows are present on the workspace. The always-on `blurStatic` option caused rendering issues in both families and has been removed.
- **videoBlurStrength → thumbnailBlurStrength**: Renamed for clarity; migration preserves user values.
- **Saturation/contrast defaults**: Changed from 1.0 to 0 (neutral) for new installs. Existing users keep their values.
- **Backend provider hardcoded**: `awww` backend is now always active (config key ignored, no UI change).
- **Settings surfaces refreshed**: Updated quick options, control panel, and shell surfaces.

### Fixed
- **Wallpaper double-apply**: Prevent duplicate `switchwall.sh` runs with `_applyInProgress` suppression flag and 3-second timer.
- **kde-material-you-colors stacking**: Kill previous daemon instance before launching new one to prevent orphan processes.
- **StyledListView animations**: Use `Transition.enabled` instead of `running` on child animations to prevent animation glitches.
- **Blur alignment**: Reverted `sourceSize÷4` to screen resolution for correct blur positioning.
- **Blur source loading**: Keep wallpaper source always loaded to avoid style-switch freeze.
- **Todo.qml runtime error**: Replaced invalid `Process.exec` with `Quickshell.execDetached`.
- **Config schema sync**: Added `enableOpenCode`, `vscodeEditors` (14 editor forks), and `omp` (oh-my-posh) to schema and defaults — keys existed in theming scripts but were missing from Config.qml.
- **Kitty tab bar colors**: Update live via SIGUSR1 and atomic symlink swap.
- **WaffleConfig stale reference**: Removed UI control for deleted `blurStatic` config key.

### Performance
- **Animation instances**: Replaced 402 `createObject` calls with inline `Animation` instances, eliminating per-animation QObject allocation overhead.
- **Blur GPU gating**: Style-gated `layer.enabled` and `source` on all blur Images — GPU blur work only runs when the active style uses it. Reduced `blurMax` from 100 to 64.
- **Wallpaper caching**: `cache:false` on all wallpaper Images across both families with `sourceSize` constraints to cap decoded pixmap resolution.
- **Thumbnail caching**: Skip `magick` subprocess when thumbnail is already loaded; cache `magick identify` results.
- **Crossfader optimization**: `cache:false` on crossfader slots, release inactive slot texture after transition completes.
- **ColorQuantizer gating**: Only run wallpaper ColorQuantizer when aurora/angel style is active.

### Community
- PR #80 by @yukazakiri — Spicetify wallpaper theming support

## [2.13.0] - 2026-03-08

### Added
- **Wallpaper Coverflow selector**: Browse wallpapers with 3D perspective cards, folder navigation, skew view with momentum physics, and hero crossfade transitions. Full aurora/inir/angel style support.
- **Wallpaper transitions**: Multi-type transitions between wallpapers — crossfade, slide, zoom, and blur-fade — with configurable duration and per-type settings.
- **Bar Taskbar**: Dock apps integrated directly into the horizontal and vertical bar as a taskbar with live window previews, pin/unpin, and window management actions.
- **Fluid Ripple shader**: New pixel-art inspired ripple effect for interactive elements with configurable visual parameters (PR #55).
- **NVENC recording support**: Screen recorder auto-detects Nvidia GPUs and uses hardware NVENC encoding, with VAAPI fallback for AMD/Intel and software fallback chain.
- **GPU resource monitoring**: GPU usage indicator added to bar/vertical bar resource monitors. Configurable indicators (CPU, RAM, GPU, temperature) via settings.
- **Primary monitor selection**: Choose which monitor is primary for bar, dock, and panel targeting in Display settings.
- **Bar scroll customization**: Configure left/right scroll actions on the bar, including workspace scroll direction inversion (PR #53).
- **Overview center launcher**: Option to center the app launcher in the overview dashboard with refined glass surfaces.
- **AwwwBackend service**: External wallpaper rendering via the awww daemon with automatic sync from iNiR's wallpaper config and seamless internal fallback.
- **OpenCode theme generator**: Material You color integration for OpenCode editor via matugen pipeline.
- **Oh-my-posh theme generator**: Material You prompt theme with wallpaper-synced colors.
- **YT Music OAuth**: OAuth setup flow and song rating support for YouTube Music integration.
- **Wallpaper upscale notification toggle**: Hide the "wallpaper was upscaled" notification in background settings.
- **Screen recording settings**: Exposed wf-recorder configuration (codec, format, audio) in settings UI.

### Changed
- **CompactMediaPlayer redesign**: Cleaner blur, centered controls, unified glass surfaces in compact sidebar mode.
- **Settings theming**: Complete aurora/inir/angel style support across all settings pages — cards, overlays, material presets, and section backgrounds.
- **StyledComboBox rewrite**: Full shell theming with proper aurora/inir/angel style dispatch, replacing the stock Qt combo box.
- **Dock performance**: Optimized rebuild logic and reduced binding churn for smoother animations with many windows.
- **MprisController debounce**: Rapid signal bursts from media players are now debounced to prevent UI stutter.
- **Network service debounce**: WiFi scan results debounced to reduce unnecessary UI rebuilds.
- **GTK theming improvements**: GTK3 CSS support, improved GTK4 token mapping, and hardened switchwall color pipeline.
- **btop theme generator**: Rewritten to use Material You design tokens directly.
- **Clipboard panel**: Dark glass background for aurora/angel styles, reset count on wipe.
- **Dark glass unification**: Consistent glass surfaces across compact sidebar controls and quick action cards.

### Fixed
- **Audio volume slider**: Restored `setSinkVolume` with ramp curve to prevent illegal volume increment on slider click.
- **Wallpaper Skew view focus**: Fixed focus-on-reopen bug where the coverflow panel showed wrong image after external wallpaper change.
- **FloatingImage overlay**: Simplified implementation with proper Config access (optional chaining + setNestedValue) and zero-dimension fallback.
- **MaterialSymbol axes**: Clamped `fill` (0–1) and `opsz` (20–48) values to prevent Qt rendering warnings.
- **Booru context menu**: Opens at button edge outside sidebar bounds; fixed Niri grab-loss dismiss.
- **Clipboard self-trigger**: Dock previews no longer contaminate clipboard history; fixed stale `_selfCopy` flag.
- **Booru wallpaper downloads**: Save to `~/Pictures/Wallpapers` instead of unintended directory.
- **Animation guards**: Added `animationsEnabled` checks to Behaviors across multiple widgets to respect reduced-motion preference.
- **Bar GPU icon**: Fixed `memory_alt` icon name; clamped media player width to prevent overflow.
- **Close animations & keyboard focus**: Improved panel close transitions and focus handling (PR #63).
- **Fish autosuggestion contrast**: Fixed low-contrast autosuggestion colors in fish shell (PR #69).
- **Chrome variant theming**: Corrected Material You color mapping for Chrome theme generation (PR #70).
- **Settings overlay background**: Solid background for material/cards/inir styles instead of transparent.
- **Compact sidebar warnings**: Suppressed spurious Connections warnings in compact mode.
- **Screen recording UI**: Simplified layout and fixed style issues in recording settings.
- **Various setup fixes**: Extracted WebEngine build helper, fixed wayland-protocols makedep, SDDM local variable bug, and CRASH_HANDLER build flag.

### Community
- PR #53 by @hakimshifat — Bar scroll customization
- PR #55 — Pixel Fluid Ripple shader
- PR #63 — Close animations, keyboard focus, YtMusic OAuth
- PR #69, #70 — Fish autosuggestion contrast, Chrome variant theming
- PR #74 by @orcusforyou — Lock screen fixes

## [2.12.0] - 2026-02-28

### Added
- **Overview Dashboard panel**: New control center below workspace previews with quick toggles, media player, volume/brightness sliders, weather summary, and system stats. Configurable via `overview.dashboard.*` settings.
- **Events & Reminders system**: Full event management with date-based notifications, calendar integration with event dots, and professional add/edit dialog.
- **Calendar event indicators**: Days with events show colored dots; clicking navigates to Events tab.
- **Reorderable Controls sections**: Drag to reorder sidebar sections (sliders, toggles, devices, media, quick actions) in compact layout. Persisted via `sidebar.right.controlsSectionOrder`.
- **VSCode/Cursor theme generation**: Material You integration for VS Code and Cursor editors with wallpaper-synced colors.
- **Zed editor theme generation**: Material You theme support for Zed (PR #62).
- **Lock screen display name**: Show user's full name (GECOS) instead of username on lock screen.
- **Documentation site**: Next.js static site with GitHub Pages deployment, full feature documentation.
- **Launcher search prefixes**: Document search prefix shortcuts in launcher.

### Changed
- **Dashboard moved to Overview**: DashboardWidget removed from right sidebar; functionality consolidated into OverviewDashboard in the Overview panel.
- **Compact sidebar polish**: Simplified SectionDivider (no lines, just text), enhanced CompactMediaPlayer with cleaner blur and centered controls.
- **README install instructions**: Updated with explicit `./setup install`, `./setup update`, and TUI menu documentation.
- **Events reactivity**: Replaced property-based reactivity with trigger pattern (`_eventsTrigger` counter) for reliable UI updates when events change.
- **ProfileHeader greeting**: Uses primary color instead of subtext for warmer appearance.

### Fixed
- **SDDM install script**: Improved privilege escalation (try cached sudo before pkexec), force X11 display server (kwin_wayland crashes in VMs), handle conflicting display-manager.service symlinks.
- **Installer robustness**: Quote variables for filenames with spaces, correct pacman -Syu logic for interactive/non-interactive modes, i2c-dev module config without subshell functions.
- **DatePicker compatibility**: Fix ComponentBehavior: Bound compatibility issues.
- **Notifications null safety**: Filter null values in stringifyList, add null check in notifToJSON.
- **CompactMediaPlayer**: Add fallback for undefined effectiveIdentity, use MPRIS player volume instead of system audio.
- **Config fallbacks**: Respect false values in enableZed/enableVSCode, use fallback path when XDG_CONFIG_HOME unset.
- **Pomodoro centering**: Properly centered in both compact and default sidebar modes.
- **Settings border color**: Replace undefined colLayer1Border with colLayer0Border.

## [2.11.1] - 2026-02-22

### Changed
- **Cheatsheet keybinds grouped by category**: Keybinds now display in separate cards per category (System, ii Shell, Window Management, etc.) with icon headers and count badges. Search still shows flat filtered results.
- **Periodic table responsive sizing**: Element tiles dynamically scale to fit the cheatsheet panel width (36–70px) instead of hardcoded 70px. No more horizontal scrolling required.
- **Quick Launch editor redesign**: Replaced bulky outlined text fields with compact pill-shaped inline fields. Single-row layout per shortcut with icon preview, hover effects, and animated delete button.
- **Displays settings moved to General**: Per-monitor bar/dock visibility controls moved from Interface to General settings page, always visible regardless of monitor count. Shows monitor name and resolution.

### Fixed
- **SDDM password characters blinking**: Password shape indicators no longer re-animate when typing new characters. Replaced integer Repeater model (which recreates all delegates) with ListModel (preserves existing delegates). Matches lockscreen behavior.
- **Cheatsheet style consistency**: Added angel and aurora style branches to keybind rows and periodic table cards for proper 5-style support.
- **SongRec music recognition**: Updated command from deprecated `audio-file-to-recognized-song` to `recognize -j` for compatibility with newer songrec versions.

## [2.11.0] - 2026-02-21

### Added
- **SDDM Pixel theme**: Material You login screen — session selector, cycling fail messages, wallpaper-synced colors. Auto-applied on fresh install.
- **Angel global style**: Fifth visual style (neo-brutalism glass) across all shell surfaces
- **Firefox MaterialFox theming**: Auto-generated Material You colors for Firefox via matugen template
- **Terminal theming: btop, lazygit, yazi**: 10 TUI tools now auto-theme with wallpaper colors (foot, kitty, alacritty, starship, fuzzel, pywalfox, btop, lazygit, yazi). Individual toggles in Settings.
- **Terminal color controls**: Saturation and brightness sliders for fine-tuning generated terminal colors
- **Overlay theming options**: Scrim dim, background opacity, and blur toggle in Settings
- **Waffle per-monitor wallpaper**: Full UI with monitor frame preview + thumbnail grid in Waffle settings

### Changed
- **Color pipeline centralized**: Matugen generates `colors.json` only; Python handles all app configs (GTK, KDE, terminals, Vesktop, Fuzzel) — consistent primary color across everything
- **Qt theming via plasma-integration**: Required dependency for Material You in Qt apps. Migration 011 auto-patches existing installs. New doctor check verifies it's working.
- **darkly → darkly-bin**: Pre-built binary on Arch saves ~5 min on fresh install
- **Setup TUI overhaul**: Consistent `log_*/tui_*` branding across Arch, Debian, and Fedora installers
- **GTK4 dark mode**: Template applies dark mode unconditionally
- **Dolphin integration**: SingleClick mode + "Open terminal here" context menu via kservicemenurc
- **quickshell-git conflict**: Installer handles existing `-git` package, prefers official repos; adds ffmpeg as dependency

### Fixed
- **Terminal colors not updating**: Root cause — venv activation failed in QML `execDetached` context when `ILLOGICAL_IMPULSE_VIRTUAL_ENV` was unset
- **SDDM Qt5 compatibility**: Full rewrite for SDDM's Qt5 runtime (model roles, easing curves, font loading)
- **Wallpaper theming**: Stop guessing thumbnails by basename, clear stale paths on video→image switch, kill previous switchwall before starting new
- **Video first-frame**: `seek(0)` after pause ensures frame display
- **Qt apps white on dark**: Fixed GTK4 CSS and terminal venv resolution for Nautilus and KDE apps
- **Waffle notifications**: Expand direction, calendar lag, animation cleanup
- **Pomodoro timer**: Timer editing no longer requires double-tap
- **Settings search**: Improved result relevance — dynamic registry results scored higher, section delimiter parsing unified
- **Capture windows**: No longer trashes clipboard during screenshot
- **Foot colors**: Switched to `inir-colors.ini`, removed stale `colors.ini` include
- **Matugen config**: Use user config at `~/.config/matugen/`, not non-existent defaults path
- **Config safety audit**: 34 fixes — unsafe writes→`setNestedValue()`, unsafe reads→safe defaults
- **Waffle video backdrop**: Show frozen first frame when animated wallpapers disabled (was showing nothing)
- **Fresh install**: 0-byte wallpaper recovery, version.json tracking, polkit auto-detection, env vars in all shells, conflict auto-disable, dynamic wallpaper selection

## [2.10.1] - 2026-02-13

### Added
- **Desktop right-click context menu**: Right-click on the desktop background opens a context menu with Mission Center, Overview/Task View, Settings, Wallpaper Selector, Terminal, Media Controls, Lock Screen, and Power Menu
- **Bar right-click context menu (ii family)**: Right-click on the horizontal or vertical bar opens a context menu with Mission Center and Settings
- **DesktopShellContextMenu component**: Reusable context menu widget for desktop backgrounds, respects all three global styles (Material, Aurora, iNiR)

### Changed
- **Bar context menu positioning**: Vertical bar popup opens toward screen center (right when bar is left, left when bar is right) following the dock pattern; horizontal bar popup opens above when bar is at bottom, below when at top
- **Desktop context menu close behavior**: Left-click on desktop closes the menu; right-click repositions it — avoids layer-shell backdrop conflict on Niri

## [2.10.0] - 2026-02-13

### Added
- **Multi-monitor wallpaper support**: Per-monitor wallpaper and backdrop paths via WallpaperListener service
- **Video first-frame system**: Automatic ffmpeg extraction and caching of first-frame JPGs for video wallpapers
- **Per-monitor aurora/glass**: Bar, dock, and sidebars use per-screen wallpaper for blur and color quantization
- **Wallpaper selector multi-monitor targeting**: Auto-detects focused monitor, opens on target screen, per-monitor selection
- **Per-monitor backdrop paths**: Each monitor can have its own backdrop wallpaper independent of global setting
- **Derive theme colors from backdrop**: New toggle in settings — all color generation sources (matugen, ColorQuantizer, aurora) switch to backdrop wallpaper when enabled
- **Card right-click swap**: Right-click on the front card toggles between main wallpaper and backdrop views
- **Backdrop card focus borders**: Selection border overlay when backdrop card is in front and selected
- **DockPreview toplevel reactivity**: Auto-close preview when app exits, update on toplevel changes
- **Per-monitor random wallpapers**: Random wallpaper scripts (konachan, osu) support focused monitor targeting

### Changed
- **Card clipping**: Parent-level `layer.enabled + OpacityMask` replaces per-image masking — all children (gradients, labels, badges) now properly clip to rounded corners
- **Card scaling quality**: `layer.smooth` on scaled cards for sharper text and badges when zoomed out
- **Video/GIF display**: Always load AnimatedImage for GIFs (frozen when animation disabled); replaced QtMultimedia Video with first-frame Image in previews
- **Color pipeline**: ColorQuantizer and effectiveWallpaperUrl return image-safe sources for videos (first-frame cache → config thumbnail → trigger generation)
- **switchwall.sh**: Per-monitor wallpaper changes skip global color regeneration; `--noswitch` reads current wallpaper from config
- **CryptoWidget**: Cache staleness check — only refresh if older than refreshInterval (default 300s)
- **WaffleConfig**: Use `Config.setNestedValue()` instead of direct property mutation

### Fixed
- **Black peaks on cards**: Gradient and label overlays no longer escape rounded corners (`clip:true` only clips rectangular)
- **Aurora colors for video wallpapers**: ColorQuantizer receives first-frame images instead of undecoded video URLs
- **Backdrop changes all monitors**: Per-monitor backdrop selection now only affects the selected monitor
- **White line above wallpaper path**: Removed hardcoded separator — `Layout.topMargin` provides sufficient spacing
- **Derive theme colors noop**: Toggle now wires through to Appearance.qml ColorQuantizer, Wallpapers.effectiveWallpaperPath, and switchwall.sh matugen source

## [2.9.1] - 2026-02-11

### Added
- **Weather location debouncing**: Wait 1.5 seconds after user finishes typing before triggering geocoding to reduce API calls
- **Weather geocoding improvements**: Smarter display name formatting (city, country) for manual location entries
- **Cliphist lazy image decode**: Only decode images when they become visible, reducing process spam
- **YtMusic dependency reporting**: Show exactly which dependencies are missing and how to install them

### Changed
- **GitHub templates**: Streamlined issue and PR templates for clarity and conciseness
- **Package dependencies**: Added missing required commands to doctor.sh and PKGBUILDs (python, xdg-utils, curl, git, swayidle, fuzzel, pacman-contrib, ddcutil, translate-shell)
- **PACKAGES.md documentation**: Synchronized with actual package requirements

### Fixed
- **Video wallpaper blur**: Blur effect now works correctly with video wallpapers (removed video guard clause)
- **Overlay pinned widgets**: Pinned widgets now display correctly when the overlay is closed
- **Clipboard self-trigger**: Prevented clipboard from refreshing when copying its own entries
- **YtMusic mpv-mpris**: Made mpv-mpris plugin optional so playback works without it
- **YtMusic cookie path**: Fixed path for cookie file used by mpv
- **Weather re-fetch**: Prevent duplicate location resolution on shell restart with manual coordinates

## [2.9.0] - 2026-02-11

### Added
- **Shell update overlay**: New layer-shell panel with commit log, changelog preview, and local modifications detection
- **Shell update details**: Click bar indicator to open detailed overlay instead of direct update
- **Weather manual location**: City name input, manual lat/lon coordinates, and GPS support via geoclue
- **Weather geocoding**: Forward geocoding (city → coords) and reverse geocoding (coords → display name) via Nominatim
- **Waffle themes redesign**: Theme cards with live color preview circles, quick-apply, inline rename, import/export
- **WWaffleStylePage options**: Start menu scale slider, clock format options, bar sizing controls (height, icon size, corner radius), desktop peek section
- **Waffle pages icon audit**: Replaced generic icons with descriptive FluentIcons across all settings pages
- **Ko-fi funding**: Added ko_fi to FUNDING.yml

### Changed
- **Waffle settings isolation**: Waffle family always opens its own Win11-style settings window, simplified IPC toggle logic
- **Win11 visual polish**: Redesigned waffle settings widgets with shadows, compact sizing, animated transitions using Looks.transition tokens
- **Weather priority**: Manual coords > manual city > GPS > IP auto-detect
- **ShellUpdates service**: Added overlay state management, manifest parsing, IPC handlers (toggle/open/close/check/update/dismiss)

### Fixed
- **Config schema sync**: Added 6 missing altSwitcher properties, enableAnimation for WaffleBackground, noVisualUi and taskView.closeOnSelect defaults
- **Settings bugs**: Fixed BarConfig layout property name, WaffleConfig bindings and spacing
- **YtMusic persistence**: Connection state and resolvedBrowserArg now persist across restarts
- **YtMusic cookies**: Always use --cookies-from-browser instead of intermediate cookie files, resolve Firefox fork profile paths
- **YtMusic debugging**: Added stderr capture and logging for mpv, converted shell commands to proper array-based Process commands
- **Waffle start menu overflow**: Added clip, Flickable wrapper, min/max height constraints, reduced recommended items from 6 to 4

## [2.8.2] - 2026-02-09

### Added
- **Dock screen filtering**: `screenList` config option for per-monitor dock control, matching bar behavior (thanks @ainia for the reminder)

### Fixed
- **Dock animations**: Resolved flickering during app launch and drag operations (PR #40 by @Legnatbird)

## [2.8.1] - 2026-02-08

### Added
- **Settings search**: Granular per-option search index with spotlight scroll-to navigation
- **Terminal detection**: Auto-detect installed terminals in color config section on first expand
- **Crypto cache**: Persist crypto widget prices and sparkline data across shell restarts
- **Notification options**: `ignoreAppTimeout` and `scaleOnHover` config properties

### Changed
- **Bar center layout**: Both center groups now share effective width so workspaces stay perfectly centered regardless of active utility button count
- **Screen cast toggle (PR #29)**: Simplified to always-interactive toggle with configurable output; removed monitor count detection overhead

### Fixed
- **Media player duplication**: Bottom overlay now uses `displayPlayers` with title/position dedup, matching bar popup behavior
- **Notification popup animations**: Differentiated popup vs sidebar behavior — popups use instant height changes to avoid Wayland resize stair-stepping, with height buffer and clip to prevent content overflow
- **Hardcoded animations**: Replaced raw `NumberAnimation`/`ColorAnimation` with `Appearance.animation` and `Looks.transition` design tokens across TimerIndicator, KeyboardKey, BarMediaPlayerItem, ThemePresetCard, TilingOverlay, and WidgetsContent
- **Screen cast settings**: Added null safety, `setNestedValue` for output field, synced defaults with Config.qml schema
- **Shell updates**: Prevented double repository search fallback when version.json exists but lacks `repo_path`

## [2.8.0] - 2026-02-04

### Added
- **Screen cast toggle**: Bar utility button for Niri screen casting with configurable output (PR #29 by @levpr1c)
- **System sounds volume control**: Configurable volume for timer, pomodoro, and battery notification sounds

### Changed
- **Video wallpapers**: Replaced mpvpaper with Qt Multimedia for native video wallpaper support

### Fixed
- **Terminal color theming**: Auto-fix for Alacritty v0.13+ import order requirement - colors now update correctly with wallpaper changes (Issue #30)
- **Package installation**: Replaced non-existent `matugen-bin` AUR package with `matugen` from official Arch repos (Issue #32)
- **Waffle background**: Added missing optional chaining in config access to prevent startup errors

## [2.7.0] - 2026-01-21

### Added
- **Bar module toggles**: Individual enable/disable options for bar modules (resources, media, workspaces, clock, utility buttons, battery, sidebar buttons)
- **Region search**: Google Lens action via IPC (`region.googleLens`)

### Changed
- **Media player pipeline**: Centralized filtering/deduping via `MprisController.displayPlayers` for consistent behavior across widgets
- **Cava visualizer**: Debounced process activation to avoid rapid stop/start loops

### Fixed
- **Shell performance**: Reduced stutter by rebuilding MPRIS player lists imperatively instead of hot bindings
- **Bar stability**: Null-safe config access for bar components to prevent startup `ReferenceError`
- **Darkly theme generation**: Adaptive clamping to prevent icons/colors from collapsing to pure black/white

## [2.6.0] - 2026-01-11

### Added
- **User modification detection**: Setup now detects user-modified files and preserves them during updates
- **Themes UI favorites**: Star your favorite color themes for quick access in settings
- **Quick Access section**: Combined favorites + recently used themes in compact grid
- **Temperature sensor support**: Extended hwmon detection for older hardware (k10temp, coretemp, etc.)
- **Control Panel**: New unified control panel with modular sections
- **Tiling Overlay**: Visual overlay for tiling operations
- **Tools tab**: New tools section in settings
- **GIF wallpaper support**: Native animated GIF wallpapers with performance optimizations
