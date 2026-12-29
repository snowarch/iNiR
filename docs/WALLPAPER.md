# Wallpaper

Pick a wallpaper, rotate them, give each monitor its own, and tune videos and the backdrop. Colours that follow the wallpaper are on [Colours and themes](THEMING_PRESETS.md).

## Change the wallpaper

- Press **Ctrl+Alt+T** to open the wallpaper picker. It works on the monitor you are focused on.
- In **Settings › Home › Wallpaper**, **Selector** opens the full picker and **Choose file** picks any image on your system.
- The Wallhaven browser in the left sidebar (Material) searches wallhaven.cc. NSFW results need a Wallhaven API key.
- iRiS: **iRiS Settings › Wallpaper › Library** sets the **Wallpapers folder**. Waffle: **Waffle Settings › Background › Wallpaper**.
- ANSi has four pickers of its own, over the whole screen or in a pane: **ANSi Settings › Wallpaper and themes › Wallpaper picker**, or **Ctrl+S** inside one. **ANSi Settings › Wallpaper and themes › Wallpaper** sets the folder. See [ANSi](ANSI.md#wallpapers).

## Wallpapers from the web

Each family's picker also searches online catalogs. Pictures come from Wallhaven, Wikimedia Commons, Konachan, yande.re, Safebooru and Danbooru. Live wallpapers (video loops) come from MotionBGs, MoeWalls, LiveWallpapers4Free, DesktopHut, Sakugabooru and Commons Video. A chosen wallpaper downloads to your booru downloads folder and applies like any file there. Pictures rated adult are left out. MoeWalls has no ratings, so some of its anime loops show fan service.

- Pickers list only the sources you choose (config key `wallhaven.sources`, Wallhaven and MotionBGs by default). Choose them in Material **Settings › Wallpaper › Source › Online sources**, Waffle **Settings › Personalization › Background › Wallpapers from the web** or NiHiL and ANSi **Settings › Wallpaper and themes › From the web**. iRiS keeps its own list.
- Material and Waffle grid picker: pick a source under **Online** or **Live** in the left column, then type to search.
- iRiS gallery: choose which sources show in **iRiS Settings › Desktop › Wallpaper gallery › Online sources**. Wallhaven and Live are on by default.
- NiHiL: open the web beside the wallpapers page, pick **Pictures** or **Live**, then the catalog. **Tab** and **Shift+Tab** move between catalogs.
- ANSi: **Web** or **Ctrl+W** in any of its pickers. **Ctrl+Left** and **Ctrl+Right** move between catalogs, **Tab** between ideas, and **Ctrl+O** changes the order.
- **Online wallpapers** (the globe-search button in every family's picker, or `inir wallpaperSelector online -`) opens a wider gallery with every source, pictures in their own shape and a full-screen preview, drawn by each family in its own design. ANSi opens its own.
- From a keybind or a script: `inir wallpaperSelector browse moewalls "rain"` opens the picker on a source with a search. Sources are `wallhaven`, `commons`, `konachan`, `yandere`, `live` (MotionBGs), `moewalls`, `lw4f`, `safebooru`, `danbooru`, `desktophut`, `sakuga` and `commonsvideo`.
- The **Wallhaven** switch in Material **Settings › Sidebars** (config key `wallhaven.enable`) turns the online sources off in every picker.

During setup, pick a picture from the wallpaper strip to preview it on the desktop. In iRiS, **More wallpapers** opens the full picker inside Welcome. Choose a wallpaper to return to the theme previews, or press **Esc** to go back without changing it.

## Rotate wallpapers

Settings › Wallpaper › Source › Shuffle wallpapers:

- **Shuffle wallpapers automatically** is off by default. **Change every** sets the interval, 30 minutes by default.
- **Shuffle folder (optional)** picks another folder. Leave it empty to shuffle the current one.
- **Regenerate theme colors on shuffle** is on by default. Turn it off to change the picture and keep the colours.

**Wallpapers folder** on the same tab sets where the picker looks. It defaults to `~/Pictures/Wallpapers`.

In iRiS: **iRiS Settings › Wallpaper › Wallpaper shuffle** (**Shuffle wallpapers**, **Every**, **From the folder** and **Colours follow**). NiHiL and ANSi hold the same four in **Settings › Wallpaper and themes › Shuffle**.

## Monitors and scaling

- **Settings › Wallpaper › Screens › Multi-monitor**: turn on **Per-monitor wallpapers**, pick a monitor, then use **Change wallpaper**, **Random**, **Reset to global** or **Apply to all**.
- **Wallpaper scaling** (same tab): **Fill** crops the picture to the screen, **Fit** shows the whole picture with bars, and **Span** lays one picture across every screen. Stretch, Tile and Center are there too.
- **Hide main wallpaper in fullscreen** (Screens › Fullscreen behavior) is on by default. The overview backdrop stays.
- iNiR warns you when a picture is smaller than your monitor. **Hide wallpaper upscale notification** (Settings › Wallpaper › Notifications) turns that off.
- Waffle: **Per-monitor wallpapers** and **Scaling** in **Waffle Settings › Background › Wallpaper**. iRiS: **A wallpaper per screen** and **Small wallpaper notice** in **iRiS Settings › Wallpaper › Library**, **Scaling** in **iRiS Settings › Wallpaper › Scaling**.

## Transitions and renderer

- **Settings › Wallpaper › Motion › Wallpaper transitions**: pick a **Transition style** such as Fade, Wipe, Grow, Dissolve or Glitch. **Random** picks one at random. Waffle: **Waffle Settings › Background › Wallpaper transitions**. iRiS: **iRiS Settings › Wallpaper › Transition**. NiHiL and ANSi: **Settings › Wallpaper and themes › Change**.
- **Photo Cutout**, **Crop Relay**, **Soft Warp**, **Film Gate**, **Silk Fold**, **Glass Tide** and **Orbit Print** are available in all shell families. Shader transitions support images and videos, including mixed image/video changes on the main desktop. Animated GIF/APNG, web wallpapers and special renderer/blur paths retain their normal handoff. Same-video loops are unaffected.
- **Duration: Automatic** chooses timing for the selected effect: 1.8–3.4 seconds for the seven editorial effects and a separate duration for each of the other styles. Automatic and manual timing are kept when previewing cinematic effects. Set a manual duration if you prefer. The former 800 ms default migrates to Automatic; other existing durations are preserved.
- **Wallpaper Glyph** owns the entrance while enabled; ordinary wallpaper shaders and their additional textures are bypassed. Its Folio and Aperture intros run in the final glyph composite without rebuilding static glyph cells. The reveal waits for the requested image, decoded video or current poster.
- **Settings › Wallpaper › Source › Wallpaper renderer**: **Standard** is the default. **Interactive web** shows a local HTML file or a web page as the wallpaper. It runs on your system's Qt even when the shell runs on qs-rs, so it needs your distribution's Qt 6 WebEngine and LayerShellQt packages; `inir webengine` only covers the Web Apps tab. In iRiS: **Renderer** and **Takes clicks and keys** in **iRiS Settings › Wallpaper › Library**.

## Videos and GIFs

Videos can be mp4, webm, mkv, avi or mov. Pictures can be jpg, png, webp, avif, bmp, gif, tif or svg.

- **Play videos and GIFs as wallpaper** (Screens › Wallpaper scaling) is on by default. Off shows a still frame instead.
- **Freeze videos and GIFs while on battery power** is on by default.
- Waffle: **Waffle Settings › Background › Wallpaper Effects**. iRiS: **Animate on the desktop** in **iRiS Settings › Desktop › Live wallpapers**.
- **Effects › Wallpaper effects**: **Enable wallpaper blur** is on by default. **Blur radius** (22) and **Thumbnail blur strength (%)** tune it, the second for videos.

## Backdrop

The backdrop is a separate, blurred layer that shows while the overview is open. Settings › Wallpaper › Effects › Backdrop (overview):

- **Enable backdrop layer for overview** is on by default. **Use main wallpaper** is on too. Turn it off to **Pick backdrop wallpaper**.
- **Backdrop blur radius** (40) and **Backdrop dim (%)** (0) tune the look.
- **Hide main wallpaper (show only backdrop)** is off by default.
- **Aurora glass effect** gives glass panels colours from the wallpaper, like the sidebars.

Waffle keeps them under **Waffle Settings › Background › Backdrop (Overview)**, iRiS under **iRiS Settings › Wallpaper › Overview backdrop**, ANSi under **ANSi Settings › Wallpaper and themes › Overview backdrop**.
