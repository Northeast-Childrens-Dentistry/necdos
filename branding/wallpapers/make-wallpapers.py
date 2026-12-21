#!/usr/bin/env python3
"""Render the NECD OS wallpapers from the approved brand SVGs.

Sources (branding/wallpapers/src/) are copies of the approved art in the
Official NECD Brand Toolkit in Figma (file YKCWBzQgEF2IBO5SmVTwbv), taken from
necd-site's src/assets/illustrations/ and src/assets/logos/. To update a
wallpaper, replace its SVG there and re-run:

    python3 branding/wallpapers/make-wallpapers.py

Needs: google-chrome (or chromium) for rendering, python3-pillow, numpy, scipy, ffmpeg with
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

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
REPO = HERE.parent.parent
SHARE = REPO / "system_files/usr/share"
WALLS = SHARE / "wallpapers"

CREAM = "#FFFBF3"
INK = "#1B1D1E"
CORAL, BLUE, GREEN, YELLOW, PINK, BROWN = (
    "#F77273", "#A1C8E9", "#CBF19E", "#F6F542", "#FFD5ED", "#A76B49")

DOODLES = SRC / "doodles"  # untouched Figma Doodle exports (3840x2160), not rendered here
DEFAULT = "NECD-Doodle-Cream-Color"   # desktop + first-boot ("Aurora" folder)
# Every desktop wallpaper: art at SAFE_SCALE of the width, centred in the screen above a taskbar
# of TASKBAR x height (54 px at 1366x768), so no logo is cropped or hidden on any screen shape.
SAFE_SCALE, TASKBAR = 0.86, 0.07
ASPECTS = (2160, 2400, 2880, 3072)  # heights at 3840 wide: 16:9, 16:10, 4:3, 5:4
# First-boot landing (plasma-setup) crops to fill and then zooms 1.2x: art must fit the central
# 0.75/1.2 of the width on a 4:3 screen, so it gets a smaller, centered copy.
SETUP_SCALE = 0.6
LOCK = "NECD-Logo-Multicolor"  # lock/login screens (kscreenlockerrc, plasmalogin); gets tall_variants, no margin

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


def safe_area(im, scale):
    """Art scaled into a cream margin, centred."""
    w, h = im.size
    art = im.resize((round(w * scale), round(h * scale)), Image.LANCZOS)
    out = Image.new("RGB", (w, h), CREAM)
    out.paste(art, ((w - art.width) // 2, (h - art.height) // 2))
    return out


def package(name, title):
    d = WALLS / name / "contents/images"
    d.mkdir(parents=True, exist_ok=True)
    meta = WALLS / name / "metadata.json"
    if not meta.exists():
        meta.write_text(json.dumps({"KPlugin": {
            "Authors": [{"Name": "Northeast Children's Dentistry"}],
            "Id": name, "Name": title,
            "License": "Proprietary, all rights reserved"}}, indent=2) + "\n")
    return d


def desktop_package(name, im, title=None):
    """im (3840x2160) inside a margin of its own corner colour, one image per screen shape;
    Plasma picks the closest aspect. 16:9 as PNG at two sizes, the rest as JPEG XL."""
    d = package(name, title or name.replace("NECD-", "NECD ").replace("-", " "))
    for f in d.glob("*"):
        f.unlink()
    w = im.width
    art = im.resize((round(w * SAFE_SCALE), round(im.height * SAFE_SCALE)), Image.LANCZOS)
    bg = im.getpixel((8, 8))
    with tempfile.TemporaryDirectory() as tmp:
        for h in ASPECTS:
            out = Image.new("RGB", (w, h), bg)
            out.paste(art, ((w - art.width) // 2, round((h * (1 - TASKBAR) - art.height) / 2)))
            if h == 2160:
                out.save(d / "3840x2160.png")
                out.resize((1920, 1080), Image.LANCZOS).save(d / "1920x1080.png")
            else:
                png = Path(tmp) / "v.png"
                out.save(png)
                jxl(png, d / f"{w}x{h}.jxl")
    return d


# Doodles are full-bleed (no margin). In the Figma export the NECD bubble sits in the lower-right
# corner, under the taskbar, so doodle_corner() lifts it up and left (stopping just below the
# running kids' feet) and moves the drawings it lands on into the space it leaves, where they may
# run off the screen or under the taskbar. Boxes are in the 3840x2160 export.
DOODLE_LOGO = (3230, 1886, 3804, 2124)
DOODLE_LOGO_SHIFT = (-130, -100)
DOODLE_MOVES = [   # (art box in the export, new top-left)
    ((3077, 1951, 3192, 2111), (3080, 2040)),  # blue toothpaste
    ((3252, 1670, 3384, 1836), (3290, 2040)),  # small tooth
    ((3072, 1741, 3206, 1935), (3500, 2035)),  # planet
    ((3478, 1743, 3612, 1871), (3705, 1900)),  # owl on a branch
]


def _art_in(ink, box):
    """Mask of every drawing that lies wholly inside box, holes filled."""
    lab, _ = ndimage.label(ndimage.binary_dilation(ink, iterations=4))
    sl = ndimage.find_objects(lab)
    x0, y0, x1, y1 = box
    ids = set(np.unique(lab[y0:y1, x0:x1]).tolist()) - {0}
    keep = [i for i in ids if sl[i - 1][1].start >= x0 - 2 and sl[i - 1][0].start >= y0 - 2
            and sl[i - 1][1].stop <= x1 + 2 and sl[i - 1][0].stop <= y1 + 2]
    return ndimage.binary_fill_holes(np.isin(lab, keep))


def doodle_corner(im):
    a = np.array(im.convert("RGB"))
    bg = a[8, 8].copy()
    ink = np.abs(a.astype(int) - bg).sum(2) > 30
    lx, ly = DOODLE_LOGO[0] + DOODLE_LOGO_SHIFT[0], DOODLE_LOGO[1] + DOODLE_LOGO_SHIFT[1]
    sprites = []
    for box, (tx, ty) in [(DOODLE_LOGO, (lx, ly))] + DOODLE_MOVES:
        mk = _art_in(ink, box)
        ys, xs = np.nonzero(mk)
        assert len(xs), f"no art in {box}: has the Figma Doodle layout changed?"
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        sprites.append((a[y0:y1, x0:x1].copy(), mk[y0:y1, x0:x1].copy(),
                        tx + x0 - box[0], ty + y0 - box[1]))
        a[mk] = bg
    H, W = ink.shape
    for px, mk, tx, ty in sprites:
        h, w = mk.shape
        cx0, cy0, cx1, cy1 = max(tx, 0), max(ty, 0), min(tx + w, W), min(ty + h, H)
        sub = (slice(cy0 - ty, cy1 - ty), slice(cx0 - tx, cx1 - tx))
        a[cy0:cy1, cx0:cx1][mk[sub]] = px[sub][mk[sub]]
    return Image.fromarray(a)


# Every Doodle canvas is filled edge to edge with whole drawings: the export goes where it always
# did (logos unchanged), drawings that an edge would slice are taken out, and every gap is filled
# with complete drawings copied from the export at the same size and spacing. Nothing touches or
# crosses an edge, and the two logo boxes keep a clear margin. Boxes are in the 3840x2160 export.
DOODLE_PROTECT = [(37, 41, 500, 362),                       # wordmark box, top left
                  (DOODLE_LOGO[0] + DOODLE_LOGO_SHIFT[0], DOODLE_LOGO[1] + DOODLE_LOGO_SHIFT[1],
                   DOODLE_LOGO[2] + DOODLE_LOGO_SHIFT[0], DOODLE_LOGO[3] + DOODLE_LOGO_SHIFT[1])]
GAP = 42  # free space kept around each new drawing at 3840 wide (the export averages ~30, plus specks)


def _drawings(a, bg):
    ink = np.abs(a.astype(int) - bg).sum(2) > 30
    lab, _ = ndimage.label(ndimage.binary_dilation(ink, iterations=4))
    return ink, lab, ndimage.find_objects(lab)


def _hits(s, boxes):
    return any(s[1].start < x1 and s[1].stop > x0 and s[0].start < y1 and s[0].stop > y0
               for x0, y0, x1, y1 in boxes)


def doodle_sprites(a, bg):
    """Every whole drawing in the export except the logos, as (pixels, mask)."""
    _, lab, sl = _drawings(a, bg)
    out = []
    for i, s in enumerate(sl, 1):
        h, w = s[0].stop - s[0].start, s[1].stop - s[1].start
        if max(h, w) >= 56 and not _hits(s, DOODLE_PROTECT):  # no specks: they read as noise
            out.append((a[s].copy(), ndimage.binary_fill_holes(lab[s] == i)))
    return out


def doodle_canvas(art, W, H, scale=1.0, at=(0, 0), seed=1):
    """art (the 3840x2160 export after doodle_corner) scaled by scale with its top left at `at`,
    on a W x H canvas filled edge to edge with whole drawings."""
    src = np.array(art.convert("RGB"))
    bg = src[8, 8].copy()
    sprites = doodle_sprites(src, bg)
    if scale != 1:
        art = art.resize((round(art.width * scale), round(art.height * scale)), Image.LANCZOS)
        sprites = [(np.array(Image.fromarray(p).resize((max(1, round(p.shape[1] * scale)),
                                                        max(1, round(p.shape[0] * scale))),
                                                       Image.LANCZOS)),
                    np.array(Image.fromarray(m).resize((max(1, round(m.shape[1] * scale)),
                                                        max(1, round(m.shape[0] * scale))))))
                   for p, m in sprites]
    a = np.empty((H, W, 3), np.uint8)
    a[:] = bg
    ax, ay = at
    x0, y0 = max(ax, 0), max(ay, 0)
    x1, y1 = min(ax + art.width, W), min(ay + art.height, H)
    a[y0:y1, x0:x1] = np.array(art.convert("RGB"))[y0 - ay:y1 - ay, x0 - ax:x1 - ax]
    protect = [(ax + bx0 * scale, ay + by0 * scale, ax + bx1 * scale, ay + by1 * scale)
               for bx0, by0, bx1, by1 in DOODLE_PROTECT]
    # Take out drawings sliced by the canvas edge or by the edge of the placed export.
    # Only that space and the space outside the export get new drawings; the export's own
    # layout is kept as it is.
    ink, lab, sl = _drawings(a, bg)
    cut = [x0 + 2, y0 + 2, x1 - 2, y1 - 2]
    free = np.ones((H, W), bool)
    free[y0:y1, x0:x1] = False
    for i, s in enumerate(sl, 1):
        if s[1].start <= max(0, cut[0]) or s[0].start <= max(0, cut[1]) or \
           s[1].stop >= min(W, cut[2]) or s[0].stop >= min(H, cut[3]):
            if not _hits(s, protect):
                a[s][lab[s] == i] = bg
                free[s] = True
    ink = np.abs(a.astype(int) - bg).sum(2) > 30
    gap = max(2, round(GAP * scale))
    occ = (ndimage.distance_transform_edt(~ink) < gap) | ~free
    for px0, py0, px1, py1 in protect:
        occ[max(0, int(py0) - 2 * gap):int(py1) + 2 * gap, max(0, int(px0) - 2 * gap):int(px1) + 2 * gap] = True
    # Place at quarter resolution: put a drawing in the middle of the biggest gap, again and again.
    # ponytail: greedy biggest-gap fill, not an optimal packing; good enough for a scattered pattern.
    q = 4
    Hq, Wq = -(-H // q), -(-W // q)
    oq = np.ones((Hq + 2, Wq + 2), bool)          # one-cell border: drawings stay inside the edges
    pad = np.zeros((Hq * q, Wq * q), bool)
    pad[:H, :W] = occ
    pad[H:, :] = pad[:, W:] = True
    oq[1:-1, 1:-1] = pad.reshape(Hq, q, Wq, q).any((1, 3))
    grow = max(1, gap // q)
    sq = []
    for p, m in sprites:
        mq = np.zeros((-(-m.shape[0] // q) * q, -(-m.shape[1] // q) * q), bool)
        mq[:m.shape[0], :m.shape[1]] = m
        mq = mq.reshape(mq.shape[0] // q, q, mq.shape[1] // q, q).any((1, 3))
        sq.append(mq)
    rng = np.random.default_rng(seed)
    uses = np.zeros(len(sprites))
    radius = np.array([max(mq.shape) / 2 for mq in sq])
    smallest = radius.min()
    R = int(radius.max() * 1.3) + 2   # distances above R never matter, so updates stay local
    dist = np.minimum(ndimage.distance_transform_edt(~oq), R)

    def refresh(y0, x0, y1, x1):
        Y0, X0 = max(0, y0 - 2 * R), max(0, x0 - 2 * R)
        Y1, X1 = min(oq.shape[0], y1 + 2 * R), min(oq.shape[1], x1 + 2 * R)
        d = np.minimum(ndimage.distance_transform_edt(~oq[Y0:Y1, X0:X1]), R)
        iy0, ix0 = max(0, y0 - R), max(0, x0 - R)
        iy1, ix1 = min(oq.shape[0], y1 + R), min(oq.shape[1], x1 + R)
        dist[iy0:iy1, ix0:ix1] = d[iy0 - Y0:iy1 - Y0, ix0 - X0:ix1 - X0]

    while True:
        cy, cx = np.unravel_index(dist.argmax(), dist.shape)
        r = dist[cy, cx]
        if r < smallest:
            break
        cand = np.nonzero(radius <= r * 1.3)[0]
        weight = radius[cand] ** 3 / (1 + uses[cand]) ** 3   # favour big drawings, rotate repeats
        placed = False
        for k in rng.choice(cand, size=min(12, len(cand)), replace=False, p=weight / weight.sum()):
            mq = sq[k]
            ty, tx = cy - mq.shape[0] // 2, cx - mq.shape[1] // 2
            if ty < 1 or tx < 1 or ty + mq.shape[0] > Hq + 1 or tx + mq.shape[1] > Wq + 1:
                continue
            if (oq[ty:ty + mq.shape[0], tx:tx + mq.shape[1]] & mq).any():
                continue
            p, m = sprites[k]
            fy, fx = (ty - 1) * q, (tx - 1) * q
            h, w = min(m.shape[0], H - fy), min(m.shape[1], W - fx)
            a[fy:fy + h, fx:fx + w][m[:h, :w]] = p[:h, :w][m[:h, :w]]
            oq[ty:ty + mq.shape[0], tx:tx + mq.shape[1]] |= ndimage.binary_dilation(
                np.pad(mq, grow), iterations=grow)[grow:-grow, grow:-grow]
            uses[k] += 1
            refresh(ty, tx, ty + mq.shape[0], tx + mq.shape[1])
            placed = True
            break
        if not placed:   # nothing fits here: close this gap and try the next one
            rr = int(max(1, r * 0.5))
            yy, xx = np.ogrid[-rr:rr + 1, -rr:rr + 1]
            y0, x0 = cy - rr, cx - rr
            win = oq[max(0, y0):cy + rr + 1, max(0, x0):cx + rr + 1]
            disk = (yy ** 2 + xx ** 2 <= rr ** 2)[max(0, y0) - y0:, max(0, x0) - x0:][:win.shape[0], :win.shape[1]]
            win |= disk
            refresh(max(0, y0), max(0, x0), cy + rr + 1, cx + rr + 1)
    return Image.fromarray(a)


def full_bleed_package(name, im, title=None):
    """im (3840x2160) as a filled canvas for every screen shape. Taller screens keep the export
    where it was (a third of the extra height above it), so the logos don't move."""
    d = package(name, title or name.replace("NECD-", "NECD ").replace("-", " "))
    for f in d.glob("*"):
        f.unlink()
    w = im.width
    with tempfile.TemporaryDirectory() as tmp:
        for h in ASPECTS:
            out = doodle_canvas(im, w, h, at=(0, (h - im.height) // 3))
            if h == 2160:
                out.save(d / "3840x2160.png")
                out.resize((1920, 1080), Image.LANCZOS).save(d / "1920x1080.png")
            else:
                png = Path(tmp) / "v.png"
                out.save(png)
                jxl(png, d / f"{w}x{h}.jxl")
    return d


def tall_variants(name):
    """16:10, 4:3 and 5:4 copies of a vertical-stripe wallpaper, made by repeating its plain
    top and bottom stripe rows. Plasma picks the image whose aspect matches the screen, so
    the lock/login art is never cropped or letterboxed."""
    d = WALLS / name / "contents/images"
    src = Image.open(d / "3840x2160.png").convert("RGB")
    w, h = src.size
    for H in (2400, 2880, 3072):
        pad = (H - h) // 2
        out = Image.new("RGB", (w, H))
        out.paste(src, (0, pad))
        out.paste(src.crop((0, 0, w, 1)).resize((w, pad)), (0, 0))
        out.paste(src.crop((0, h - 1, w, h)).resize((w, H - h - pad)), (0, pad + h))
        out.save(d / f"{w}x{H}.png")
        out.resize((w // 2, H // 2), Image.LANCZOS).save(d / f"{w // 2}x{H // 2}.png")


def make_default():
    """The Doodles (from DOODLES) as desktop wallpapers, plus from the DEFAULT one:
    - NECD-Desktop/: new users' desktop (plasmoidsetupscripts), same as the DEFAULT Doodle.
    - Aurora/: name hard-coded in Aurora's plasma-setup, first-boot screens only.
    - backgrounds/default*.jxl: the desktop version."""
    for p in sorted(DOODLES.glob("*.png")):
        full_bleed_package(p.stem, doodle_corner(Image.open(p)))
    src = doodle_corner(Image.open(DOODLES / f"{DEFAULT}.png"))
    d = full_bleed_package("NECD-Desktop", src, "NECD Desktop")
    for n in ("default.jxl", "default-dark.jxl"):
        jxl(d / "1920x1080.png", SHARE / "backgrounds" / n)
    with tempfile.TemporaryDirectory() as tmp:
        # Logos stay small and central (they must survive plasma-setup's crop and zoom); the
        # drawings around them run to every edge.
        aw, ah = round(src.width * SETUP_SCALE), round(src.height * SETUP_SCALE)
        big = doodle_canvas(src, 3840, 2160, SETUP_SCALE, ((3840 - aw) // 2, (2160 - ah) // 2))
        d = package("Aurora", "NECD OS")
        bigp = Path(tmp) / "aurora.png"
        big.save(bigp)
        big.resize((1920, 1080), Image.LANCZOS).save(d / "1920x1080.png")
        jxl(bigp, d / "3840x2160.jxl")
        ps = SETUP_SCALE * 1440 / 3840
        pw, ph = round(src.width * ps), round(src.height * ps)
        doodle_canvas(src, 1440, 2960, ps, ((1440 - pw) // 2, (2960 - ph) // 2)).save(
            d / "1440x2960.png")
    tall_variants(LOCK)
    print("default:", DEFAULT)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        jobs = [(n, s, False) for n, s in SCENES.items()]
        jobs += [(n + "-Inverse", s, True) for n, s in SCENES.items() if s.get("inverse")]
        for name, s, inv in jobs:
            big = Path(tmp) / "scene.png"
            render(scene_html(s, inverse=inv), big, tmp)
            im = Image.open(big).convert("RGB")
            assert im.size == (3840, 2160), im.size
            if name == LOCK:
                d = package(name, name.replace("NECD-", "NECD ").replace("-", " "))
                im.save(d / "3840x2160.png")
                im.resize((1920, 1080), Image.LANCZOS).save(d / "1920x1080.png")
            else:
                desktop_package(name, im)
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
