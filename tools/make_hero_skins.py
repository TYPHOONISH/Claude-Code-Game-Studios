"""Hero colour skins: shifts the hue of the saturated reds (jacket accents, shoes, details) of the
cut-out hero parts, leaving skin, hair and greys alone. Output: assets/sprites/hero_<id>/."""
import json, os, shutil
import numpy as np
from PIL import Image

SRC = "assets/sprites/hero/"
SKINS = {"neon": 175, "toxic": 110, "gold": 48}   # hue shift in degrees
PARTS = ["head", "torso", "front_arm", "rear_arm", "near_leg", "far_leg"]


def shift(im, deg):
    rgba = np.asarray(im.convert("RGBA")).astype(float) / 255.0
    r, g, b, a = rgba[..., 0], rgba[..., 1], rgba[..., 2], rgba[..., 3]
    mx, mn = rgba[..., :3].max(axis=2), rgba[..., :3].min(axis=2)
    d = mx - mn + 1e-9
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    s = d / (mx + 1e-9)
    red = ((h < 14) | (h > 335)) & (s > 0.5) & (mx > 0.25)
    h2 = np.where(red, (h + deg) % 360.0, h)
    c = mx * s
    hp = h2 / 60.0
    x = c * (1 - np.abs(hp % 2 - 1))
    z = np.zeros_like(c)
    conds = [(hp < 1), (hp < 2), (hp < 3), (hp < 4), (hp < 5), (hp >= 5)]
    rr = np.select(conds, [c, x, z, z, x, c]); gg = np.select(conds, [x, c, c, x, z, z]); bb = np.select(conds, [z, z, x, c, c, x])
    m = mx - c
    out = np.stack([rr + m, gg + m, bb + m, a], axis=2)
    out = np.where(red[..., None], out, rgba)
    return Image.fromarray((out * 255).astype(np.uint8))


for sid, deg in SKINS.items():
    d = "assets/sprites/hero_%s/" % sid
    os.makedirs(d, exist_ok=True)
    for p in PARTS:
        shift(Image.open(SRC + p + ".png"), deg).save(d + p + ".png")
    shutil.copy(SRC + "parts.json", d + "parts.json")
print("ok")
