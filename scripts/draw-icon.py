#!/usr/bin/env python3
"""Draws the app icon, a white mat around a small dark photo, as Collage/AppIcon.icon.

Change the numbers below and run scripts/draw-icon.py. Both builds compile the result.
"""
import json
import shutil
from pathlib import Path

CANVAS = 1024
PHOTO_WIDTH = 460
PHOTO_HEIGHT = 580
BEVEL = 20

left = (CANVAS - PHOTO_WIDTH) / 2
top = (CANVAS - PHOTO_HEIGHT) / 2
right = left + PHOTO_WIDTH
bottom = top + PHOTO_HEIGHT


def svg(content):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">\n{content}\n</svg>\n'


bevel = svg(
    f'<rect x="{left - BEVEL}" y="{top - BEVEL}" width="{PHOTO_WIDTH + 2 * BEVEL}" height="{PHOTO_HEIGHT + 2 * BEVEL}" fill="#c9c9cd"/>')

photo = svg(f'''<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b2433"/><stop offset="1" stop-color="#46566d"/></linearGradient>
</defs>
<rect x="{left}" y="{top}" width="{PHOTO_WIDTH}" height="{PHOTO_HEIGHT}" fill="url(#sky)"/>
<circle cx="{left + PHOTO_WIDTH * 0.68}" cy="{top + PHOTO_HEIGHT * 0.3}" r="38" fill="#f0d9b0"/>
<path d="M{left} {top + PHOTO_HEIGHT * 0.72} L{left + PHOTO_WIDTH * 0.36} {top + PHOTO_HEIGHT * 0.5} L{right} {top + PHOTO_HEIGHT * 0.84} V{bottom} H{left} Z" fill="#141a24"/>''')


def layer(name):
    return {"glass": False, "image-name": f"{name}.svg", "name": name}


icon = {
    "fill": {"solid": "srgb:1.00000,1.00000,1.00000,1.00000"},
    "groups": [{
        "layers": [layer("Photo"), layer("Bevel")],
        "shadow": {"kind": "none", "opacity": 0},
        "specular": False,
        "translucency": {"enabled": False, "value": 0},
    }],
    "supported-platforms": {"squares": ["macOS"]},
}

target = Path(__file__).resolve().parent.parent / "Collage" / "AppIcon.icon"
shutil.rmtree(target, ignore_errors=True)
(target / "Assets").mkdir(parents=True)
(target / "Assets" / "Photo.svg").write_text(photo)
(target / "Assets" / "Bevel.svg").write_text(bevel)
(target / "icon.json").write_text(json.dumps(icon, indent=2) + "\n")
