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


def put(im, name, quality=0.76):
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
    put(Image.fromarray(np.dstack([rgb.astype(np.uint8), al])), place + "_floor", 0.66)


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


NEW = {      # place: how wet the floor is, heights of the five props in px, open to the sky
    "depot": (0.5, (494, 418, 342, 323, 684), False),
    "flooded": (0.62, (660, 304, 304, 285, 285), False),
    "dispatch": (0.12, (570, 380, 361, 570, 589), False),
    "crypt": (0.4, (570, 323, 741, 285, 361), False),
    "chapel": (0.14, (570, 323, 323, 342, 436), False),
    "pumps": (0.55, (780, 494, 513, 665, 361), False),
    "roots": (0.5, (840, 361, 630, 418, 760), False),
    "mall": (0.3, (690, 304, 475, 285, 646), False),
    "yard": (0.55, (860, 646, 323, 418, 646), True),
    "hangar": (0.32, (860, 780, 456, 532, 494), False),
    "hospital": (0.42, (551, 456, 247, 456, 456), False),
    "tower": (0.45, (860, 551, 361, 456, 630), True),
    "moon": (0.3, (684, 608, 646, 589, 684), False),
    "icestation": (0.4, (804, 315, 630, 489, 682), False),
    "snowforest": (0.12, (860, 630, 332, 297, 630), True),
    "icecave": (0.75, (770, 455, 350, 507, 577), False),
    "fair": (0.6, (860, 472, 612, 332, 700), True),
    "outpost": (0.2, (860, 735, 455, 489, 420), True),
    "core": (0.6, (735, 420, 665, 595, 735), False),
    "cleanstation": (0.7, (770, 402, 665, 700, 630), False),
    "riverside": (0.35, (840, 227, 455, 612, 472), True),
    "greenhouse": (0.45, (822, 472, 647, 612, 489), False),
    "twinstreet": (0.55, (860, 647, 752, 472, 840), True),
    "port": (0.7, (860, 385, 595, 752, 682), True),
    "studio": (0.6, (770, 595, 437, 665, 682), False),
    "antenna": (0.4, (860, 560, 315, 472, 770), True),
    "skytrain": (0.3, (860, 595, 560, 770, 577), True),
    "orchard": (0.1, (860, 525, 525, 367, 402), True),
    "dam": (0.8, (860, 542, 525, 577, 804), True),
    "launchpad": (0.3, (860, 630, 420, 595, 455), True),
    "barricade": (0.35, (860, 577, 472, 489, 489), True),
    "moonsurface": (0.2, (804, 700, 577, 315, 647), True),
}


def job(name, *args):
    {"plain": lambda n, q: put(picture(n), n, q), "floor": floor, "props": props,
     "mid": lambda p: put(trim(Image.fromarray(cut(p + "_mid"))), p + "_mid")}[name](*args)


if __name__ == "__main__":
    from multiprocessing import Pool
    os.makedirs(OUT, exist_ok=True)
    jobs = [("plain", p + "_wall", 0.76) for p in ("platform", "train", "street", "lab", "sewer", "base")]
    jobs += [("plain", p + "_sky", 0.76) for p in ("street", "cemetery", "pumpkins", "base", "roof")]
    jobs += [("floor", p, w) for p, w in (("platform", 0.5), ("lab", 0.46), ("street", 0.55), ("cemetery", 0.36), ("pumpkins", 0.32), ("sewer", 0.6), ("base", 0.5), ("roof", 0.5))]
    jobs += [("mid", p) for p in ("cemetery", "pumpkins", "roof")]
    jobs += [("props", "platform", (860, 260, 430, 270, 240)), ("props", "train", (860, 300, 340, 300, 330)),
             ("props", "street", (860, 270, 190, 360, 330)), ("props", "cemetery", (700, 330, 560, 560, 520)),
             ("props", "lab", (860, 260, 620, 270, 380)), ("props", "pumpkins", (700, 300, 480, 280, 340)),
             ("props", "sewer", (860, 280, 520, 440, 260)), ("props", "base", (860, 380, 240, 400, 520)), ("props", "roof", (860, 380, 380, 330, 480))]
    for p, (wet, heights, sky) in NEW.items():
        jobs += [("plain", p + "_sky", 0.76), ("mid", p)] if sky else [("plain", p + "_wall", 0.76)]
        jobs += [("floor", p, wet), ("props", p, heights)]
    jobs = [j for j in jobs if len(sys.argv) < 2 or j[1].split("_")[0] in sys.argv[1:]]
    with Pool(4) as pool:
        pool.starmap(job, jobs, 1)
