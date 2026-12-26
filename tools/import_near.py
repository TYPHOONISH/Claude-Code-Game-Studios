#!/usr/bin/env python3
"""Cuts the foreground of the Dead City (design/art/sources/near_{hang,low,post}.webp, flat magenta) into
assets/sprites/royale/near/<id>.webp for src/foreground.gd: a little out of focus, as things right before the eye are.

    python3 tools/import_near.py"""
import os, sys
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from make_hero import key, figures

SRC = "design/art/sources/near_"
OUT = "assets/sprites/royale/near/"
SHEETS = {"hang": ["wires", "pipes", "hook", "branch", "icicles", "tarp"],
          "low": ["rubble", "grass", "rail", "snowbags", "pipe", "crates", "junk", "tyres"],
          "post": ["lamp", "tree", "iron", "pillar", "tubes", "frost"]}
TALL = {"hang": 230, "low": 150, "post": 760}        # px
SOFT = 1.3

os.makedirs(OUT, exist_ok=True)
for sheet, names in SHEETS.items():
    a = key(SRC + sheet + ".webp")
    figs = list(zip(figures(a.copy(), len(names), row=True), figures(a.copy(), len(names), corners=True, row=True)))
    rows = {"hang": 3, "low": 4, "post": 1}[sheet]
    figs.sort(key=lambda f: (int((f[1][1] + 0.5 * f[0].shape[0]) * rows / a.shape[0]), f[1][0]))
    for name, (f, _) in zip(names, figs):
        rgb = f[..., :3].astype(float)                  # the background shines through the thin parts
        over = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1] - 12, 0, 255) * 0.75
        f = f.copy()
        f[..., 0], f[..., 2] = rgb[..., 0] - over, rgb[..., 2] - over
        cut = round(f.shape[0] * 0.03)                  # the straight black edge stays outside of the picture
        im = Image.fromarray(f[cut:] if sheet == "hang" else f[:-cut] if sheet == "low" else f)
        h = TALL[sheet]
        im = im.resize((round(im.width * h / im.height), h), Image.LANCZOS)
        a = np.asarray(im).astype(float)
        a[..., :3] *= a[..., 3:] / 255                 # blurred together with its own edge, not with the magenta
        if sheet == "hang":                             # it goes on beyond its picture: no straight cut at the sides
            side = np.arange(a.shape[1])
            a *= np.clip(np.minimum(side, side[::-1]) / (0.09 * a.shape[1]), 0, 1)[None, :, None]
        a = np.dstack([np.asarray(Image.fromarray(a[..., i].astype("uint8")).filter(ImageFilter.GaussianBlur(SOFT))).astype(float) for i in range(4)])
        a[..., :3] = np.where(a[..., 3:] > 0, a[..., :3] * 255 / np.maximum(a[..., 3:], 1), 0)
        Image.fromarray(a.clip(0, 255).astype("uint8")).save(OUT + name + ".webp", quality=84, method=6)
        print(name, im.size)
