#!/usr/bin/env python3
"""The big abilities and the things the enemies throw, cut from their sheets.
Sources: design/art/sources/{gear,ab_icons,thrown}.webp. The robot itself comes with tools/make_enemies.py mech.
Output: assets/sprites/gear/*.png, assets/sprites/icons/ab_*.png, assets/sprites/thrown/*.png"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage
from make_enemies import ROOT, SRC, cut, figures

SHEETS = (("gear", "sprites/gear/", ("turret", "crate", "drone", "bomb"), 1, 230),
          ("ab_icons", "sprites/icons/ab_", ("mech", "strike", "turret", "drone", "dome", "stasis"), 2, 0),
          ("thrown", "sprites/thrown/", ("box", "cup", "snowball", "hook", "root", "bee", "ink", "tear", "nectar", "coal"), 2, 96))
FILL = {"tear": (90, 190, 255), "nectar": (250, 165, 40)}

for sheet, out, names, rows, px in SHEETS:
    for name, f in zip(names, figures(cut(SRC + sheet + ".webp"), len(names), rows)):
        a = f[0]
        if name in FILL:                            # clear drops: their inside went with the ground
            solid = ndimage.binary_fill_holes(ndimage.binary_closing(a[..., 3] > 60, iterations=2))
            al, k = a[..., 3:] / 255.0, a[..., :3].max(2, keepdims=True) / 255.0
            inside = np.array(FILL[name]) * (0.75 + 0.25 * np.linspace(1, 0, len(a))[:, None, None])
            glint = np.where(k > 0.55, inside * 0.4 + 153, a[..., :3])
            a = np.dstack([glint * al + inside * (1 - al), np.where(solid, 255, a[..., 3])]).astype(np.uint8)
        if name == "crate":                         # without the marks of its landing
            lab, _ = ndimage.label(a[..., 3] > 40)
            a = a.copy()
            a[lab != np.argmax(np.bincount(lab.ravel())[1:]) + 1] = 0
            a = a[np.nonzero(a[..., 3].any(1))[0].min():np.nonzero(a[..., 3].any(1))[0].max() + 1]
        im = Image.fromarray(a)
        if px:
            k = px / max(im.size)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        else:                                       # an icon: 192 square with a little air
            k = 184 / max(im.size)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            sq = Image.new("RGBA", (192, 192))
            sq.paste(im, ((192 - im.width) // 2, (192 - im.height) // 2))
            im = sq
        path = os.path.join(ROOT, "assets", out + name + ".png")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.save(path)
        print(name, im.size)
