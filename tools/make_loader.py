#!/usr/bin/env python3
"""Cuts the loading ring out of its painted sheet (design/art/sources/loader.webp, prompt design/art/prompts/loader.txt).

The dark groove of the ring becomes a hole, so whatever is drawn beneath it fills it up. Output: assets/ui/load/ring, skull and
jaw (.webp) and assets/data/loader.json: where the skull lies and the radius and width of the groove, as shares of the ring's side.
Usage: python3 tools/make_loader.py
"""
import json, os
import numpy as np
from PIL import Image
from scipy import ndimage

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
im = np.asarray(Image.open(os.path.join(root, "design/art/sources/loader.webp")).convert("RGB")).astype(float)
key = np.clip((np.minimum(im[..., 0], im[..., 2]) - im[..., 1]) / 255.0, 0, 1)            # magenta
flat = ndimage.gaussian_filter(im, (1, 1, 0)).std(axis=2)
alpha = 1.0 - np.clip((key - 0.45) / 0.45, 0, 1)
far = ndimage.distance_transform_edt(key < 0.75)                                          # purple stone is far from the key
alpha[far > 3.5] = 1.0
rgb = im.copy()
rim = (alpha > 0) & (far <= 3.5)
rgb[rim] = np.minimum(rgb[rim], 26 + im[rim][:, 1:2])                                       # the outline keeps no pink
part, n = ndimage.label(alpha > 0.5)
size = ndimage.sum(alpha > 0.5, part, range(1, n + 1))
big = sorted((np.argsort(size)[-3:] + 1).tolist(), key=lambda i: ndimage.center_of_mass(part == i)[1])
boxes = [ndimage.find_objects((part == i).astype(int))[0] for i in big]
hole = ndimage.binary_fill_holes(part == big[0]) & ~(part == big[0])
lab, _ = ndimage.label(hole)
hole = lab == np.argmax(np.bincount(lab.ravel())[1:]) + 1
cy, cx = ndimage.center_of_mass(hole)
r0 = np.sqrt(hole.sum() / np.pi)
yy, xx = np.mgrid[:im.shape[0], :im.shape[1]]
rad = np.hypot(yy - cy, xx - cx)
dark = (im.max(axis=2) < 78) & (rad > r0 * 1.09) & (rad < r0 * 1.36)
lab, n = ndimage.label(ndimage.binary_opening(dark, iterations=5))                         # the groove is wide, outlines are thin
groove = ndimage.binary_dilation(lab > 0, iterations=4) & dark
groove[(yy > cy) & (abs(xx - cx) < r0 * 0.5)] = False                                      # not the gaps between the crossed bones
groove = ndimage.gaussian_filter(ndimage.binary_closing(groove, iterations=5).astype(float), 2.4) > 0.5
band = np.percentile(rad[groove], [2, 98])
soft = ndimage.gaussian_filter(groove.astype(float), 0.8)
alpha = np.where(groove | (soft > 0), alpha * (1 - np.clip(soft * 1.0, 0, 1)), alpha)
def alone(i):
    a = np.where(ndimage.binary_dilation(part == i, iterations=3), alpha, 0)
    return Image.fromarray(np.dstack([rgb, a * 255]).round().astype("uint8"), "RGBA")
out = os.path.join(root, "assets/ui/load")
os.makedirs(out, exist_ok=True)
half = 350
alone(big[0]).crop((int(cx) - half, int(cy) - half, int(cx) + half, int(cy) + half)).resize((560, 560), Image.LANCZOS).save(out + "/ring.webp", quality=92)
side = 2.0 * half
k = 0.66                                                                                   # the skull sits inside the hole
place = {}
for name, b, which in (("skull", boxes[1], big[1]), ("jaw", boxes[2], big[2])):
    x0, x1, y0, y1 = b[1].start - 3, b[1].stop + 3, b[0].start - 3, b[0].stop + 3
    w, h = (x1 - x0) * k, (y1 - y0) * k
    alone(which).crop((x0, y0, x1, y1)).resize((int(w * 0.8), int(h * 0.8)), Image.LANCZOS).save("%s/%s.webp" % (out, name), quality=92)
    place[name] = [w / side, h / side]
tall = 345.0 / side                                                                        # skull and closed jaw together
top = 0.5 - tall / 2 + 0.005
d = {"_note": "made by tools/make_loader.py; shares of the ring's side", "radius": round(float(band[0] + band[1]) / 2 / side, 4), "band": round(float(band[1] - band[0]) / side + 0.012, 4),
     "skull": [round(v, 4) for v in (0.5 - place["skull"][0] / 2, top, *place["skull"])],
     "jaw": [round(v, 4) for v in (0.5 - place["jaw"][0] / 2, top + 296.0 * k / side, *place["jaw"])]}
json.dump(d, open(os.path.join(root, "assets/data/loader.json"), "w"), indent=1)
print(d, {f: os.path.getsize(os.path.join(out, f)) for f in os.listdir(out)})
