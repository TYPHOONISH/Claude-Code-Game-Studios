"""Cuts the hero picture into puppet parts for the 2D look.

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

im = Image.open(SRC).convert("RGB")
W, H = im.size

# background: white connected to the border becomes transparent
tmp = im.copy()
ImageDraw.floodfill(tmp, (0, 0), (255, 0, 255), thresh=60)
bg = (np.array(tmp)[..., 0] == 255) & (np.array(tmp)[..., 1] == 0) & (np.array(tmp)[..., 2] == 255)
alpha = np.where(bg, 0, 255).astype(np.uint8)
rgba = np.dstack([np.array(im), alpha])
full = Image.fromarray(rgba, "RGBA")

JACKET_FILL = (38, 33, 42, 255)
SC = 0.36                                   # textures are saved at this fraction of the source size
OUTLINE = (18, 12, 22)


def save_scaled(img, path):
    """Transparent pixels take the outline colour first, so the resize leaves no light halo."""
    arr = np.array(img.convert("RGBA"))
    arr[arr[..., 3] == 0, :3] = OUTLINE
    out = Image.fromarray(arr, "RGBA").resize((max(1, round(img.width * SC)), max(1, round(img.height * SC))), Image.LANCZOS)
    out.save(path)


# part: (polygon, pivot, z, fill the hole in the torso)
PARTS = {
    "front_arm": ([(745, 745), (800, 735), (845, 800), (835, 880), (830, 960), (760, 985), (735, 900), (725, 800)], (775, 750), 6, True),
    "far_leg": ([(600, 905), (830, 905), (840, 1130), (850, 1215), (580, 1215), (600, 1100)], (715, 925), 1, False),
    "near_leg": ([(320, 905), (610, 905), (600, 1100), (590, 1215), (330, 1215), (350, 1100)], (470, 925), 2, False),
    "torso": ([(280, 560), (800, 560), (830, 905), (320, 905)], (560, 900), 3, False),
    "head": ([(180, 0), (960, 0), (960, 600), (700, 640), (560, 640), (480, 600), (180, 560)], (590, 600), 4, False),
    "rear_arm": ([(300, 690), (440, 650), (510, 700), (520, 800), (490, 900), (480, 990), (320, 990), (320, 880), (310, 780)], (430, 690), 5, True),
}


def mask_of(poly):
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).polygon(poly, fill=255)
    return m


torso_img = full.copy()
meta = {"size": [W, H], "feet_x": 570, "scale": SC, "parts": {}}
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
    if name in ("head", "near_leg"):
        claimed = Image.fromarray(np.maximum(np.array(claimed), np.array(own)))
bbox = full.getchannel("A").getbbox()
meta["bbox"] = list(bbox)
json.dump(meta, open(OUT / "parts.json", "w"), indent=1)

# preview: parts put back together, and a swung version
prev = Image.new("RGBA", (round(W * SC), round(H * SC)), (60, 60, 80, 255))
for name, d in sorted(meta["parts"].items(), key=lambda kv: kv[1]["z"]):
    p = Image.open(OUT / f"{name}.png")
    prev.alpha_composite(p, (round(d["x"] * SC), round(d["y"] * SC)))
prev.convert("RGB").save(OUT / "_preview.png")
print("parts", list(meta["parts"]), "bbox", bbox)


# ---------------------------------------------------------------- weapons, drawn pointing down from the fist
def weapon(name, w, h, draw_fn):
    k = 4
    img = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_fn(d, k)
    img = img.resize((round(w * SC * 4 / 4), round(h * SC)), Image.LANCZOS) if False else img.resize((max(1, round(w * SC)), max(1, round(h * SC))), Image.LANCZOS)
    img.save(OUT / f"w_{name}.png")


def box(d, k, x0, y0, x1, y1, fill, r=10, line=7):
    d.rounded_rectangle((x0 * k, y0 * k, x1 * k, y1 * k), radius=r * k, fill=fill, outline=(18, 12, 22), width=line * k // 2)


GREY, DARK, WOOD, GOLD, STEEL = (150, 156, 172), (70, 74, 88), (150, 92, 52), (230, 190, 70), (225, 230, 240)
weapons = {
    "pistol": (70, 230, lambda d, k: (box(d, k, 12, 0, 50, 90, DARK), box(d, k, 4, 70, 66, 230, GREY))),
    "rifle": (70, 520, lambda d, k: (box(d, k, 14, 0, 56, 110, WOOD), box(d, k, 6, 90, 64, 420, DARK), box(d, k, 24, 420, 46, 520, GREY), box(d, k, 40, 160, 70, 260, GREY, 6))),
    "shotgun": (70, 470, lambda d, k: (box(d, k, 12, 0, 58, 150, WOOD), box(d, k, 12, 130, 58, 330, DARK), box(d, k, 20, 330, 50, 470, GREY))),
    "katana": (60, 640, lambda d, k: (box(d, k, 16, 0, 44, 120, (150, 30, 40)), box(d, k, 0, 112, 60, 138, GOLD, 8), d.polygon([(18 * k, 138 * k), (44 * k, 138 * k), (44 * k, 600 * k), (31 * k, 636 * k), (18 * k, 600 * k)], fill=STEEL, outline=(18, 12, 22), width=3 * k))),
}
for n, (w, h, fn) in weapons.items():
    weapon(n, w, h, fn)
meta["weapons"] = {n: {"w": w, "h": h} for n, (w, h, fn) in weapons.items()}
meta["fist"] = [785, 935]
json.dump(meta, open(OUT / "parts.json", "w"), indent=1)
