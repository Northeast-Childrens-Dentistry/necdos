#!/usr/bin/env python3
"""Render the NECD OS wallpapers from the approved brand SVGs.

Sources (branding/wallpapers/src/) are copies of the approved art in the
Official NECD Brand Toolkit in Figma (file YKCWBzQgEF2IBO5SmVTwbv), taken from
necd-site's src/assets/illustrations/ and src/assets/logos/. To update a
wallpaper, replace its SVG there and re-run:

    python3 branding/wallpapers/make-wallpapers.py

Needs: google-chrome (or chromium) for rendering, python3-pillow, ffmpeg with
libjxl for the .jxl defaults. Layout is in a 1920x1080 coordinate space and
rendered at 2x, so each wallpaper gets 3840x2160.png and 1920x1080.png.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
REPO = HERE.parent.parent
SHARE = REPO / "system_files/usr/share"
WALLS = SHARE / "wallpapers"

CREAM = "#FFFBF3"
INK = "#1B1D1E"
CORAL, BLUE, GREEN, YELLOW, PINK, BROWN = (
    "#F77273", "#A1C8E9", "#CBF19E", "#F6F542", "#FFD5ED", "#A76B49")

DEFAULT = "NECD-Doodle-Cream-Color"   # desktop + first-boot ("Aurora" folder); Doodles come from the Figma export, not rendered here
SAFE_SCALE, SAFE_TOP = 0.86, 0.037  # default art size and top margin, fractions of the image
# Lock/login screens point at NECD-Logo-Multicolor in kscreenlockerrc / plasmalogin.

WORDMARK = (98, 86, 213)        # x, y, width  (top-left stacked wordmark)
LOGO = (96, 886, 340)           # x, y, width  (bottom-left bubble logo)

# name: card (x0, y0, x1, y1) or None, card colour, art SVG, art box,
#       wordmark/logo overrides
SCENES = {
    "NECD-Super-Kid": dict(inverse=True, card=(1040, 90, 1816, 991), fill=CORAL,
                           art="super-kid.svg", box=(1119, 284, 1740, 884)),
    "NECD-Astronaut-Girl": dict(inverse=True, card=(105, 90, 901, 991), fill=BLUE,
                                art="astronaut-girl.svg", box=(206, 205, 789, 901),
                                wordmark=(1052, 115, 213), logo=(1360, 875, 340)),
    "NECD-Three-Kids-Standing": dict(inverse=True, card=(875, 205, 1816, 876), fill=YELLOW,
                                     art="3-kids-standing.svg", box=(1124, 354, 1564, 723)),
    "NECD-Kids-on-Toothpaste": dict(inverse=True, card=None, art="3-kids-on-toothpaste.svg",
                                    box=(961, 266, 1758, 813),
                                    inverse_card=(900, 205, 1816, 876), fill=BLUE),
    "NECD-Girl-Walking-Dog": dict(inverse=True, card=(760, 180, 1816, 901), fill=PINK,
                                  art="girl-walking-dog.svg", box=(935, 345, 1584, 862)),
    "NECD-Reading-Boy": dict(inverse=True, card=(1000, 90, 1816, 991), fill=GREEN,
                             art="reading-boy-1.svg", box=(1115, 240, 1673, 889)),
    "NECD-Planet": dict(card=(865, 180, 1816, 901), fill=BROWN,
                        art="planet.svg", box=(1015, 335, 1664, 738)),
    "NECD-Dentist-Chair": dict(card=(1000, 150, 1816, 931), fill=BLUE,
                               art="dentist-chair.svg", box=(1194, 309, 1627, 768)),
    "NECD-Logo-Cream": dict(card=(245, 250, 1676, 831), fill="#FFFFFF",
                            art="bubble-color.svg", box=(597, 446, 1331, 642), logo=None, pill=True),
    "NECD-Logo-Multicolor": dict(special="multicolor"),
}

CSS = f"""
@font-face {{ font-family: Macan; src: url('{(SRC / "macan-regular.woff2").as_uri()}'); }}
html, body {{ margin: 0; width: 1920px; height: 1080px; overflow: hidden; background: {CREAM}; }}
.abs {{ position: absolute; }}
.card {{ box-sizing: border-box; border: 4px solid {INK}; border-radius: 30px; }}
.fit {{ object-fit: contain; }}
"""


def img(src, x0, y0, x1, y1, cls="fit"):
    return (f'<img class="abs {cls}" src="{(SRC / src).as_uri()}" '
            f'style="left:{x0}px;top:{y0}px;width:{x1 - x0}px;height:{y1 - y0}px">')


PILL = (1010, 915, 1826, 1006)   # lower-right one-line wordmark pill


def pill():
    x0, y0, x1, y1 = PILL
    return (f'<div class="abs card" style="left:{x0}px;top:{y0}px;width:{x1 - x0}px;'
            f'height:{y1 - y0}px;border-radius:46px;background:{CREAM};display:flex;'
            f'align-items:center;justify-content:center;font:400 40px Macan;'
            f'color:{INK}">Northeast Children\u2019s Dentistry</div>')


def boxed(src, x, y, w, h, pad=28):
    """Cream rounded box around an image placed at (x, y, w, h)."""
    return (f'<div class="abs card" style="left:{x - pad}px;top:{y - pad}px;'
            f'width:{w + 2 * pad}px;height:{h + 2 * pad}px;border-radius:24px;'
            f'background:{CREAM}"></div>'
            f'<img class="abs" src="{(SRC / src).as_uri()}" '
            f'style="left:{x}px;top:{y}px;width:{w}px;height:{h}px">')


def inverse_html(s):
    """Inverse: page in the card colour, cream card for the art. The wordmark
    and logo keep their positions from the regular version, each in its own
    cream box."""
    x0, y0, x1, y1 = s.get("inverse_card", s["card"])
    wx, wy, ww = s.get("wordmark", WORDMARK)
    lx, ly, lw = s.get("logo", LOGO)
    return [f'<div class="abs" style="left:0;top:0;width:1920px;height:1080px;background:{s["fill"]}"></div>',
            f'<div class="abs card" style="left:{x0}px;top:{y0}px;width:{x1 - x0}px;'
            f'height:{y1 - y0}px;background:{CREAM}"></div>',
            img(s["art"], *s["box"]),
            boxed("wordmark-black.svg", wx, wy, ww, round(ww * 155.6 / 220.512)),
            boxed("bubble-color.svg", lx, ly, lw, round(lw * 41 / 149))]


def scene_html(s, inverse=False):
    parts = []
    if inverse:
        parts = inverse_html(s)
        return f"<!doctype html><html><head><style>{CSS}</style></head><body>{''.join(parts)}</body></html>"
    if s.get("special") == "multicolor":
        for i, c in enumerate([CORAL, BLUE, GREEN, YELLOW, PINK, BROWN]):
            parts.append(f'<div class="abs" style="left:{i*320}px;top:0;width:320px;'
                         f'height:1080px;background:{c}"></div>')
        parts.append(f'<div class="abs card" style="left:335px;top:240px;width:1251px;'
                     f'height:546px;background:{CREAM}"></div>')
        parts.append(img("bubble-color.svg", 618, 422, 1312, 610))
        parts.append(f'<div class="abs card" style="left:1010px;top:915px;width:816px;'
                     f'height:91px;border-radius:46px;background:{CREAM};display:flex;'
                     f'align-items:center;justify-content:center;font:400 40px Macan;'
                     f'color:{INK}">Northeast Children’s Dentistry</div>')
    else:
        if s["card"]:
            x0, y0, x1, y1 = s["card"]
            parts.append(f'<div class="abs card" style="left:{x0}px;top:{y0}px;'
                         f'width:{x1 - x0}px;height:{y1 - y0}px;background:{s["fill"]}"></div>')
        parts.append(img(s["art"], *s["box"]))
        if s.get("pill"):
            parts.append(pill())
        else:
            wx, wy, ww = s.get("wordmark", WORDMARK)
            parts.append(f'<img class="abs" src="{(SRC / "wordmark-black.svg").as_uri()}" '
                         f'style="left:{wx}px;top:{wy}px;width:{ww}px">')
        logo = s.get("logo", LOGO)
        if logo:
            lx, ly, lw = logo
            parts.append(f'<img class="abs" src="{(SRC / "bubble-color.svg").as_uri()}" '
                         f'style="left:{lx}px;top:{ly}px;width:{lw}px">')
    return f"<!doctype html><html><head><style>{CSS}</style></head><body>{''.join(parts)}</body></html>"


def chrome():
    for c in ("google-chrome", "chromium", "chromium-browser"):
        if shutil.which(c):
            return c
    sys.exit("needs google-chrome or chromium")


def render(html, out_png, tmp):
    page = Path(tmp) / "page.html"
    page.write_text(html)
    subprocess.run([chrome(), "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    "--allow-file-access-from-files", "--force-device-scale-factor=2",
                    "--window-size=1920,1080", "--virtual-time-budget=3000",
                    f"--screenshot={out_png}", page.as_uri()],
                   check=True, capture_output=True)


def jxl(png, out):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(png), "-c:v", "libjxl",
                    "-distance", "1", str(out)], check=True)


def safe_area(im):
    """Default art scaled into a cream margin: logos clear the bottom taskbar (~54 px) at
    1366x768 and the sides when a first-boot screen crops to 16:10. Desktop uses fit mode."""
    w, h = im.size
    art = im.resize((round(w * SAFE_SCALE), round(h * SAFE_SCALE)), Image.LANCZOS)
    out = Image.new("RGB", (w, h), CREAM)
    out.paste(art, ((w - art.width) // 2, round(h * SAFE_TOP)))
    return out


def make_default():
    """Aurora folder (name hard-coded upstream, desktop + first-boot default) + backgrounds,
    from DEFAULT with safe_area applied. The DEFAULT folder itself stays the plain export."""
    src = WALLS / DEFAULT / "contents/images"
    aur = WALLS / "Aurora/contents/images"
    aur.mkdir(parents=True, exist_ok=True)
    big = safe_area(Image.open(src / "3840x2160.png").convert("RGB"))
    small = big.resize((1920, 1080), Image.LANCZOS)
    with tempfile.TemporaryDirectory() as tmp:
        bigp, smallp = Path(tmp) / "big.png", aur / "1920x1080.png"
        big.save(bigp)
        small.save(smallp)
        jxl(bigp, aur / "3840x2160.jxl")
        for n in ("default.jxl", "default-dark.jxl"):
            jxl(smallp, SHARE / "backgrounds" / n)
    portrait = Image.new("RGB", (1440, 2960), CREAM)
    portrait.paste(big.resize((1440, 810), Image.LANCZOS), (0, (2960 - 810) // 2))
    portrait.save(aur / "1440x2960.png")
    print("default:", DEFAULT)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        jobs = [(n, s, False) for n, s in SCENES.items()]
        jobs += [(n + "-Inverse", s, True) for n, s in SCENES.items() if s.get("inverse")]
        for name, s, inv in jobs:
            d = WALLS / name / "contents/images"
            d.mkdir(parents=True, exist_ok=True)
            meta = WALLS / name / "metadata.json"
            if not meta.exists():
                pretty = name.replace("NECD-", "NECD ").replace("-", " ")
                meta.write_text(json.dumps({"KPlugin": {
                    "Authors": [{"Name": "Northeast Children's Dentistry"}],
                    "Id": name, "Name": pretty,
                    "License": "Proprietary, all rights reserved"}}, indent=2) + "\n")
            big = d / "3840x2160.png"
            render(scene_html(s, inverse=inv), big, tmp)
            im = Image.open(big).convert("RGB")
            assert im.size == (3840, 2160), im.size
            im.save(big)
            im.resize((1920, 1080), Image.LANCZOS).save(d / "1920x1080.png")
            print("rendered", name)

        make_default()

        # Contact sheet for review
        names = [n for n, _, _ in jobs]
        thumbs = [Image.open(WALLS / n / "contents/images/1920x1080.png").resize((480, 270))
                  for n in names]
        rows = (len(names) + 1) // 2
        sheet = Image.new("RGB", (2 * 480 + 60, rows * 290 + 20), CREAM)
        for i, t in enumerate(thumbs):
            sheet.paste(t, (20 + (i % 2) * 500, 20 + (i // 2) * 290))
        out = REPO / "docs/branding/wallpaper-contact-sheet.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(out)
        print("contact sheet:", out.relative_to(REPO))


if __name__ == "__main__":
    import sys
    make_default() if sys.argv[1:] == ["--default"] else main()
