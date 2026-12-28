# Install

iNiR installs with one script. Arch is the main target. Void Linux (glibc and runit), AerynOS, Fedora 43 or newer, Debian testing and Ubuntu 25.10 or newer have automated dependency paths too. Debian 13 installs with a warning, because it ships Qt 6.8. Debian 12 and older, and Ubuntu 25.04 and older, stop early, because iNiR needs Qt 6.9 or newer. NixOS has [its own page](NIXOS.md). iNiR runs on Niri, on Umbriel, the Noctalia team's compositor, and on Hyprland: [Compositors](COMPOSITORS.md#umbriel) shows how to add Umbriel, during the install or later, and [Hyprland](COMPOSITORS.md#hyprland) how to add Hyprland.

## Arch

Run this in a terminal:

```bash
curl -fsSL https://inir.space/install | bash
```

It downloads iNiR to `~/inir` and opens its setup. To choose the folder, put it before `bash`: `… | INIR_DIR=~/code/inir bash`. What follows `bash -s --` goes to setup, so `… | bash -s -- -y` takes the defaults. By hand, with the whole history (200 MB in place of 30):

```bash
git clone https://github.com/snowarch/inir.git
cd inir
./setup install
```

Before anything changes it asks, in one short list you tick, what goes in: where iNiR runs (Niri, Umbriel, Hyprland or Jay where available), the login screen theme, icons and wallpapers. `./setup install -y` takes the defaults without asking. On Arch, `./setup install -y --compositor=jay` selects stable Jay from the distribution or AUR, and `./setup install -y --compositor=hyprland` selects Hyprland 0.55 or newer from the distribution. On other distributions install the supported compositor first, then use the same option. Hyprland and Jay support are experimental; Niri remains available.

When it finishes, restart the computer. Logging out is not enough, because the session environment and your new groups only load at login. Then pick the compositor you set up at the login screen.

On first login, iNiR opens a five-step welcome after the desktop appears. Choose a language and a desktop family, or turn on **Reduce animations** before continuing. The next steps adapt to that family. **Preview** shows the live desktop. Click anywhere or press Escape to return to setup.

The last page lets you revisit choices or open an app launcher, Settings or the shortcut list. **Skip setup** keeps the choices you made and uses the recommended settings for the remaining steps. Run `inir welcome` to revisit setup. Reopening it and skipping leaves your existing settings in place.

Another shell already installed, such as Noctalia, DankMaterialShell or Caelestia, can stay. iNiR runs on its own runtime and config, so the installer only offers to remove it, and `-y` keeps it. Keep the two in different sessions: if that shell lives on Umbriel, answer **Niri only** when the installer asks where iNiR runs (it is the default then), and Umbriel keeps its shell as it is.

If the login screen is black on a laptop with NVIDIA and integrated graphics, the default X11 greeter may be starting on the GPU with no screens. Open `./setup`, choose Extras, and set up the Wayland login screen with Niri from there.

## Void Linux

Void uses the same command. Run the first install without `-y`. Setup shows a system snapshot and the install plan, then asks before it changes networking or the login screen. A `-y` run takes the default for both: NetworkManager replaces dhcpcd or wpa_supplicant (expect a short network blip) and SDDM becomes the login screen, unless another display manager is already enabled. Graphics drivers come from your base system. Setup checks that the graphics stack works, but it does not install GPU drivers. Void doesn't package Umbriel: pick **Niri and Umbriel** (or run `inir compositor add umbriel` later) and setup builds it and its screen-sharing portal into `/usr/local` in a few minutes, as on AerynOS.

See the [Void Linux guide](VOID.md) for the details.

## AerynOS

AerynOS uses the same command. Setup installs everything AerynOS packages with moss, and puts the few tools it doesn't package yet (cliphist, gum, gowall, hyprpicker, swappy, Blueman, SongRec, Darkly) in `~/.local`, from their pinned upstream releases, because moss replaces the whole of `/usr` on every change. For the same reason the login screen theme lives in `/var/lib/inir/sddm`: a link puts it back in `/usr/share/sddm/themes` after every moss change and at every boot. `sudo moss sync -u` updates the system, `inir update` updates iNiR. AerynOS doesn't package Umbriel either: pick **Niri and Umbriel** in the installer (or run `inir compositor add umbriel` later) and setup builds it and its screen-sharing portal from pinned upstream commits into `/usr/local`, which moss leaves alone, in a few minutes; `inir update` builds it again when iNiR pins a newer commit or a library under it moved.

## Ubuntu 26.04

Ubuntu 26.04 never had a working 2.33 install, so there is nothing to update: start with a fresh install
(`curl -fsSL https://inir.space/install | bash`) instead of `inir update`.

## Other distros by hand

If your distro has no automated path, install the packages yourself, then skip setup's dependency step:

1. Install `niri`, `quickshell`, `syntax-highlighting`, `kirigami`, `kdialog`, `wl-clipboard`, `cliphist`, `grim`, `slurp`, and PipeWire with WirePlumber. The [Packages](PACKAGES.md) page has the full list.
2. From the cloned `inir` folder, run `./setup install --skip-deps`.
3. Restart the computer.

## Did it work?

After the restart you should see the bar at the top. Then try these:

- Super+Tab opens the compositor's overview.
- Super+Space opens iNiR's overview and app launcher.
- Alt+Tab switches windows (Niri's own switcher; on Umbriel, iNiR's).
- Super+V opens clipboard history.
- Super+Shift+S opens the region tools.

If something is wrong, `inir doctor` checks the install and fixes what it can. `inir logs` shows why the shell did not start.
