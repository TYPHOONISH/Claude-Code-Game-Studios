#!/usr/bin/env python3
"""Cuts the painted interface sheet (design/art/sources/ui_frames.webp) into assets/ui/frames_art/.

Same layout as the pictures of tools/make_frames.py: two px per unit of the 1280x720 screen and PAD units of soft
shadow round every part, so the game can draw either set. Usage: python3 tools/import_frames.py"""
import numpy as np
from PIL import Image
from scipy import ndimage

from make_frames import PAD, K, rgb

SRC = "design/art/sources/ui_frames.webp"
OUT = "assets/ui/frames_art/"
DARK = ("#2c2259", "#150e30")
# parts in the sheet's order (rows from the top, then left to right): scale, colours inside, glow
PARTS = [
    ("panel", 0.82, DARK, None), ("slot_on", 0.64, ("#4a2f6e", "#24143f"), "#ffae2b"), ("slot", 0.64, ("#33286a", "#1a1240"), None),
    ("gold", 0.88, ("#ffc736", "#f58a10"), None), ("red", 0.88, ("#ff5566", "#c9143a"), None),
    ("violet", 0.88, ("#9a66ff", "#5a2cd0"), None), ("grey", 0.88, ("#6a5fa6", "#40367a"), None),
    ("bar", 0.69, None, None), ("ring", 1.0, ("#3c3078", "#1b1342"), None),
    ("disc_gold", 1.0, ("#ffc736", "#ee800c"), None), ("disc_red", 1.0, ("#ff6070", "#c0123a"), None),
    ("disc_teal", 1.0, ("#36d6c6", "#0d7d8c"), None)]
# medallions of other colours: the hue the violet or teal rim turns to
MORE = [("disc_violet", "ring", None, ("#a878ff", "#5a2bd0")), ("disc_blue", "disc_teal", 0.60, ("#5cb6ff", "#1f5fd8")),
        ("disc_green", "disc_teal", 0.30, ("#8be04a", "#2f9a2c")), ("disc_pink", "ring", 0.90, ("#ff7fc8", "#c92a8e"))]


def cut(a):
    """The parts of the sheet with everything outside their black outline removed."""
    lab, _ = ndimage.label(a.max(2) > 95)
    out = np.isin(lab, np.setdiff1d(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]], 0))
    solid = ndimage.binary_opening(~ndimage.binary_dilation(out, iterations=2), iterations=3)
    lab, _ = ndimage.label(solid)
    found = [(s, lab[s] == i + 1) for i, s in enumerate(ndimage.find_objects(lab)) if (lab[s] == i + 1).sum() > 9000]
    found.sort(key=lambda f: (round((f[0][0].start + f[0][0].stop) / 2 / 250), f[0][1].start))
    return [(a[s].astype(float) / 255, m) for s, m in found]


def inside(c, m):
    """The flat dark middle of a part, 0..1 with soft borders."""
    h, w = m.shape
    ref = np.median(c[h // 2 - 8:h // 2 + 8, w // 2 - 8:w // 2 + 8], axis=(0, 1))
    near = (np.abs(c - ref).max(2) < 0.10) & m
    lab, _ = ndimage.label(near)
    soft = ndimage.gaussian_filter(ndimage.binary_fill_holes(lab == lab[h // 2, w // 2]).astype(float), 3.0)
    return np.clip((soft - 0.5) * 3.0 + 0.5, 0, 1)                   # an even line where the paint was ragged


def hue(c, m, to):
    """Turns the coloured rim to another hue; bones, slime and stitches keep theirs."""
    hsv = np.array(Image.fromarray((c * 255).astype(np.uint8)).convert("HSV")).astype(int)
    rim = hsv[m & (hsv[..., 1] > 90) & (hsv[..., 2] > 90)][:, 0]
    ref = np.bincount(rim, minlength=256).argmax()
    d = np.abs((hsv[..., 0] - ref + 128) % 256 - 128)
    turn = (d < 26) & (hsv[..., 1] > 40)
    hsv[..., 1] = np.where(turn, np.minimum(hsv[..., 1] * 1.35, 255), hsv[..., 1])
    hsv[..., 0] = np.where(turn, int(to * 256), hsv[..., 0])
    return np.array(Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")).astype(float) / 255


def save(name, c, m, k, fill, glow):
    mid = inside(c, m)[..., None]
    if fill:
        t = np.linspace(0, 1, m.shape[0])[:, None, None]
        c = c * (1 - mid) + (rgb(fill[0]) * (1 - t) + rgb(fill[1]) * t) * mid
    al = m * (1.0 if fill else 1.0 - mid[..., 0])                    # a bar is hollow: the game fills it from behind
    im = Image.fromarray((np.dstack([c, al]) * 255).round().astype(np.uint8)).convert("RGBa")
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).convert("RGBA")
    p = PAD * K
    big = Image.new("RGBA", (im.width + 2 * p, im.height + 2 * p))
    shape = np.pad(np.asarray(Image.fromarray(m).resize(im.size)), p)
    if not glow:
        shape = np.roll(shape, 3 * K, axis=0)
    soft = np.clip(1 - ndimage.distance_transform_edt(~shape) / (9 * K), 0, 1) ** 2 * (0.75 if glow else 0.45)
    if not fill:
        soft = np.where(np.pad(np.asarray(Image.fromarray((mid[..., 0] * 255).astype(np.uint8)).resize(im.size)), p) > 128, 0, soft)
    under = np.dstack([np.broadcast_to(rgb(glow or "#000000"), soft.shape + (3,)), soft])
    big = Image.fromarray((under * 255).astype(np.uint8), "RGBA")
    big.alpha_composite(im, (p, p))
    big.save(OUT + name + ".png")
    print(name, im.size)


if __name__ == "__main__":
    sheet = {p[0]: f for p, f in zip(PARTS, cut(np.asarray(Image.open(SRC).convert("RGB"))), strict=True)}
    for n, k, fill, glow in PARTS:
        save(n, *sheet[n], k, fill, glow)
    for n, base, to, fill in MORE:
        c, m = sheet[base]
        save(n, hue(c, m, to) if to is not None else c, m, 1.0, fill, None)
