# Application icons

- `carestack-source.png`: CareStack green "C" icon, 1201x1201 RGBA, from `Documents/Carestack/carestack-icon.png`. Highest resolution available; already rounded.

`make-icons.py` (Pillow, potrace, rsvg-convert) writes `necd-carestack` into `system_files/usr/share/icons/hicolor/` at 16, 22, 24, 32, 48, 64, 128, 256, 512 px.

- CareStack: crop to the 1200px art, apply a 0.146 corner-radius mask (measured from the reference and the source), Lanczos downsample. No SVG (rounded square plus a "C" is not worth tracing).
