# Theming Targets

A target is one app integration. Built-in targets have a manifest in `defaults/colors/targets/<id>.json` and a native writer in Accel. Custom targets can declare a script instead. An installed plugin can bring its own (see [Targets from a plugin](#targets-from-a-plugin)). The `inir theme` command lists, checks, applies and scaffolds them.

## Declared targets

Automatic application honours the manifest’s `configKey`. Native writers also handle their own settings, including independent GTK/Qt flags and withdrawal of disabled themes.

| Target | Native writer | Automatic gate | Reads |
|---|---|---|---|
| `gtk-kde` (GTK, KDE, Qt) | `gtk-kde` | writer | `app-palette.json`, `palette.json` |
| `terminals` | `terminals` | `enableTerminal` | `app-palette.json`, `palette.json`, `terminal.json`, `material_colors.scss` |
| `umbriel` (borders, overview, tab and title bars) | `umbriel` | writer | `colors.json` |
| `hyprland` (borders and groups) | `hyprland` | writer | `colors.json` |
| `rin` (window edges, focus outline, title bars, switcher; only on Rin) | `rin` | writer | `theme-meta.json` |
| `editors` (VSCode, OpenCode, Neovim) | `editors` | writer | `app-palette.json`, `palette.json`, `terminal.json`, `material_colors.scss` |
| `zed` | `zed` | `enableZed` | `app-palette.json`, `palette.json`, `terminal.json`, `material_colors.scss` |
| `chrome` (Chromium family) | `chrome` | writer | `app-palette.json`, `palette.json`, `theme-meta.json` |
| `firefox` (Firefox family) | `firefox` | writer | `app-palette.json` |
| `spicetify` | `spicetify` | `enableSpicetify` | `app-palette.json`, `palette.json` |
| `sddm` | `sddm` | `enableAppsAndShell` | `app-palette.json`, `palette.json` |
| `steam` | `steam` | `enableSteam` | `app-palette.json`, `palette.json`, `colors.json` |
| `pear-desktop` | `pear-desktop` | `enablePearDesktop` | `app-palette.json`, `palette.json`, `colors.json` |
| `limusic` | `limusic` | writer | `app-palette.json`, `palette.json`, `colors.json` |
| `cava` | `cava` | writer | `palette.json` |
| `claude-code` | `claude-code` | writer | `terminal.json`, `palette.json`, `theme-meta.json` |

The toggles are in Material Settings › Advanced › Color. iRiS Settings has its own App colours group. Vesktop has no target: `ThemeService` runs `inir-accel system24-themegen` for it.

## Commands

```bash
inir theme list-targets          # id, label, category, native writer/module, inputs
inir theme inspect terminals     # manifest, writer/module path, inputs that exist
inir theme doctor [id]           # errors on a missing module; warns on missing inputs, a non-executable module or a gate that is off
inir theme apply <id...|all>     # runs the selected writers now; their own settings still apply
inir theme scaffold <id>         # writes a manifest and a stub module, never overwrites
```

`scaffold` takes `--label`, `--category` (default `custom`), `--inputs` (default `app-palette.json palette.json`), `--config-key` (default `appearance.wallpaperTheming.enableAppsAndShell`), `--index` (the module number, default `70`), `--module` and `--description`.

## Adding a target

1. Run `inir theme scaffold myapp --label "My App" --inputs palette.json`.
2. Fill in `defaults/colors/modules/70-myapp.sh`. Read the palette from `~/.local/state/quickshell/user/generated/` and write the app's files.
3. Run `inir theme doctor myapp`, then `inir theme apply myapp`.

Declare only `palette.json` unless the app needs ANSI colours. Then add `terminal.json` or `material_colors.scss`.

## Targets from a plugin

A hub plugin (a component, linked at `modules/<id>`) brings a target the same way, inside its own folder:
`colors/targets/<id>.json` and the script it names in `colors/modules/`. `applycolor-native`, `apply-targets-native` and
`inir theme` list it next to the shell's own, so it runs on every theme change; `inir hub install` and `update` run
it once as it lands. The script cannot find the shell from where it is installed, so it sources the runtime through
`INIR_COLOR_RUNTIME`:

```bash
source "${INIR_COLOR_RUNTIME:?run by iNiR: inir theme apply myapp}"
```

`fastfetch` in inir-hub (`components/fastfetch`) is one.
