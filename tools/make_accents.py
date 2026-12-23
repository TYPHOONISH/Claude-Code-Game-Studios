#!/usr/bin/env python3
"""Pictures of the weapon skins that only change a colour (tuning.json, skins with "accent").

The same rule as the shader in src/hero_cast.gd. Usage: python3 tools/make_accents.py"""
import json, os
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
step = lambda lo, hi, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - lo) / (hi - lo), 0, 1))
for name, d in json.load(open(os.path.join(ROOT, "assets/data/tuning.json")))["skins"].items():
    if "accent" in d:
        c = np.asarray(Image.open(os.path.join(ROOT, "assets/sprites/hero/w_%s.png" % d["item"])).convert("RGBA")).astype(float) / 255
        red = step(0.10, 0.26, c[..., 0] - c[..., 1:3].max(2)) * (1 - step(0.10, 0.2, c[..., 1] - c[..., 2]))
        tint = np.array([int(d["accent"][i:i + 2], 16) / 255 for i in (1, 3, 5)])
        new = tint * c[..., :1] * 1.25 + c[..., 1:3].min(2, keepdims=True) * 0.7
        c[..., :3] += red[..., None] * (new.clip(0, 1) - c[..., :3])
        Image.fromarray((c * 255).astype(np.uint8)).save(os.path.join(ROOT, "assets/sprites/weapons/%s.png" % name))
