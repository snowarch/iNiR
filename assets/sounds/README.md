# Sound packs

Each of the seven packs contains all 23 shell events. The source and SHA-256 for every asset, including the original author notices for KDE sounds, are listed in `sources.json`. Assets are adapted (silence trimmed, length capped, short fades applied, gain matched and converted to stereo 48 kHz Ogg Vorbis).

| Pack | Sources | Automatic family |
|---|---|---|
| Aurora | Android Open Source Project (Apache-2.0) | Material |
| Crystal | Oculus Audio Pack 01 (CC BY 4.0), Kenney (CC0), Android | |
| Lounge | KDE Ocean, Guilherme Marçal Silva (CC BY-SA 4.0) | Waffle |
| Tactile | Kenney (CC0), Oculus Audio Pack 01 (CC BY 4.0) | NiHiL |
| Orbit (default) | Oculus, Kenney, Android | iRiS |
| Arcade | Kenney Interface Sounds (CC0) | ANSi |
| Material | Material Design Sound Resources (CC BY 4.0), Chromium OS (BSD-3-Clause) | |

"Oculus Audio Pack 01" by Oculus VR, LLC (https://developers.meta.com/vr/downloads/package/oculus-audio-pack-1/), licensed under CC BY 4.0. Files renamed to the UCS naming convention; OGG previews transcoded from the original WAVs. Further edits by iNiR as described above.
KDE Ocean adaptations remain CC BY-SA 4.0. Copyright notices are recorded per source in sources.json. Android assets retain Apache-2.0 and the Android NOTICE. Kenney Interface Sounds are CC0. Material Design Sound Resources are by Google LLC (https://m2.material.io/design/sound/sound-resources.html, CC BY 4.0; `sources.json` links the Wayback Machine capture of the original `material_product_sounds.zip`). Chromium OS system sounds retain BSD-3-Clause (https://chromium.googlesource.com/chromium/src/+/main/chromeos/ash/resources/public/sounds/). See `licenses/`.

To rebuild, download the source files specified in sources.json into a scratch directory (aosp/, meta/, kenney/Audio/, ocean/ocean/stereo/, material/, chromeos/; preserve the original filenames), then run `python3 assets/sounds/generate.py /path/to/scratch`. For `material/`, extract `material_product_sounds/ogg/` into `material/` (preserving category subfolders or flattened) or extract `material_product_sounds.zip` directly into the scratch directory. For `chromeos/`, preserve `accessibility/`, `power/`, `startup.wav`, and `focus_mode_ending_moment.flac` under `chromeos/`. NumPy and FFmpeg with libvorbis are needed only for rebuilding. The script verifies source checksums and renders the whole set before replacing shipped assets.
