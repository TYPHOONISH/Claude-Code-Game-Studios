#!/usr/bin/env python3
"""A sheet of 3 x 3 painted icons on magenta -> assets/sprites/icons/<name>.png.

    python3 tools/import_icons.py <source name> <nine names, "-" skips one>"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
from make_titan import key
from import_art import trim


def cut(sheet, names):
    path = "design/art/sources/%s.webp" % sheet
    a = key(path)
    whole = np.asarray(Image.open(path).convert("RGB"))                  # violet things keep their colour: inside an outline nothing is cut
    shut = ndimage.binary_erosion(ndimage.binary_fill_holes(a[..., 3] > 40), iterations=2)
    far = np.abs(whole.astype(int) - (255, 0, 255)).sum(2) > 90
    a[shut & far, :3] = whole[shut & far]
    a[shut & far, 3] = 255
    h, w = a.shape[:2]
    solid = a[..., 3] > 40
    lab, n = ndimage.label(solid)
    mid = ndimage.center_of_mass(solid, lab, range(1, n + 1))
    cell = [int(c[0] * 3 // h) * 3 + int(c[1] * 3 // w) for c in mid]
    for i, name in enumerate(names):
        if name == "-":
            continue
        b = a.copy()
        b[~np.isin(lab, [k + 1 for k in range(n) if cell[k] == i]), 3] = 0
        im = trim(Image.fromarray(b))
        s = int(max(im.size) * 1.04)
        out = Image.new("RGBA", (s, s))
        out.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        out.resize((128, 128), Image.LANCZOS).save("assets/sprites/icons/%s.png" % name)


if __name__ == "__main__":
    cut(sys.argv[1], sys.argv[2:])
