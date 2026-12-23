#!/usr/bin/env python3
"""Turns the violet night of the menu picture into the teal of the hero's coat; oranges stay. Run once on fresh art."""
import os
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for name in ("pumpkins.jpg", "live/pumpkins_a.png", "live/pumpkins_b.png"):
    path = os.path.join(ROOT, "assets/backgrounds", name)
    im = Image.open(path)
    alpha = im.getchannel("A") if im.mode == "RGBA" else None
    h, s, v = np.moveaxis(np.asarray(im.convert("RGB").convert("HSV")).astype(float), 2, 0)
    violet = np.clip((h - 145) / 12, 0, 1) * np.clip((242 - h) / 12, 0, 1)       # blue .. magenta
    h = h * (1 - violet) + (128 + (h - 185) * 0.12) * violet
    out = Image.fromarray(np.stack([h, s * (1 - 0.05 * violet), v * (1 - 0.3 * violet)], 2).clip(0, 255).astype(np.uint8), "HSV").convert("RGB")
    if alpha is not None:
        out.putalpha(alpha)
    out.save(path, **({"quality": 92} if name.endswith("jpg") else {}))
