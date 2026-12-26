#!/usr/bin/env python3
"""Cuts the painted sheets of the Tower's screen (design/art/sources/spire_<sheet>.webp) into assets/ui/spire/<id>.webp
for src/spire_screen.gd: six storeys with an empty window, roof, balcony, gate, small parts, and one tall sky.

    python3 tools/import_spire.py"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_hero import key

SRC = "design/art/sources/spire_"
OUT = "assets/ui/spire/"
SHEETS = {"walls1": ["wall1", "wall2", "wall3"], "walls2": ["wall4", "wall5", "wall6"], "ends": ["roof", "balcony", "gate"],
          "bits": ["pole", "stop", "stop_won", "ring", "arrow"]}
WIDE = {"pole": 40, "stop": 90, "stop_won": 90, "ring": 200, "arrow": 80}      # px; everything else 900
SKY = (1280, 160)                                    # width of the sky, height of the seam between its two pictures


def cut(sheet, names):
    a = key(SRC + sheet + ".webp")
    lab, n = ndimage.label(a[..., 3] > 40)
    boxes = [s for i, s in enumerate(ndimage.find_objects(lab)) if (lab[s] == i + 1).sum() > 1500]
    boxes.sort(key=lambda s: s[0].start) if sheet != "bits" else boxes.sort(key=lambda s: (s[0].start > 470, s[1].start))
    assert len(boxes) == len(names), (sheet, len(boxes))
    for name, s in zip(names, boxes):
        im = Image.fromarray(a[s])
        w = WIDE.get(name, 900)
        im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).save(OUT + name + ".webp", quality=86, method=6)
        print(name, w, round(im.height * w / im.width))


def sky():
    w, seam = SKY
    im = Image.open(SRC + "sky2.webp").convert("RGB").transpose(Image.FLIP_LEFT_RIGHT)      # the moon stands between the rail and the tower, not behind the card
    im = im.crop((round(im.width * 0.2), round(im.height * 0.06), im.width, round(im.height * 0.86)))
    low, high = [np.asarray(im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)).astype(float) for im in (Image.open(SRC + "sky1.webp").convert("RGB"), im)]
    high += (low[:seam].mean((0, 1)) - high[-seam:].mean((0, 1))) * np.linspace(0, 1, len(high))[:, None, None] ** 2
    k = np.linspace(0, 1, seam)[:, None, None]
    tall = np.concatenate([high[:-seam], high[-seam:] * (1 - k) + low[:seam] * k, low[seam:]])
    Image.fromarray(tall.clip(0, 255).astype("uint8")).save(OUT + "sky.webp", quality=80, method=6)
    print("sky", tall.shape)


os.makedirs(OUT, exist_ok=True)
for sheet, names in SHEETS.items():
    cut(sheet, names)
sky()
