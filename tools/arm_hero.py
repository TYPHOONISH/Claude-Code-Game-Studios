#!/usr/bin/env python3
"""Puts a new weapon into the hands of every hero without drawing the hero again. The body, the head and both hands come from
the finished plasma sheet of the look; the old gun is lifted out and the showroom picture of the new one is laid between
the body and the hands. So a hero is always the same person, whatever he holds.
Sources: design/art/sources/<look>_plasma.webp, show_<gun>.webp. Output: <look>_<gun>.webp for tools/make_hero.py.
usage: python3 tools/arm_hero.py [look ...]"""
import os, sys
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../design/art/sources/")
MAGENTA = np.array([255, 0, 255], np.uint8)
# px of the hunter's plasma sheet, frame by frame: the box, the tip of the trigger finger, how the gun tilts, the hands
FRAMES = [
    dict(box=(0, 0, 610, 440), at=(316, 312), turn=23, hands=[[(150, 306), (232, 292), (262, 294), (300, 288), (330, 308), (326, 332), (292, 364), (150, 350)], [(318, 356), (352, 344), (412, 346), (416, 398), (318, 398)]]),
    dict(box=(610, 0, 1200, 440), at=(922, 234), turn=0, hands=[[(760, 304), (842, 240), (884, 220), (930, 220), (934, 242), (914, 274), (832, 330), (760, 334)], [(948, 238), (980, 228), (1036, 224), (1048, 268), (1004, 290), (962, 326), (922, 320), (944, 290)]]),
    dict(box=(1200, 0, 1774, 440), at=(1506, 234), turn=-37, hands=[[(1345, 326), (1430, 246), (1474, 226), (1512, 220), (1524, 238), (1504, 292), (1420, 344)], [(1548, 238), (1606, 226), (1614, 292), (1562, 330), (1514, 330), (1536, 290)]]),
    dict(box=(0, 440, 560, 887), at=(320, 674), turn=-37, empty=True, fresh=(357, 778), hands=[[(160, 772), (246, 690), (288, 666), (328, 660), (334, 680), (312, 732), (230, 796)], [(296, 790), (340, 772), (356, 762), (396, 764), (396, 838), (296, 838)]]),
    dict(box=(560, 440, 1180, 887), at=(904, 676), turn=-37, hands=[[(742, 772), (830, 690), (874, 666), (912, 662), (918, 682), (896, 738), (812, 796)], [(938, 712), (956, 700), (994, 694), (998, 768), (930, 814), (884, 806), (926, 764)]]),
    dict(box=(1180, 440, 1774, 887), at=(1512, 710), turn=0, hands=[[(1338, 772), (1430, 712), (1474, 696), (1520, 696), (1524, 720), (1502, 758), (1400, 800)], [(1494, 586), (1594, 578), (1594, 640), (1500, 640)]]),
]
# px of the showroom pictures: the trigger, the length in the hands, the box of what is changed at a reload
GUNS = {
    "flamer": dict(trigger=(716, 418), long=352, mag=(770, 318, 1196, 716), round=True),
    "tesla": dict(trigger=(640, 500), long=338, mag=(790, 496, 992, 830)),
}


def gun(name):
    """The weapon cut out of its green backdrop."""
    a = np.asarray(Image.open(SRC + "show_%s.webp" % name).convert("RGB")).astype(float)
    k = a[..., 1] - np.maximum(a[..., 0], a[..., 2])
    al = np.clip(1 - (k - 30) / 120, 0, 1)
    a[..., 1] = np.minimum(a[..., 1], np.maximum(a[..., 0], a[..., 2]) + 12 * (k > 30) + 255 * (k <= 30))
    return np.dstack([a, al * 255]).clip(0, 255).astype(np.uint8)


def lay(base, pic, pin, at, k, turn):
    """The picture turned and scaled so that its point `pin` lies on `at`; drawn at a finer grid and averaged."""
    c, s = np.cos(np.radians(turn)) * k, np.sin(np.radians(turn)) * k
    m = np.array([[c, -s, at[0] - c * pin[0] + s * pin[1]], [s, c, at[1] - s * pin[0] - c * pin[1]]], np.float32)
    f = pic.astype(np.float32)
    f[..., :3] *= f[..., 3:] / 255
    q = max(1, int(round(0.8 / k)))                             # shrinks by averaging first, or thin lines crumble
    f = cv2.blur(f, (q, q))
    out = cv2.warpAffine(f, m, (base.shape[1], base.shape[0]), flags=cv2.INTER_LINEAR)
    a = out[..., 3:] / 255
    return (base * (1 - a) + out[..., :3]), a[..., 0]


def rim(alpha, base, wide=3):
    """A black line around the weapon, as thick as the lines of the hero."""
    fat = cv2.dilate(alpha, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * wide + 1, 2 * wide + 1)))
    fat = cv2.GaussianBlur(fat, (0, 0), 0.7)[..., None]
    return base * (1 - fat) + np.array([14, 10, 16]) * fat, fat[..., 0]


def moved(a, b):
    """How far picture b lies from a (px), by their outlines."""
    e = [cv2.GaussianBlur(cv2.Canny(cv2.cvtColor(p, cv2.COLOR_RGB2GRAY), 60, 160).astype(np.float32), (0, 0), 2) for p in (a, b)]
    (dx, dy), _ = cv2.phaseCorrelate(e[0], e[1], cv2.createHanningWindow(e[0].shape[::-1], cv2.CV_32F))
    return (dx, dy) if abs(dx) < 40 and abs(dy) < 40 else (0.0, 0.0)


def main(looks):
    hunter = np.asarray(Image.open(SRC + "hunter_plasma.webp").convert("RGB"))
    other = np.asarray(Image.open(SRC + "hunter_plasma_abyss.webp").convert("RGB").resize(hunter.shape[1::-1]))
    diff = np.abs(cv2.GaussianBlur(hunter, (3, 3), 0).astype(int) - cv2.GaussianBlur(other, (3, 3), 0)).max(2) > 38
    lab, n = ndimage.label(ndimage.binary_closing(diff, iterations=3))
    size = ndimage.sum(diff, lab, range(1, n + 1))
    old = ndimage.binary_fill_holes(np.isin(lab, [i + 1 for i in range(n) if size[i] > 260]))
    # the old gun by its colours, for the places where it lies between the fingers: purple, pink and cold white
    h = hunter.astype(int)
    purple = (h[..., 2] > h[..., 1] + 26) & (h[..., 2] > h[..., 0] - 40) & (h[..., 2] > 50)
    cold = (h.min(2) > 88) & (h[..., 2] >= h[..., 0] - 7)
    steel = ndimage.binary_dilation(ndimage.binary_closing(purple | cold, iterations=2), iterations=2)
    pics = {g: gun(g) for g in GUNS}
    for look in looks:
        sheet = np.asarray(Image.open(SRC + look + "_plasma.webp").convert("RGB").resize(hunter.shape[1::-1], Image.LANCZOS))
        for g, spec in GUNS.items():
            out = np.zeros_like(sheet)
            out[:] = MAGENTA
            for f in FRAMES:
                x0, y0, x1, y1 = f["box"]
                me, first = sheet[y0:y1, x0:x1], hunter[y0:y1, x0:x1]
                dx, dy = moved(first, me) if look != "hunter" else (0.0, 0.0)
                sh = np.float32([[1, 0, dx], [0, 1, dy]])
                was = cv2.warpAffine(old[y0:y1, x0:x1].astype(np.uint8), sh, (x1 - x0, y1 - y0)) > 0
                hand = np.zeros(was.shape, np.uint8)
                for poly in f["hands"]:
                    cv2.fillPoly(hand, [np.int32(np.array(poly) - (x0, y0) + (dx, dy))], 1)
                back = (me.astype(int) - MAGENTA).__abs__().max(2) < 90
                keep = (hand > 0) & (cv2.warpAffine(steel[y0:y1, x0:x1].astype(np.uint8), sh, (x1 - x0, y1 - y0)) == 0) & ~back
                keep = ndimage.binary_opening(keep, iterations=2)
                lb, m = ndimage.label(keep)                      # crumbs of the old gun between the fingers go
                sz = ndimage.sum(keep, lb, range(1, m + 1))
                keep = np.isin(lb, [i + 1 for i in range(m) if sz[i] > 400])
                keep = ndimage.binary_fill_holes(keep)
                hole = ndimage.binary_dilation(was, iterations=5) & ~keep
                body = cv2.inpaint(me.copy(), hole.astype(np.uint8), 5, cv2.INPAINT_TELEA)
                # behind the old gun there was either the coat or nothing: whatever is nearest decides, and the coat gets its line
                iy, ix = ndimage.distance_transform_edt(hole, return_distances=False, return_indices=True)
                empty = hole & back[iy, ix]
                body[empty] = MAGENTA
                line = hole & ~empty & ndimage.binary_dilation(empty | (back & ~hole), iterations=4)
                body[line] = (14, 10, 16)
                k = spec["long"] / np.ptp(np.nonzero(pics[g][..., 3].max(0) > 60)[0])
                pic = pics[g].copy()
                a, b, c, d = spec["mag"]
                if f.get("empty"):
                    pic[b:d, a:c, 3] = 0
                at = (f["at"][0] - x0 + dx, f["at"][1] - y0 + dy)
                clear = np.zeros(was.shape + (3,), np.float32)
                clear, al = lay(clear, pic, spec["trigger"], at, k, f["turn"])
                img, _ = rim(al, body.astype(np.float32))
                img, al = lay(img, pic, spec["trigger"], at, k, f["turn"])
                if "fresh" in f:                                 # the full one waits in the other hand
                    mag = pics[g][b:d, a:c].copy()
                    if spec.get("round"):                        # the pipes beside the tank stay on the gun
                        yy, xx = np.mgrid[:d - b, :c - a]
                        mag[(((xx - (c - a) / 2) / ((c - a) * 0.5)) ** 2 + ((yy - (d - b) * 0.56) / ((d - b) * 0.47)) ** 2) > 1, 3] = 0
                    here = (f["fresh"][0] - x0 + dx, f["fresh"][1] - y0 + dy)
                    _, ma = lay(clear * 0, mag, ((c - a) / 2, (d - b) / 2), here, k * 1.05, 0)
                    img, _ = rim(ma, img)
                    img, _ = lay(img, mag, ((c - a) / 2, (d - b) / 2), here, k * 1.05, 0)
                soft = cv2.GaussianBlur(keep.astype(np.float32), (0, 0), 0.8)[..., None]
                img = img * (1 - soft) + me * soft
                out[y0:y1, x0:x1] = img.clip(0, 255)
            Image.fromarray(out).save(SRC + "%s_%s.webp" % (look, g), quality=95, method=6)
        print(look)


if __name__ == "__main__":
    main(sys.argv[1:] or sorted(f[:-12] for f in os.listdir(SRC) if f.endswith("_plasma.webp") and f != "show_plasma.webp"))
