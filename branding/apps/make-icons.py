#!/usr/bin/env python3
"""Generate hicolor icons for CareStack. Run from anywhere: python3 branding/apps/make-icons.py
Needs Pillow, potrace, rsvg-convert."""
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ICONS = HERE.parents[1] / "system_files/usr/share/icons/hicolor"
SIZES = [16, 22, 24, 32, 48, 64, 128, 256, 512]
RADIUS = 0.146         # corner radius / edge, measured from the reference (9.3px of 64) and the source (175 of 1200)

def save(img, size, name):
    d = ICONS / f"{size}x{size}/apps"; d.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(d / f"{name}.png", optimize=True)

# CareStack: source has a 1px transparent top row; crop to the 1200px art, then re-cut
# the corners with our own 8x supersampled mask so the radius is exact at 1200px.
cs = Image.open(HERE / "carestack-source.png").convert("RGBA").crop((0, 1, 1200, 1201))
S = 1200 * 4
m = Image.new("L", (S, S), 0)
ImageDraw.Draw(m).rounded_rectangle((0, 0, S - 1, S - 1), RADIUS * S, fill=255)
cs.putalpha(m.resize((1200, 1200), Image.LANCZOS))
for s in SIZES:
    save(cs, s, "necd-carestack")
