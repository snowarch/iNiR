# Theming Architecture

Theming runs in two stages. `inir-accel switchwall-native` writes palette files to `~/.local/state/quickshell/user/generated/`, then `inir-accel applycolor-native` hands them to each app.

## Palette generation

- Inputs: a wallpaper (`switchwall-native <shell-root> --image`), a seed colour (`--color`), light or dark (`--mode`), a scheme (`--scheme`), and iRiS's surface (`iris-surface.json`) when iRiS is the family and its apps follow Material. Presets in `modules/common/ThemePresets.qml` use the native preset publisher.
- `inir-accel material-colors`, called by `inir-accel switchwall-native`, is the only palette generator. It renders the templates in `~/.config/matugen` (installed from `defaults/matugen/`) with `{{colors.<token>.<mode>.<prop>}}` placeholders. matugen is gone, but the paths keep its name.

| File | Use |
|---|---|
| `colors.json` | Shell and UI palette, read by `MaterialThemeLoader.qml` |
| `palette.json` | Shell palette, read by most target modules |
| `app-palette.json` | Palette for the app targets |
| `terminal.json` | Terminal palette |
| `material_colors.scss` | Compatibility values for the terminal, editor and Zed targets |
| `theme-meta.json` | `source`, `mode` and `scheme` |

`palette.json` and `terminal.json` override matching values from `material_colors.scss`.

## Target application

- `inir-accel applycolor-native` runs every enabled native target and declared plugin module. `MaterialThemeLoader.qml`, the installer and the Settings button for open terminals call it.
- `inir-accel apply-targets-native` runs the targets you name (`inir theme apply`).
- Built-in manifests and templates live in `defaults/colors/`; their writers are in Accel. Plugin manifests retain their own `colors/targets/` and `colors/modules/`. See [Theming Targets](THEMING_TARGETS.md) and [Theming Modules](THEMING_MODULES.md).

## Runtime

- `services/ThemeService.qml` picks the theme. Auto themes run `inir-accel switchwall-native`. A manual change also runs `inir-accel system24-themegen` for Vesktop when `enableVesktop` is on.
- `services/MaterialThemeLoader.qml` reads `colors.json` and `app-palette.json`, and debounces the `inir-accel applycolor-native` run.
- `services/Lume.qml` keeps text readable over the wallpaper. It reads `WallpaperLuma`, not these files.
