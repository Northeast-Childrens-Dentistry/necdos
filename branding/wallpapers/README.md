# Wallpapers

`make-wallpapers.py` renders every NECD OS wallpaper from the approved brand SVGs in `src/`.

`src/` holds copies of the approved art from the Official NECD Brand Toolkit in Figma (file `YKCWBzQgEF2IBO5SmVTwbv`), taken from necd-site's `src/assets/illustrations/` and `src/assets/logos/`. Use only approved art. When Figma changes, copy the new SVG over the one here (same file name) and re-run:

```bash
python3 branding/wallpapers/make-wallpapers.py
```

Needs Chrome or Chromium, `python-pillow`, `python-numpy`, `python-scipy` and `ffmpeg` with libjxl (Arch: `sudo pacman -S chromium python-pillow python-numpy python-scipy ffmpeg`).

| Wallpaper | Art |
|---|---|
| NECD-Super-Kid | super-kid.svg |
| NECD-Astronaut-Girl | astronaut-girl.svg |
| NECD-Three-Kids-Standing | 3-kids-standing.svg |
| NECD-Doodle-* (8 colours) | Figma Doodle exports in `src/doodles/`, not rendered; Cream-Color also becomes `NECD-Desktop/` (desktop default) and `Aurora/` (first-boot screens: the logos are smaller and central so they survive plasma-setup's crop and 1.2x zoom; drawings fill the rest) |
| NECD-Kids-on-Toothpaste | 3-kids-on-toothpaste.svg |
| NECD-Girl-Walking-Dog | girl-walking-dog.svg |
| NECD-Reading-Boy | reading-boy-1.svg |
| NECD-Planet | planet.svg |
| NECD-Dentist-Chair | dentist-chair.svg |
| NECD-Logo-Cream | bubble-color.svg |
| NECD-Logo-Multicolor (lock and login) | bubble-color.svg |

Scenes marked `inverse=True` (the six with kids) also get a `NECD-<Name>-Inverse` wallpaper: the card colour fills the screen, the art sits on a cream card, and the wordmark and logo stay in place, each in its own cream box. Logo-Cream and Logo-Multicolor show the name as a one-line pill at lower right.

The Doodles (and NECD-Desktop and Aurora) are full-bleed on every screen shape, with no plain border and no drawing cut off by an edge: the script lifts the NECD bubble up and left out of the taskbar (`doodle_corner()`), keeps the export and both logo boxes where they are, removes any drawing an edge would slice, and fills the rest of the canvas (the extra height on 16:10, 4:3 and 5:4, and the frame around Aurora's smaller first-boot copy) with whole drawings copied from the same export at the same size (`doodle_canvas()`). The layout is seeded, so re-running gives the same images. Every other desktop wallpaper is the art at 86% inside a margin of its own background colour, with one image per screen shape (16:9, 16:10, 4:3, 5:4), so no screen crops a logo and none sits under the taskbar. `--default` rebuilds only the Doodles, NECD-Desktop and Aurora. Logo-Multicolor stays full-bleed (lock and login screens have no taskbar).

Every wallpaper also uses `wordmark-black.svg` and/or `bubble-color.svg`; the pill on Logo-Multicolor is set in Macan Regular.
