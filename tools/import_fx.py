#!/usr/bin/env python3
"""The textures of the shots and blows: twelve materials (design/art/sources/fxa.webp, fxb.webp) that src/shots.gd lays on
3D bodies, and sixteen little pictures (fxc.webp) that fly off them. Output: assets/fx/. usage: python3 tools/import_fx.py"""
import os
import numpy as np
from PIL import Image
from make_hero import ROOT, SRC
from make_enemies import cut

OUT = os.path.join(ROOT, "assets/fx/")
MATS = (("ice", "lava", "sea", "crystal", "nebula", "kraken"), ("candy", "scales", "moss", "volt", "shark", "octo"))
CELL = 128


def seamless(im, n=256, soft=48):
    """The middle square of a tile whose edges run into each other."""
    side = min(im.size) - 12
    x, y = (im.width - side) // 2, (im.height - side) // 2
    a = np.asarray(im.crop((x, y, x + side, y + side)).resize((n + soft, n + soft), Image.LANCZOS)).astype(float)
    t = np.linspace(0, 1, soft)
    for _ in range(2):
        t3 = t.reshape(-1, 1, 1)
        a[:soft] = a[:soft] * t3 + a[n:n + soft] * (1 - t3)
        a = a[:n].transpose(1, 0, 2)
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def mist(n=128):
    """Four torn wisps, white on clear: puffs of coloured fog (src/fx_layer.gd dyes them)."""
    rng = np.random.default_rng(3)
    sheet = Image.new("RGBA", (n * 2, n * 2))
    yy, xx = np.mgrid[:n, :n] / (n - 1) * 2 - 1
    for i in range(4):
        cloud = sum(np.asarray(Image.fromarray(rng.random((c, c)).astype(np.float32)).resize((n, n), Image.BICUBIC)) * a for c, a in ((4, .5), (8, .3), (17, .2)))
        cloud = (cloud - cloud.min()) / (cloud.max() - cloud.min())
        a = np.clip(1 - np.hypot(xx, yy), 0, 1) ** 0.8 * np.clip(cloud * 2.2 - 0.55, 0, 1)
        im = Image.fromarray(np.dstack([np.full((n, n, 3), 255), a * 255]).astype(np.uint8), "RGBA")
        sheet.paste(im, (i % 2 * n, i // 2 * n))
    return sheet


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for sheet, names in zip(("fxa", "fxb"), MATS):
        im = Image.open(SRC + sheet + ".webp").convert("RGB")
        w, h = im.width / 3, im.height / 2
        for i, n in enumerate(names):
            c, r = i % 3, i // 3
            seamless(im.crop((round(c * w), round(r * h), round((c + 1) * w), round((r + 1) * h)))).save(OUT + n + ".webp", quality=88)
    a = cut(SRC + "fxc.webp")
    w, h = a.shape[1] / 4, a.shape[0] / 4
    sheet = Image.new("RGBA", (CELL * 4, CELL * 4))
    for i in range(16):
        c, r = i % 4, i // 4
        im = Image.fromarray(a[round(r * h):round((r + 1) * h), round(c * w):round((c + 1) * w)])
        im = im.crop(im.getbbox())
        im.thumbnail((CELL - 8, CELL - 8), Image.LANCZOS)
        sheet.paste(im, (c * CELL + (CELL - im.width) // 2, r * CELL + (CELL - im.height) // 2))
    sheet.save(OUT + "bits.webp", quality=92)
    mist().save(OUT + "mist.webp", quality=92)
