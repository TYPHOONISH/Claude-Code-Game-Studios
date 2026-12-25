#!/usr/bin/env python3
"""Cuts the painted logo of the title screen out as ONE emblem, the letters together with the little town that stands on
them, and puts one even red outline round the whole of it; the picture behind it is a painting without any logo.

Usage: python3 tools/make_title_logo.py
  design/art/sources/title.webp (with the logo), title_bg.webp (without)  ->
  assets/ui/title.jpg (what lies behind), title_logo.webp (the emblem, FINE px per px of the picture), title_glow.png (its soft light)
Where it stands: "logo" of the title's "scene" in assets/data/living.json.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UI = os.path.join(ROOT, "assets", "ui")
SRC = os.path.join(ROOT, "design", "art", "sources")
SIZE = (1560, 720)                  # of the picture behind
BOX = (420, 0, 1440, 345)           # of the logo in the source
ALIEN = [[(0, 120), (88, 125), (118, 160), (108, 235), (60, 240), (0, 240)],     # the branch at its left
         [(528, 262), (610, 262), (640, 345), (410, 345), (420, 325)]]           # the king on the mountain under it
FINE = 1.5
RIM, EDGE = 13, 4                   # the red outline and the dark line round it, in half px of the source
PAD = 30
GLOW = 4                            # the light is kept this many times smaller


def smooth(m, s):
    return nd.gaussian_filter(m.astype(float), s) > 0.5


def biggest(m):
    lab, n = nd.label(m)
    return lab == 1 + int(np.argmax(nd.sum(m, lab, range(1, n + 1))))


def main():
    Image.open(os.path.join(SRC, "title_bg.webp")).convert("RGB").resize(SIZE, Image.LANCZOS).save(os.path.join(UI, "title.jpg"), quality=94, subsampling=0)
    im = Image.open(os.path.join(SRC, "title.webp")).convert("RGB").crop(BOX)
    out = Image.new("L", im.size, 0)
    for p in ALIEN:
        ImageDraw.Draw(out).polygon(p, fill=255)
    im = im.resize((im.width * 2, im.height * 2), Image.LANCZOS)
    a = np.pad(np.asarray(im).astype(float), ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
    alien = np.pad(np.asarray(out.resize(im.size)) > 127, PAD, constant_values=True)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    red = (r > 150) & (g < 95) & (b < 115)
    wall = (red | (a.max(2) < 46) | ((r > 180) & (g > 120) & (b < 110))) & ~alien
    whole = nd.binary_fill_holes(biggest(nd.binary_opening(nd.binary_closing(wall, iterations=2), iterations=2)))
    # the old outline goes: red that is reached from outside without crossing black
    rim = red | nd.binary_dilation(red, iterations=2) & (r > 70)
    away = nd.binary_propagation(~whole, mask=~whole | rim & (nd.distance_transform_edt(whole) < 26))
    core = smooth(biggest(nd.binary_opening(whole & ~away, iterations=2)), 1.6)
    far = nd.distance_transform_edt(~core)
    shape = smooth(nd.binary_fill_holes(nd.binary_closing(far < RIM, iterations=9)), 2.2)       # no pinholes between the roofs
    edge = smooth(nd.binary_dilation(shape, iterations=EDGE), 1.5)
    soft = lambda m, s=0.9: nd.gaussian_filter(m.astype(float), s)[..., None]
    y = np.linspace(0, 1, a.shape[0])[:, None, None]
    tint = np.array([255, 96, 40.0]) * (1 - y) + np.array([232, 14, 44.0]) * y                  # lit from the town
    pic = np.array([16, 6, 20.0]) * np.ones_like(a)
    pic += (tint - pic) * soft(shape)
    inner = nd.binary_dilation(core, iterations=2)
    pic += (np.array([10, 5, 14.0]) - pic) * soft(inner)
    pic += (a - pic) * soft(nd.binary_erosion(core, iterations=2))
    cut = Image.fromarray(np.dstack([pic.clip(0, 255), soft(edge)[..., 0] * 255]).astype(np.uint8), "RGBA")
    k = FINE * SIZE[0] / 1850 / 2
    cut = cut.resize((round(cut.width * k), round(cut.height * k)), Image.LANCZOS)
    box = cut.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    cut = cut.crop(box)
    cut.save(os.path.join(UI, "title_logo.webp"), quality=93, method=6)
    size = (round(cut.width / FINE), round(cut.height / FINE))
    big = Image.new("L", (size[0] + 120, size[1] + 120))
    big.paste(cut.getchannel("A").resize(size, Image.LANCZOS), (60, 60))
    light = Image.blend(big.filter(ImageFilter.GaussianBlur(9)), big.filter(ImageFilter.GaussianBlur(26)), 0.6)
    light = light.resize((big.width // GLOW, big.height // GLOW), Image.LANCZOS)
    glow = Image.new("RGBA", light.size, (255, 255, 255, 0))
    glow.putalpha(light)
    glow.save(os.path.join(UI, "title_glow.png"))
    print("emblem", cut.size, "in the picture", size, "from", [round((box[i] / FINE - PAD * k / FINE) + BOX[i] * SIZE[0] / 1850) for i in (0, 1)])


main()
