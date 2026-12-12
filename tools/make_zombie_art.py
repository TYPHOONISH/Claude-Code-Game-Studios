"""Cuts the user's zombie concept art (Drive CONCEPT ART folder) into game sprites:
walker (grey-backed zombie), M-03 Решето (transparent), hooded Плакальщик and Селфи girl.
Needs opencv-python-headless, scipy, Pillow. Paths are this session's Drive downloads."""
import sys
sys.path.insert(0, "tools")
import numpy as np
from PIL import Image
from make_mutant_art import grabcut, save, D

def trans(path):
    im = Image.open(path).convert("RGBA")
    return im.crop(im.getbbox())

def full(path, pad=12):
    w, h = Image.open(path).size
    return grabcut(path, (0, 0, w, h), (pad, pad, w - 2 * pad, h - 2 * pad))

save(full(D + "1796984917637-oxsv8g.png"), "walker.png")
save(trans(D + "1796984920938-ngzv4u.png"), "resheto.png")
save(full(D + "1796984919643-e8uew1.png"), "hooded.png")
save(full(D + "1796984477531-tj1p4o.png"), "selfie.png")


def keyed(path, bg_like):
    """Cut by colour: background-like pixels connected to the border (and enclosed gaps) go clear."""
    from scipy import ndimage
    a = np.asarray(Image.open(path).convert("RGB")).astype(int)
    bgm = bg_like(a)
    lab, _ = ndimage.label(bgm)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    clear = np.isin(lab, list(border))
    sizes = ndimage.sum(bgm, lab, range(lab.max() + 1))
    clear |= np.isin(lab, [i for i, s in enumerate(sizes) if i and s > 4000])   # big enclosed gaps
    fg = ndimage.binary_opening(~clear, iterations=2)
    l2, n = ndimage.label(fg)
    if n > 1:
        s2 = ndimage.sum(fg, l2, range(1, n + 1))
        fg = np.isin(l2, [i + 1 for i, s in enumerate(s2) if s > 0.02 * s2.max()])
    rgba = np.dstack([a, (ndimage.gaussian_filter(fg.astype(float), 0.8) * 255).clip(0, 255)]).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    return im.crop(im.getbbox())


grey = lambda a: ((a.max(2) - a.min(2)) < 16) & (a.mean(2) > 95)
black = lambda a: a.max(2) < 14
save(keyed(D + "1796984917637-oxsv8g.png", grey), "walker.png")
save(keyed(D + "1796984919643-e8uew1.png", black), "hooded.png")
