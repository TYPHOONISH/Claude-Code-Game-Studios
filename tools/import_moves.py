#!/usr/bin/env python3
"""Cuts the drawn effects of the bosses' moves (src/boss_moves.gd): four falling lumps, a star, four waves of broken ground, a shield.
One of a kind for each act. Source: design/art/sources/i_fx.webp, 5 x 2 on magenta. Run from the project root."""
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_hero import key
from import_world import STUB
NAMES = ["lump0", "lump1", "lump2", "lump3", "star", "wave0", "wave1", "wave2", "wave3", "shield"]
OUT = "assets/sprites/moves/"
a = key("design/art/sources/i_fx.webp")
h, w = a.shape[:2]
os.makedirs(OUT, exist_ok=True)
for i, name in enumerate(NAMES):
    x, y = i % 5, i // 5
    im = Image.fromarray(a[h * y // 2:h * (y + 1) // 2, w * x // 5:w * (x + 1) // 5])
    im = im.crop(im.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox())
    im.thumbnail((96, 96) if name == "star" else (256, 256), Image.LANCZOS)
    im.save(OUT + name + ".webp", quality=90, method=6)
    if not os.path.exists(OUT + name + ".webp.import"):
        open(OUT + name + ".webp.import", "w").write(STUB % 0.88)
    print(name, im.size)
