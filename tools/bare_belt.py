#!/usr/bin/env python3
"""Takes the cartridges (and Mefody's lantern) off the lower bodies: the upper body, laid over them at the buckle, carries the
same things itself, and both together showed every one of them twice. The cloth around is grown over the place: folds, piping
and colours run on, the black line of the silhouette stays.
Called by tools/make_hero.py; works on the finished pictures."""
import cv2
import numpy as np
from PIL import Image

LEGS = [(-90, -34), (-28, -34), (-27, 8), (-31, 22), (-38, 30), (-82, 28), (-83, 12)]          # the outline of the thing, px from the buckle
STAND = [(-96, -34), (-36, -34), (-37, 8), (-41, 24), (-50, 38), (-94, 38)]
FLAMES = [(-96, -34), (-36, -34), (-37, 8), (-41, 24), (-58, 50), (-104, 50)]
LAMP = [(-98, -34), (-52, -34), (-50, 22), (-53, 45), (-62, 66), (-68, 77), (-90, 80), (-112, 72), (-111, 56), (-104, 30), (-98, 10)]
SPOTS = {("lisa", "legs"): None, ("moss", "legs"): None, ("shogun", "stand"): None, ("mefody", "legs"): LAMP, ("mefody", "stand"): None,
    ("fire", "stand"): FLAMES}
LOOKS = ("hunter", "lisa", "mefody", "fire", "frost", "kraken", "moss", "shogun", "volt")
RIM = 3.0                                                # px of the black line along the silhouette
FLOW = {"legs": (-1.0, 0.35), "stand": (-0.5, 1.0)}      # where the coat hangs from the belt, running and standing


def bare(p, at, poly, flow):
    """One lower body without the thing in the polygon."""
    h, w = p.shape[:2]
    bx, by = round(at[0]), round(at[1])
    place = np.zeros((h, w), np.uint8)
    cv2.fillPoly(place, [np.array([(bx + x, by + y) for x, y in poly], np.int32)], 255)
    body = p[..., 3] > 128
    deep = cv2.distanceTransform(np.pad(body.astype(np.uint8), 1), cv2.DIST_L2, 5)[1:-1, 1:-1]       # px to the air
    hole = (place > 0) & body & (deep > RIM)
    rgb = p[..., :3].copy()
    line = (place > 0) & body & ~hole
    rgb[line] = np.minimum(rgb, 26)[line]
    out = p.copy()
    out[..., :3] = grow(rgb, hole, body & (deep > RIM + 1), leaning(rgb, hole, body & (deep > RIM + 1), flow), poly is LAMP)
    return out


def leaning(rgb, hole, cloth, flow):
    """The way the folds run just outside the hole, down and to the left (dx, dy); flow is what to expect."""
    near = (cv2.dilate(hole.astype(np.uint8), np.ones((25, 25), np.uint8)) > 0) & ~(cv2.dilate(hole.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) & cloth
    ys, xs = np.nonzero(hole)
    near[:, xs.max() - 8:] = False
    grey = cv2.GaussianBlur(cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY).astype(np.float32), (0, 0), 1.0)
    gx, gy = cv2.Sobel(grey, cv2.CV_32F, 1, 0)[near], cv2.Sobel(grey, cv2.CV_32F, 0, 1)[near]
    if not len(gx):
        return flow
    t = 0.5 * np.arctan2(2 * (gx * gy).sum(), (gx * gx - gy * gy).sum()) + np.pi / 2
    d = np.array([np.cos(t), np.sin(t)])
    f = np.array(flow) / np.hypot(*flow)
    d = d if d @ f > 0 else -d
    d = d if d @ f > 0.8 else f                          # a pattern of the cloth, not its folds
    d = d + f
    return d / np.hypot(*d)


def grow(rgb, hole, cloth, way, plain=False):
    """Every point of the hole takes the colour the fold it lies on has at the edge of the hole; plain: without the folds."""
    out = rgb.copy().astype(np.float32)
    h, w = hole.shape
    soft = (cv2.medianBlur(rgb, 23) if plain else cv2.bilateralFilter(rgb, 5, 40, 3)).astype(np.float32)
    for y, x in np.argwhere(hole):
        fx, fy = float(x), float(y)
        for _ in range(260):
            nx, ny = fx + way[0] * 0.5, fy + way[1] * 0.5
            ix, iy = int(round(nx)), int(round(ny))
            if not (0 <= ix < w and 0 <= iy < h) or not (cloth[iy, ix] or hole[iy, ix]):
                nx, ny = fx + 0.15, fy + 0.5             # along the silhouette
                ix, iy = int(round(nx)), int(round(ny))
                if not (0 <= ix < w and 0 <= iy < h):
                    break
            fx, fy = nx, ny
            if not hole[iy, ix]:
                break
        out[y, x] = cv2.getRectSubPix(soft, (1, 1), (fx, fy))[0, 0]
    return out.clip(0, 255).astype(np.uint8)


def clean(look, sheet, image, frames):
    """The sheet of lower bodies with bare belts."""
    if look not in LOOKS:
        return image
    poly = SPOTS.get((look, sheet), LEGS if sheet == "legs" else STAND)
    if poly is None:
        return image
    a = np.asarray(image.convert("RGBA")).copy()
    for f in frames:
        x, y, w, h = f["rect"]
        a[y:y + h, x:x + w] = bare(a[y:y + h, x:x + w].copy(), f["at"], poly, FLOW[sheet])
    return Image.fromarray(a)
