# Settings

Settings is where you change how iNiR looks and behaves. Every option is in there, so you never need to edit a file.

## Open Settings

<!-- preview shot=settings -->

- **Super+,** opens Settings in any family.
- **Material**: Settings opens over the desktop as a layer, or as its own window. Pick one under Settings › Modules › Settings UI › Overlay mode (live preview).
- **Waffle**: Waffle Settings is always its own window.
- **iRiS**: Settings opens over the desktop, or as a window. Pick one under iRiS Settings › Home › Settings window › Opens as.
- **NiHiL**: Settings opens as a window or over the desktop. Choose under NiHiL Settings › System › Desktop › Settings over the desktop.
- **ANSi**: Settings opens over the desktop, or as its own window with **as a window** in its corner.

## How pages are organised

**Material** groups its pages in the sidebar as Essentials, Appearance, Shell, System and Reference. Pages include Quick, Bar, Wallpaper, Themes, Panels, Dock, Sidebars, Modules and iRiS.

- To reorder the sidebar or hide pages, use the Arrange page.
- Hidden pages stay in search.
- Modules › Settings UI › Design picks Expressive or Classic (the Settings of v2.33); Overlay mode opens Settings over the desktop, so each change shows as you make it.

**Waffle** groups its pages in the sidebar. Open Personalization for the taskbar, wallpaper and themes, or Windows & layout for panels, family switching and workspace settings. The address bar shows the current path and lets you go back or search. Ctrl+PageDown and Ctrl+PageUp move between groups.

**iRiS** lists its areas in the sidebar. See [iRiS](IRIS.md) for the list. Alt+Left and Alt+Right go back and forward, and Ctrl+Up and Ctrl+Down move between areas.

**NiHiL** groups options into pages in the sidebar. Use Alt+1 through Alt+9 to switch pages, and see [NiHiL](NIHIL.md) for its layout and keyboard controls.

**ANSi** lists its pages down the side and unfolds the sections of the one you are on. The arrows move and change, Enter opens a list, **U** undoes one option and **/** searches. See [ANSi](ANSI.md).

## Search

Press **Ctrl+F** in any family and type. Search matches option names, descriptions and keywords, and shows where each option lives.

## Easy and Advanced mode

Material has two modes. Advanced shows every page and option, and it is the default. Easy shows only the essential pages and sections. Switch between them with the button in the Settings header, or with Settings › Modules › Settings UI › Easy mode (essentials only).

Waffle and iRiS do not have Easy mode.

## Where settings are saved

Main settings are stored in `~/.config/inir/config.json`. Settings writes it for you. Some independent runtime data and migrated data have their own storage.

The file can include persisted default values as well as custom settings. Missing keys take their values from the schema defaults. It has two kinds of
sections:

- **Shell sections** hold what every family shares: `weather`, `ytmusic`, `apps` (your pinned apps live in
  `apps.pinned`), `notifications`, `lock`, `idle`, `background`, colours and fonts under `appearance`, and so on.
  Change one and every family follows.
- **One section per family** holds only how that family looks: `material` (bar, sidebars, dock, control panel,
  dashboard and the global style under `material.style`), `waffles`, `iris`, `nihil` and `ansi`. A family never reads another
  family's section, so tuning Material's bar can't move anything in iRiS.
- **Taking from another family is a visible switch.** Material's global style (Aurora, Angel, Zzz... and its
  transparency) reaches the shared screens only under Material, and under Waffle while **Take style from Material**
  (`waffles.theming.styleFromMaterial`) is on. Each family declares it in its `plugin.json` (`settings.globalStyle`,
  with `when` naming the switch); under iRiS, or Waffle with the switch off, the shared screens use plain defaults.

Older files (from before this split, with `bar`, `sidebar`, `dock` or `material.style.globalStyle` at the top) are
moved into place the first time the shell starts. Your values come along; nothing to do by hand.
