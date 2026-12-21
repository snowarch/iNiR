# Known limitations

These are the things that do not work, work differently, or will catch you out. Read this before you report a bug. Half your questions are answered here.

## Compositor

iNiR runs on Niri, Umbriel and Hyprland. On Umbriel a few things work differently: window previews are stills, and Niri's own Settings rows are hidden ([Compositors](COMPOSITORS.md#what-differs-from-niri) lists them). On Hyprland, Settings shows Hyprland's own options instead of Niri's ([Compositors](COMPOSITORS.md#hyprland)).

## Hardware

**Brightness.** Laptop screens work through the backlight. External monitors need `ddcutil` and DDC/CI switched on in the monitor's own menu. DDC/CI is slow, so brightness changes on external monitors can lag.

**Power profiles.** Setup and `inir update` install a power profiles daemon and turn it on: `power-profiles-daemon`, or `tuned-ppd` on Fedora. A machine where TLP, tuned, auto-cpufreq or system76-power manages power keeps that one. There Material hides its profile controls, iRiS's control grid and Waffle's action center show the toggle as unavailable, and the saved profile is not restored at start. When nothing manages power, `inir doctor` lists the daemon as missing and installs it.

**Audio.** iNiR needs PipeWire. PulseAudio-only setups do not work. Volume protection can be too strict after suspend. Turn it off in Settings › System › Audio (Waffle: General › Audio › Volume protection; iRiS: Sound & Feedback › Volume › Ear protection).

**Weather and location.** [Open-Meteo](https://open-meteo.com/) provides model estimates and forecasts without a key. If the forecast fails or a city cannot be resolved, iNiR tries [wttr.in](https://wttr.in/). Air quality comes from Open-Meteo. Weather refreshes every 10 minutes by default. Change that in Settings › Services › Weather (Waffle: Waffle Style › Weather; iRiS: Sources › Weather). GPS is off by default. When you turn on "Use GPS location", it needs geoclue. Manual coordinates take priority over a city name, then GPS. Without a manual location or a GPS fix, [ipwho.is](https://ipwho.is/) estimates your location from your public IP. A VPN can put you in another city. City and coordinate lookups use [OpenStreetMap Nominatim](https://www.openstreetmap.org/copyright). Hiding the city only changes what the shell displays.

Forecast times follow the selected location. Current precipitation is the amount over the provider’s reporting interval (typically 15 minutes for Open-Meteo), including snow as water equivalent. Hourly precipitation probability and its daily maximum are percentages, separate from the amount.

## AI

- Online models (Gemini, Mistral, OpenRouter) need an API key. Keys are stored in your keyring through `secret-tool`, so the keyring has to be running and unlocked.
- Ollama models appear only while Ollama is running on this machine.
- Only Gemini models have Google Search built in. Other models get a "switch to search mode" function instead.
- To block online models, set Settings › System › Safety › Policies › AI Policy to Local only.

## Clipboard

Clipboard history needs `cliphist`. It keeps the latest 400 entries. Image entries show thumbnails.

## Screenshots and recording

- OCR needs Tesseract. The installer adds English, Spanish, Russian, Japanese, Chinese (Simplified and Traditional) and their vertical variants. Pick the language in Settings › Tools › Snipping (iRiS: Screenshots & Recording › Read text). Auto follows your system language.
- Recording needs GPU Screen Recorder 5.13.8 or newer and a physical display supported by its capture backend. GPU encoding also depends on the graphics driver; nested/virtual outputs are not direct KMS capture targets. On NixOS, enable `programs.gpu-screen-recorder.enable` if using only Home Manager. Record with sound uses the audio set in Settings › Tools › Recording (Waffle: Interface › Screen Recording; iRiS: Screenshots & Recording › Recording). It defaults to system audio, not your microphone.
- Google Lens search (Super+Shift+A) sends the picture to Google. Do not use it if that matters to you.

## Theming

- Theme presets, such as Catppuccin, replace the colours from your wallpaper.
- Firefox and its forks (LibreWolf, Floorp, Waterfox, Zen) read the new colours when they start.
- Chromium browsers (Chrome, Chromium, ungoogled-chromium, Brave, Helium, Thorium) repaint a few seconds after a wallpaper change. The first time, iNiR asks for your password once, to set up their policy folders.
- Vivaldi, Edge and Opera are not themed.
- Terminal colours are set in Settings › Themes › Advanced › Terminal Colors (Waffle: Themes › Terminal Colors; iRiS: Style › App colours). That covers alacritty, btop, foot, ghostty, kitty, konsole, lazygit, starship, wezterm and yazi. Other terminals need their colours set by hand.

## Overview and windows

- The overview shows live window previews while it is open. Game mode turns them off.
- The wallpaper behind the overview needs Niri's layer rules for `quickshell:iiBackdrop` and `quickshell:wBackdrop`. They ship in the default Niri config. If the wallpaper does not show there, those rules are missing from your config.

## Lock screen

- The lock screen uses your system's PAM setup. Test it before you rely on it.
- Fingerprint unlock requires enrolled prints, `fprintd`, its PAM module and the root-owned `/etc/pam.d/inir-fprintd` service installed by setup or the NixOS module. Password unlock remains available if the fingerprint service fails.
- Unlocking the keyring at login is optional.

## Language

Language follows your system locale. Change it in Settings › System › Language › Interface Language (Waffle: General › Time & Language; iRiS: Home › Language).

## Performance

Low power effects, in Settings › Effects (Waffle: Effects › Motion and power; iRiS: Home › Performance › Low power), turns off visual effects such as blur and animations. Use it on slow hardware or on battery.

## Display server

iNiR runs on Wayland only. There is no X11 mode.

## Reporting a bug

1. Run `inir logs --issues`. It lists every warning and error since the shell started, grouped.
2. Check this page.
3. Note your versions (`niri --version` and `qs --version`).

If it is still broken after that, report it. If you would rather ask someone first, the Discord is faster.
