# Wallpapers

`make-wallpapers.py` renders every NECD OS wallpaper from the approved brand SVGs in `src/`.

`src/` holds copies of the approved art from the Official NECD Brand Toolkit in Figma (file `YKCWBzQgEF2IBO5SmVTwbv`), taken from necd-site's `src/assets/illustrations/` and `src/assets/logos/`. Use only approved art. When Figma changes, copy the new SVG over the one here (same file name) and re-run:

```bash
python3 branding/wallpapers/make-wallpapers.py
```

Needs Chrome or Chromium, `python-pillow` and `ffmpeg` with libjxl (Arch: `sudo pacman -S chromium python-pillow ffmpeg`).

| Wallpaper | Art |
|---|---|
| NECD-Super-Kid | super-kid.svg |
| NECD-Astronaut-Girl | astronaut-girl.svg |
| NECD-Three-Kids-Standing | 3-kids-standing.svg |
| NECD-Doodle-Cream-Color | Figma Doodle export, not rendered by this script; `--default` derives `NECD-Desktop/` (desktop default, logos clear the taskbar) and `Aurora/` (first-boot screens, smaller art that survives plasma-setup's crop and 1.2x zoom) |
| NECD-Kids-on-Toothpaste | 3-kids-on-toothpaste.svg |
| NECD-Girl-Walking-Dog | girl-walking-dog.svg |
| NECD-Reading-Boy | reading-boy-1.svg |
| NECD-Planet | planet.svg |
| NECD-Dentist-Chair | dentist-chair.svg |
| NECD-Logo-Cream | bubble-color.svg |
| NECD-Logo-Multicolor (lock and login) | bubble-color.svg |

Scenes marked `inverse=True` (the six with kids) also get a `NECD-<Name>-Inverse` wallpaper: the card colour fills the screen, the art sits on a cream card, and the wordmark and logo stay in place, each in its own cream box. Logo-Cream and Logo-Multicolor show the name as a one-line pill at lower right.

Every wallpaper also uses `wordmark-black.svg` and/or `bubble-color.svg`; the pill on Logo-Multicolor is set in Macan Regular.
