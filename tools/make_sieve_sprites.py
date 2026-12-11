"""Cuts the "Решето" mutant picture (transparent PNG) into puppet parts.

Run:  python3 make_sprites.py <hero.png> <out_dir>
Writes one PNG per part and parts.json (position of every part in the source picture, its pivot and
its draw order). The game (src/main.gd) rebuilds the hero from parts.json and animates the parts.
Regions are polygons in source-picture pixels; a part cut out of the torso is filled with the
jacket colour so the torso has no hole when the arm lifts.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

SRC, OUT = sys.argv[1], Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)

full = Image.open(SRC).convert("RGBA")
W, H = full.size

JACKET_FILL = (118, 52, 82, 255)         # body colour that fills the hole an arm leaves
SC = 0.36                                   # textures are saved at this fraction of the source size
OUTLINE = (24, 8, 20)


def save_scaled(img, path):
    """Transparent pixels take the outline colour first, so the resize leaves no light halo."""
    arr = np.array(img.convert("RGBA"))
    arr[arr[..., 3] == 0, :3] = OUTLINE
    out = Image.fromarray(arr, "RGBA").resize((max(1, round(img.width * SC)), max(1, round(img.height * SC))), Image.LANCZOS)
    out.save(path)


# part: (polygon, pivot, z, fill the hole in the torso)
PARTS = {
    "right_leg": ([(780, 830), (900, 820), (1060, 950), (1070, 1040), (1000, 1110), (1075, 1200), (1045, 1240), (785, 1240), (800, 1150), (900, 1120), (940, 1000)], (800, 830), 0, False),
    "left_leg": ([(470, 860), (640, 780), (720, 820), (600, 900), (575, 1000), (595, 1120), (615, 1240), (265, 1240), (300, 1150), (420, 1110), (480, 1000)], (650, 810), 1, False),
    "torso": ([(540, 600), (700, 590), (830, 640), (860, 780), (880, 835), (700, 860), (600, 790), (510, 700)], (700, 780), 2, False),
    "left_arm": ([(160, 1065), (190, 950), (280, 880), (285, 830), (370, 760), (480, 700), (565, 720), (560, 790), (440, 820), (435, 900), (430, 1045), (300, 1105)], (520, 735), 3, True),
    "head": ([(185, 15), (885, 15), (885, 270), (750, 360), (705, 430), (695, 560), (610, 655), (430, 655), (330, 585), (185, 425)], (650, 610), 4, False),
    "right_arm": ([(735, 440), (855, 465), (905, 570), (1035, 630), (1025, 705), (955, 830), (1065, 960), (1010, 1045), (995, 1115), (880, 1135), (695, 1105), (685, 1010), (780, 930), (800, 870), (880, 740), (850, 665), (780, 600)], (800, 525), 5, True),
}


def mask_of(poly):
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).polygon(poly, fill=255)
    return m


torso_img = full.copy()
meta = {"size": [W, H], "feet_x": 640, "scale": SC, "parts": {}}
hole = Image.new("L", (W, H), 0)
for name, (poly, pivot, z, fill) in PARTS.items():
    if fill:
        hole.paste(255, mask=mask_of(poly))

# cut: later parts sit on top, so each part takes only what is not claimed by a part above it
claimed = Image.new("L", (W, H), 0)
for name, (poly, pivot, z, fill) in sorted(PARTS.items(), key=lambda kv: -kv[1][2]):
    m = mask_of(poly)
    own = Image.fromarray(np.where((np.array(m) > 0) & (np.array(claimed) == 0), 255, 0).astype(np.uint8))
    part = full.copy()
    a = np.minimum(np.array(part)[..., 3], np.array(own))
    part.putalpha(Image.fromarray(a.astype(np.uint8)))
    if name == "torso":
        arr = np.array(part)
        h = np.array(hole) > 0
        # fill only where the torso polygon is and the picture was opaque (arm cut away)
        poly_m = np.array(mask_of(PARTS["torso"][0])) > 0
        arr[h & poly_m & (np.array(full)[..., 3] > 0) & (np.array(claimed) == 0)] = JACKET_FILL
        part = Image.fromarray(arr, "RGBA")
    bbox = part.getchannel("A").getbbox()
    part = part.crop(bbox)
    save_scaled(part, OUT / f"{name}.png")
    meta["parts"][name] = {"x": bbox[0], "y": bbox[1], "pivot": list(pivot), "z": z}
    if name in ("head", "left_leg"):
        claimed = Image.fromarray(np.maximum(np.array(claimed), np.array(own)))
bbox = full.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
meta["bbox"] = list(bbox)
json.dump(meta, open(OUT / "parts.json", "w"), indent=1)

# preview: parts put back together, and a swung version
prev = Image.new("RGBA", (round(W * SC), round(H * SC)), (60, 60, 80, 255))
for name, d in sorted(meta["parts"].items(), key=lambda kv: kv[1]["z"]):
    p = Image.open(OUT / f"{name}.png")
    prev.alpha_composite(p, (round(d["x"] * SC), round(d["y"] * SC)))
prev.convert("RGB").save(OUT / "_preview.png")
print("parts", list(meta["parts"]), "bbox", bbox)


