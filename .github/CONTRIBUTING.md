# Contributing to iNiR

## Branch Model

| Branch | Role |
|--------|------|
| `main` | Stable. What users install and what `./setup update` ships. |
| `prerelease` | Development. All changes land here first. |

Every pull request targets `prerelease`. The maintainer tests `prerelease`
on a real setup before merging it into `main`: nothing reaches users
without that pass.

## Reporting issues

Stable (`main`) is for everyday use. `prerelease` is the testing channel and can contain fixes that are not in stable yet. On a CLI that supports channels, `inir channel prerelease` switches to it and `inir update` installs available updates. Staying on stable is fine.

Use the bug form and provide exact versions, reproduction steps and relevant evidence. Mention local patches, multiple shell installations or inherited compositor settings when relevant. Do not post secrets or entire private configurations. Setup questions belong in Discussions or Discord. A confirmed defect is not closed for inactivity. If a maintainer explicitly requests missing information, we allow 14 days for a reply; an unanswered report may be closed as not planned and revisited with new evidence. Proposals outside the roadmap may be closed without implying the idea is invalid. Hardware-specific fixes are qualified by what was actually tested.

## How to Contribute

1. Fork the repository and clone your fork
2. Create a branch from `prerelease`: `git checkout -b fix/descriptive-name origin/prerelease`
3. Make your changes following the patterns below
4. Test: `inir restart && inir logs | tail -50`
5. Commit with a clear message (see conventions below)
6. Push and open a pull request against `prerelease`

## Development Setup

```bash
git clone https://github.com/YOUR_USERNAME/inir.git
cd inir
./setup install
inir run
```

iNiR hot-reloads: saving a file applies it to the running shell
immediately. When you need a clean slate:

```bash
inir restart                    # Restart the supervised shell service
inir logs -f                    # Follow live logs while you test
```

Do not run `qs kill -c inir` or a bare `qs -c inir`: the shell runs as a
supervised systemd service, and raw quickshell commands leave it unmanaged.

## Commit Conventions

- Subject `type(scope): what changed`, lowercase, no period, under 60 characters: `fix(bar): no crash when the weather widget is off`
- Be specific: not "fix bug" or "update code"
- One logical change per commit (one feature, one fix, one refactor)
- When addressing a GitHub issue, include `Refs owner/repo#number` in the body; use `Fixes owner/repo#number` for a complete, tested fix. GitHub closes it when that commit reaches the default branch. A maintainer may close earlier for a verified, distributed prerelease fix with the channel clearly identified.
- Body (optional): the **why**, in three short lines at most. No measurements, no history, no list of what you touched

## Comments

A comment earns its place only when it states a constraint the code can't show and would otherwise be broken:
an engine limit, a binding loop, a cost trap, a packed contract. Never what the code does, how you found the
bug, a date, or a measurement. One or two lines each, and none around code you did not change.

A PR that is mostly comments is returned to be trimmed before review.

## Branch Naming

| Type | Format | Example |
|------|--------|---------|
| Feature | `feat/short-description` | `feat/bluetooth-battery-level` |
| Bug fix | `fix/short-description` | `fix/bar-crash-on-resize` |
| Refactor | `refactor/short-description` | `refactor/audio-service-cleanup` |

## Project Structure

See [Architecture](../docs/ARCHITECTURE_OVERVIEW.md) for the whole map. Key directories:

| Directory | What it contains |
|-----------|-----------------|
| `modules/` | UI components (30+ subdirs) |
| `modules/common/` | Shared infrastructure: **high risk, be careful** |
| `modules/<family>/` | Material, Waffle and iRiS: plugins from [inir-hub](https://github.com/snowarch/inir-hub), linked in; their code is contributed there |
| `services/` | 70+ runtime singletons |
| `scripts/` | CLI launcher, theming pipeline, helpers |
| `sdata/` | Install/update lifecycle |
| `defaults/` | Shipped default config and app configs |
| `translations/` | Strings the base shows (18 languages); a family keeps its own in its plugin |

## Mandatory Patterns

### Config System

```qml
// Reading: always available after Config.ready
Config.options.material.bar.autoHide.enable        // schema-declared, typed
Config.options?.material?.bar?.autoHide?.enable      // also fine: ?. is harmless

// Writing: ALWAYS setNestedValue, never direct assignment
Config.setNestedValue("material.bar.autoHide.enable", true)    // persisted
Config.options.material.bar.autoHide.enable = true              // NOT persisted
```

**Adding a new config key** requires updating together:
1. `modules/common/ConfigOptions.qml`: schema definition
2. `defaults/config.json`: default value
3. Consumer(s)
4. Settings UI in **both** families (ii and waffle) if user-facing

### Visual Tokens

Never hardcode colors, rounding, or spacing:

```qml
// ii family
color: Appearance.colors.colPrimary
radius: Appearance.rounding.normal

// waffle family
color: Looks.surfaceColor

// NEVER
color: "#FF6200EE"
radius: 8
```

### Style Dispatch

Six styles with priority **zzz > angel > inir > aurora > material** (cards
is derived from material):

```qml
color: Appearance.zzzEverywhere ? Appearance.zzz.paper
     : Appearance.angelEverywhere ? Appearance.angel.colGlassCard
     : Appearance.inirEverywhere ? Appearance.inir.colLayer1
     : Appearance.auroraEverywhere ? Appearance.aurora.colSubSurface
     : Appearance.colors.colLayer1
```

### Compositor Guards

Never assume a single compositor:

```qml
if (CompositorService.isNiri) { /* niri-only */ }
if (CompositorService.isHyprland) { /* hyprland-only */ }
```

### Distribution Guards

iNiR runs on Arch, Fedora, Debian, Void and Nix. Support for one never changes what the others run: check what the
host has (`/run/systemd/system`, `command -v`), never the distro's name, and keep the existing path beside yours.
Power actions go through `Session.powerAction`, package updates through `PackageSearch`.

A PR that takes a system command or option away from another distribution says why, or it gets closed.

### IPC Functions

All IPC functions must declare return types:

```qml
IpcHandler {
    target: "myService"
    function getData(): string { return String(value) }
    function doThing(): void { /* ... */ }
}
```

### New QML Files

```qml
pragma ComponentBehavior: Bound  // always first line

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services
```

- One component per file, PascalCase filename
- `id: root` for the root element
- Typed properties (`bool`, `int`, `string`, `list<string>`) over `var`

### Null Safety

```qml
property var windows: NiriService.windows ?? []
property string name: NiriService.focusedWindow?.title ?? ""
```

## High-Risk Areas

These files have hundreds of consumers: prefer add-only changes:

- `modules/common/Appearance.qml`: all ii module visuals
- `modules/common/Config.qml`: all config read/write (the schema is `ConfigOptions.qml`)
- `GlobalStates.qml`: panel visibility state
- `services/Translation.qml`: all i18n strings

## Sync Groups

Always update these together:

| When you change... | Also update... |
|---|---|
| Config schema | `defaults/config.json` + consumer(s) |
| A service | `services/qmldir` (if new) |
| A shared widget | `modules/common/widgets/qmldir` (if new) |
| IPC targets | The `///` comment above the `IpcHandler` and each function (the IPC page is built from them) |
| Dependencies | `docs/PACKAGES.md` |

## Config changes

There are no migrations. When a key or file changes, read the old one as a fallback, or have the update set it right in place (`repair_update_owned_state` in `setup`): safe to run on every update, and only on what iNiR wrote.

## Translations

- Use `Translation.tr("English text")` in QML: the English text is the key
- A string the base or two families show goes in `translations/`; one only a family shows goes in that family's `translations/` in inir-hub
- See existing translations for the format

## AI-Assisted Contributions

Using AI tools to write code is fine: shipping their output untested is
not. Before opening a PR:

- Run your change on a real iNiR setup and exercise the exact flow you
  touched. "It looks right" is not testing.
- Describe in the PR what you ran and what you observed.
- No invented APIs: every Quickshell/iNiR API you call must exist. Check
  existing code or the [Quickshell docs](https://quickshell.org/docs/).
- No drive-by reformatting, file restructuring, or boilerplate comments
  around code you did not change.
- Keep AI attributions (bot co-author trailers, "generated with" footers)
  out of commits and code.
- Disclose AI usage in the PR template's checklist (which tool/model):
  it is not held against you; it tells the reviewer where to look.

PRs with no evidence of real testing may be closed without detailed review.

## License

iNiR is GPL-3.0 with the additional terms in [NOTICE](../NOTICE): keep the credit, don't pass the work off
as yours, and the names and logos aren't included. By contributing you license your work under GPL-3.0
and accept that those same terms apply to it. You keep your authorship; it shows in the history.

## Code of Conduct

This project follows a [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold it.

## Getting Help

- [Discord](https://discord.gg/pAPTfAhZUJ)
- [Issue tracker](https://github.com/snowarch/inir/issues)
