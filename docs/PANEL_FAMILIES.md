# Panel families

iNiR has five families, which are five looks for the same shell. They share your apps, services and settings, so switching changes how the desktop looks and behaves, not what it can do.

## The families

<!-- preview shot=families -->

- **Material (ii)**: the default. A bar along the top or any side, two sidebars, a dock and the overview. Its look comes from ten global styles, from plain Material to Liquid and ZZZ, chosen in Settings › Themes › Global Style. See [Material](MATERIAL.md).
- **Windows 11 (Waffle)**: a taskbar on the bottom edge, with a Start Menu, an Action Center and a Notification Center, laid out like Windows 11. See [Waffle](WAFFLE.md).
- **iRiS**: one Island on a screen edge that grows into whatever you open. Pieces such as weather, sound and notifications sit on it or float free, and the Dock can go on any edge. See [iRiS](IRIS.md).
- **NiHiL**: a floating glass bar on any edge, left by default, and one dashboard beside it with every page: Apps, Control, Today, Media, Focus, Clipboard and Wallpapers. Smoked glass with a bright edge and one accent for what is on. See [NiHiL](NIHIL.md).
- **ANSi**: the desktop as a terminal. One or two status lines, a tiled board of modules you split and fill yourself, a command line, and everything drawn on one grid of characters in the colours of your terminal. Fourteen looks to start from, and its own wallpaper pickers and window switchers. See [ANSi](ANSI.md).

Each family is a plugin from the [Hub](HUB.md). A fresh install brings them all, and `inir update` keeps them current.
The welcome wizard lets you choose a family and configure its layout.

## Switch family

- Press **Super+Shift+W** to move to the next family. It goes Material, Waffle, iRiS, NiHiL, ANSi, and round again.
- Or open Settings, in any family. The first page has **Families**: every one you have, with its picture.
  - Press a picture to wear that family.
  - The number is its turn on the shortcut. Press it to take the family out, press it again to put it back at the end.
  - ANSi writes them on one line, because of course it does. In iRiS the numbers have a row of their own, **Switch shortcut goes through**.
- The switch animates by default. To turn that off, use Settings › Modules › Panel Style › Animated switch (Material), Waffle Settings › Personalization › Waffle Style › Family Transition (Waffle), iRiS Settings › Home › Families › Animated switch, NiHiL Settings › System › Desktop › Animate the switch, or ANSi Settings › System › Desktop › Animate the switch.

Material is the default for a reason, but nobody is keeping score.

Each family opens Settings a little differently. See [Settings](CONFIG_SYSTEM.md).
