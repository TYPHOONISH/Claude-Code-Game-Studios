#!/usr/bin/env python3
"""Cuts the painted logo out of assets/ui/title.jpg, so that src/title_scene.gd can make it glow and beat.

Usage: python3 tools/make_title_logo.py  ->  assets/ui/title_logo.webp (the logo), assets/ui/title_glow.png (its soft light)
"""
import os
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

UI = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ui")
BOX = (412, 36, 1200, 284)          # of the logo in the picture; the town above it stays where it is
GLOW = 4                            # the light is kept this many times smaller


def main():
    im = Image.open(os.path.join(UI, "title.jpg")).convert("RGB").crop(BOX)
    a = np.asarray(im).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    rim = (r > 170) & (g < 90) & (b < 110)
    wall = rim | (a.max(axis=2) < 34)
    h, w = wall.shape
    out = np.zeros_like(wall)
    todo = deque([(y, x) for y in range(h) for x in (0, w - 1)] + [(h - 1, x) for x in range(w)])
    while todo:                                         # from the edges up to the red outline
        y, x = todo.popleft()
        if out[y, x] or wall[y, x]:
            continue
        out[y, x] = True
        for q, p in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= q < h and 0 <= p < w:
                todo.append((q, p))
    mask = Image.fromarray((~out * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5))
    m = np.asarray(mask) > 0
    # the biggest piece only
    seen, best = np.zeros_like(m), []
    for sy, sx in ((h // 2, w // 2), (h // 2, w // 2 - 60), (h // 2, w // 2 + 60)):
        if m[sy, sx] and not seen[sy, sx]:
            part, todo = [], deque([(sy, sx)])
            seen[sy, sx] = True
            while todo:
                y, x = todo.popleft()
                part.append((y, x))
                for q, p in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                    if 0 <= q < h and 0 <= p < w and m[q, p] and not seen[q, p]:
                        seen[q, p] = True
                        todo.append((q, p))
            best = max(best, part, key=len)
    m = np.zeros_like(m)
    for y, x in best:
        m[y, x] = True
    m[183:, 380:450] = False                            # a bit of the red sky under the letters
    m[:46, 112:655] = False                             # the town stands on its own
    mask = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    cut = im.copy()
    cut.putalpha(mask)
    cut.save(os.path.join(UI, "title_logo.webp"), quality=92)
    pad = 60
    big = Image.new("L", (w + pad * 2, h + pad * 2))
    big.paste(mask, (pad, pad))
    light = Image.blend(big.filter(ImageFilter.GaussianBlur(9)), big.filter(ImageFilter.GaussianBlur(26)), 0.6)
    light = light.resize((big.width // GLOW, big.height // GLOW), Image.LANCZOS)
    glow = Image.new("RGBA", light.size, (255, 255, 255, 0))
    glow.putalpha(light)
    glow.save(os.path.join(UI, "title_glow.png"))
    print(cut.size, glow.size, m.mean())


main()
