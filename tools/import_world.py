"""Cuts the generated 3D-look materials (design/art/sources/w3_*.webp) into the pictures of the 3D places.

Walls, skies and floors -> assets/world/<place>_wall|sky|floor.*, cut-out rows and props -> <place>_mid.webp, <place>_p0..p4.webp.
A floor's alpha says how dry it is: puddles let the mirrored world below show through (src/world_3d.gd).
Run: python3 tools/import_world.py [place ...]
"""
import os
import sys
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
from import_art import key, pieces_at, size, trim

SRC, OUT = "design/art/sources/", "assets/world/"
STUB = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/lossy_quality=%s
mipmaps/generate=true
process/fix_alpha_border=true
detect_3d/compress_to=0
"""


def put(im, name, quality=0.86):
    path = OUT + name + ".webp"
    im.save(path, quality=90, method=6, exact=False)
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w").write(STUB % quality)
    print("%-22s %4dx%-4d %4d KB" % (name, im.width, im.height, os.path.getsize(path) // 1024))


def picture(name):
    return Image.open(SRC + "w3_" + name + ".webp").convert("RGB")


def floor(place, wet):
    im = picture(place + "_floor").resize((900, 900), Image.LANCZOS)
    rng = np.random.default_rng(len(place))
    n = sum(cv2.resize(rng.random((c, c)).astype(np.float32), (900, 900), interpolation=cv2.INTER_CUBIC) * a for c, a in ((4, 0.6), (9, 0.3), (24, 0.1)))
    n = (n - n.min()) / (n.max() - n.min())
    lum = np.asarray(im.convert("L")).astype(float) / 255
    lum = (lum - ndimage.gaussian_filter(lum, 30)) * 1.2                  # water fills the low, dark places first
    dry = np.clip((n + lum - wet + 0.09) / 0.18, 0, 1)
    dry = dry * dry * (3 - 2 * dry)
    al = (255 * (0.5 + 0.42 * dry)).astype(np.uint8)
    rgb = np.asarray(im).astype(float) * (0.62 + 0.38 * dry)[..., None]     # wet ground is darker
    put(Image.fromarray(np.dstack([rgb.astype(np.uint8), al])), place + "_floor", 0.8)


def cut(name):
    """The keyed sheet without green left in small holes and at the rims (moss and slime have red in them)."""
    a = key("w3_" + name)
    r, g, b = (a[..., i].astype(float) for i in range(3))
    spill = (g > np.maximum(r, b) + 12) & (r < 0.74 * g)
    a[..., 1] = np.where(spill, np.maximum(r, b), g)
    return a


def props(place, heights):
    for i, ((im, x, _), h) in enumerate(zip(sorted((p for p in pieces_at(cut(place + "_props")) if p[0].height > 90), key=lambda p: p[1]), heights)):
        put(size(im, im.width * h / im.height, h), "%s_p%d" % (place, i))


def job(name, *args):
    {"plain": lambda n, q: put(picture(n), n, q), "floor": floor, "props": props,
     "mid": lambda p: put(trim(Image.fromarray(cut(p + "_mid"))), p + "_mid")}[name](*args)


if __name__ == "__main__":
    from multiprocessing import Pool
    os.makedirs(OUT, exist_ok=True)
    jobs = [("plain", p + "_wall", 0.86) for p in ("platform", "train", "street", "lab", "sewer", "base")]
    jobs += [("plain", p + "_sky", 0.8) for p in ("street", "cemetery", "pumpkins", "base", "roof")]
    jobs += [("floor", p, w) for p, w in (("platform", 0.5), ("lab", 0.46), ("street", 0.55), ("cemetery", 0.36), ("pumpkins", 0.32), ("sewer", 0.6), ("base", 0.5), ("roof", 0.5))]
    jobs += [("mid", p) for p in ("cemetery", "pumpkins", "roof")]
    jobs += [("props", "platform", (860, 260, 430, 270, 240)), ("props", "train", (860, 300, 340, 300, 330)),
             ("props", "street", (860, 270, 190, 360, 330)), ("props", "cemetery", (700, 330, 560, 560, 520)),
             ("props", "lab", (860, 260, 620, 270, 380)), ("props", "pumpkins", (700, 300, 480, 280, 340)),
             ("props", "sewer", (860, 280, 520, 440, 260)), ("props", "base", (860, 380, 240, 400, 520)), ("props", "roof", (860, 380, 380, 330, 480))]
    jobs = [j for j in jobs if len(sys.argv) < 2 or j[1].split("_")[0] in sys.argv[1:]]
    with Pool(4) as pool:
        pool.starmap(job, jobs, 1)
