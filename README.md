<p align="center">
  <img src="docs/images/readme/header.webp" alt="iNiR: Glyph wallpaper and desktop widgets" width="100%">
</p>

<p align="center">
  A desktop shell for <a href="https://github.com/YaLTeR/niri">Niri</a> and <a href="https://github.com/noctalia-dev/umbriel">Umbriel</a>, with experimental <a href="https://hypr.land">Hyprland</a> and <a href="https://github.com/mahkoh/jay">Jay</a> support.<br>
  Five families, one Settings window, and updates with automatic rollback.
</p>

<p align="center">
  <a href="https://inir.space">inir.space</a> ·
  <a href="https://inir.space/docs/install/">Install</a> ·
  <a href="https://inir.space/docs">Docs</a> ·
  <a href="https://inir.space/hub">Hub</a> ·
  <a href="https://inir.space/changelog">Changelog</a> ·
  <a href="https://discord.gg/pAPTfAhZUJ">Discord</a>
</p>

<p align="center">
  <sub>
    <a href="README.md">English</a> · <a href="docs/readme/README.es.md">Español</a> · <a href="docs/readme/README.ru.md">Русский</a> · <a href="docs/readme/README.zh.md">中文</a> · <a href="docs/readme/README.ja.md">日本語</a> · <a href="docs/readme/README.pt.md">Português</a> · <a href="docs/readme/README.fr.md">Français</a> · <a href="docs/readme/README.de.md">Deutsch</a> · <a href="docs/readme/README.ko.md">한국어</a> · <a href="docs/readme/README.hi.md">हिन्दी</a> · <a href="docs/readme/README.ar.md">العربية</a> · <a href="docs/readme/README.it.md">Italiano</a>
  </sub>
</p>

## Families

<p align="center"><img src="docs/shots/readme-iris.webp" alt="iRiS" width="100%"><br><sub><b>iRiS</b> · One Island on any edge that becomes what you open, plus a dock</sub></p>

<table>
<tr>
<td width="50%" valign="top"><img src="docs/shots/readme-material.webp" alt="Material" width="100%"><br><sub><b>Material</b> · A bar on any edge, sidebars, overview, global styles</sub></td>
<td width="50%" valign="top"><img src="docs/shots/readme-waffle.webp" alt="Waffle" width="100%"><br><sub><b>Waffle</b> · A Windows 11 taskbar, Start and panels, in Fluent or Liquid glass</sub></td>
</tr>
<tr>
<td width="50%" valign="top"><img src="docs/shots/readme-nihil.webp" alt="NiHiL" width="100%"><br><sub><b>NiHiL</b> · A glass bar on any edge and one dashboard beside it</sub></td>
<td width="50%" valign="top"><img src="docs/shots/readme-ansi.webp" alt="ANSi" width="100%"><br><sub><b>ANSi</b> · The desktop as a terminal: status lines, a tiled board and a command line</sub></td>
</tr>
</table>

`Super+Shift+W` switches between them. More looks, widgets, themes and web apps are in the [hub](https://inir.space/hub).

<table>
<tr>
<td width="33%" valign="top"><img src="docs/shots/readme-settings.webp" alt="Settings" width="100%"><br><sub><b>Settings</b> · Each option previews what it changes</sub></td>
<td width="33%" valign="top"><img src="docs/shots/readme-edit.webp" alt="Desktop" width="100%"><br><sub><b>Desktop</b> · Widgets you place, size and stack</sub></td>
<td width="33%" valign="top"><img src="docs/shots/readme-lock.webp" alt="Lock" width="100%"><br><sub><b>Lock</b> · The time and your music</sub></td>
</tr>
</table>

## Install

```bash
git clone https://github.com/snowarch/inir.git
cd inir
./setup install
```

Arch, Fedora, Debian, Ubuntu, Void, AerynOS and NixOS. The [install guide](https://inir.space/docs/install/) has what each one needs. It runs on Niri and Umbriel; Hyprland and Jay support are experimental. [Compositors](https://inir.space/docs/compositors/) shows how to add each.

## Update

```bash
inir update
```

Your config and your edits stay. If the new version doesn't start, the update puts back the one you had.

### Release channels

Stable (`main`) is the default for everyday use. The public `prerelease` channel receives newer fixes and improvements for testing before a stable release. If you want to test it, on a CLI that supports channels:

```bash
inir channel prerelease
inir update
```

Return to stable with `inir channel stable` and `inir update`. Before reporting a bug, include `inir version` and check whether a verified fix is already available in prerelease. Testing prerelease is optional; stable users are welcome to report reproducible defects. See the [reporting guidelines](.github/CONTRIBUTING.md#reporting-issues).

## How it's built

iNiR is a base and the parts around it, each in its own repository. Nothing compiles on your machine: setup and
`inir update` fetch every part prebuilt and check it by sha256.

| Repository | What it is | Latest |
|---|---|---|
| **iNiR** (this one) | The base: services, config, Settings, the welcome wizard, setup and update, the plugin host | ![](https://img.shields.io/github/v/release/snowarch/iNiR?label=&style=flat-square&color=111111) |
| [inir-hub](https://github.com/snowarch/inir-hub) | Every plugin: the five families, components, themes, widgets, web apps | [inir.space/hub](https://inir.space/hub) |
| [qs-rs](https://github.com/snowarch/qs-rs) | The runtime: Quickshell rewritten in Rust, with its own Qt | ![](https://img.shields.io/github/v/release/snowarch/qs-rs?label=&style=flat-square&color=111111) |
| [inir-accel](https://github.com/snowarch/inir-accel) | What the shell runs in the background, in Rust: colours, thumbnails, sensors, search | ![](https://img.shields.io/github/v/release/snowarch/inir-accel?label=&style=flat-square&color=111111) |
| [inir-cli](https://github.com/snowarch/inir-cli) | The `inir` command: IPC, doctor, update, `inir hub` | ![](https://img.shields.io/github/v/release/snowarch/inir-cli?label=&style=flat-square&color=111111) |
| [iNiR Files](https://github.com/snowarch/inir-files) | File manager with a qs-rs interface, Rust core, search, previews and disk usage | [Releases](https://github.com/snowarch/inir-files/releases) |
| [inir-site](https://github.com/snowarch/inir-site) | [inir.space](https://inir.space): the site, the docs, the hub catalogue | |
| [iNiR-Walls](https://github.com/snowarch/iNiR-Walls), [inir-mascot](https://github.com/snowarch/inir-mascot) | The wallpaper pack and Kira's art, both optional in setup | |

[Architecture](docs/ARCHITECTURE_OVERVIEW.md) has the whole map. To add something, make it a plugin:
[inir-hub's guide](https://github.com/snowarch/inir-hub/blob/main/CONTRIBUTING.md). To change the base:
[CONTRIBUTING](.github/CONTRIBUTING.md).

## Credits

- [end-4](https://github.com/end-4/dots-hyprland): illogical-impulse, the Hyprland dots iNiR started from
- [Quickshell](https://quickshell.outfoxxed.me/) by outfoxxed: the framework, and the API qs-rs keeps
- [Niri](https://github.com/YaLTeR/niri) by YaLTeR: the compositor
- [Umbriel](https://github.com/noctalia-dev/umbriel) by the Noctalia team and [Hyprland](https://hypr.land): the other compositors iNiR runs on
- [Gakuseei](https://github.com/Gakuseei): [Ricelin](https://github.com/Gakuseei/Ricelin), where the pill bar and the washi and flame look come from
- [pctrade/end4-pC](https://github.com/pctrade/end4-pC): a fork with ideas worth taking
- The wallpapers it starts with: [Jovian Tempest](https://commons.wikimedia.org/wiki/File:Jovian_Tempest.tif) by NASA/JPL-Caltech/SwRI/MSSS (public domain), and [Mount Hoverla after sunset](https://commons.wikimedia.org/wiki/File:%D0%93%D0%BE%D1%80%D0%B0_%D0%93%D0%BE%D0%B2%D0%B5%D1%80%D0%BB%D0%B0_%D0%BF%D1%96%D1%81%D0%BB%D1%8F_%D0%B7%D0%B0%D1%85%D0%BE%D0%B4%D1%83_%D1%81%D0%BE%D0%BD%D1%86%D1%8F.jpg) by Khoroshkov ([CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), cropped)
- Everyone who [contributes](https://github.com/snowarch/iNiR/graphs/contributors) and tests on Discord

[GPL-3.0](LICENSE) with the terms in [NOTICE](NOTICE). Copyright (C) 2025-2026 snowarch.
