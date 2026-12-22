#!/usr/bin/env python3
"""Draw the small props (rounds, cases, shells, cell, pistol, pickups, grenade) and cut the guns into moving parts.

Reads assets/data/guns.json; writes assets/sprites/props/*.png and assets/sprites/guns/<gun>_<part>.png.
Usage: python3 tools/make_props.py
"""
import json, os
import cv2
import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw

INK = (14, 9, 16, 255)
SS = 6                                      # supersampling
PROPS, GUNS = "assets/sprites/props/", "assets/sprites/guns/"


class Pic:
    """Flat cel-shaded shapes over one thick ink outline."""
    def __init__(self, w, h, ink=2.4):
        self.w, self.h, self.ink = w, h, ink
        self.im = Image.new("RGBA", (w * SS, h * SS))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, col):
        self.d.polygon([(x * SS, y * SS) for x, y in pts], fill=col)

    def rect(self, x, y, w, h, col, r=0):
        self.d.rounded_rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], r * SS, fill=col)

    def oval(self, x, y, rx, ry, col):
        self.d.ellipse([(x - rx) * SS, (y - ry) * SS, (x + rx) * SS, (y + ry) * SS], fill=col)

    def line(self, pts, col, w=1.4):
        self.d.line([(x * SS, y * SS) for x, y in pts], fill=col, width=int(w * SS), joint="curve")

    def done(self):
        a = np.asarray(self.im)
        solid = a[..., 3] > 0
        out = np.zeros_like(a)
        out[ndimage.distance_transform_edt(~solid) < self.ink * SS] = INK
        out[solid] = a[solid]
        return Image.fromarray(out).resize((self.w, self.h), Image.LANCZOS)


def save(name, im):
    im.save(PROPS + name + ".png", optimize=True)


BRASS, BRASS_L, BRASS_D = (240, 172, 52), (255, 226, 130), (176, 104, 30)
COP, COP_L, COP_D = (206, 104, 56), (248, 168, 112), (140, 58, 34)
RED, RED_L, RED_D = (214, 32, 44), (255, 96, 92), (140, 14, 34)
DARK, DARK_L, DARK_D = (62, 54, 68), (104, 94, 112), (40, 33, 46)
WHITE, GREY = (240, 234, 238), (176, 168, 184)


def rounds():
    # rifle round, nose right
    p = Pic(64, 24)
    p.poly([(40, 7), (52, 8), (60, 12), (52, 16), (40, 17)], COP)
    p.poly([(40, 7), (52, 8), (58, 11), (40, 11)], COP_L)
    p.poly([(4, 4), (32, 4), (40, 7), (40, 17), (32, 20), (4, 20)], BRASS)
    p.poly([(4, 5), (32, 5), (40, 8), (40, 10), (4, 9)], BRASS_L)
    p.poly([(4, 16), (33, 16), (40, 14), (40, 17), (32, 20), (4, 20)], BRASS_D)
    p.rect(7, 4, 2, 16, BRASS_D)
    save("round_rifle", p.done())
    p = Pic(46, 24)
    p.poly([(2 + 2, 4), (28, 4), (28, 20), (4, 20)], BRASS)
    p.rect(4, 5, 24, 4, BRASS_L)
    p.rect(4, 16, 24, 4, BRASS_D)
    p.rect(7, 4, 2, 16, BRASS_D)
    p.poly([(28, 5), (36, 6), (42, 12), (36, 18), (28, 19)], COP)
    p.poly([(28, 6), (36, 7), (40, 11), (28, 10)], COP_L)
    save("round_small", p.done())
    for name, w in (("case_rifle", 40), ("case_small", 28)):
        p = Pic(w, 22)
        p.rect(4, 4, w - 8, 14, BRASS)
        p.rect(4, 5, w - 8, 3, BRASS_L)
        p.rect(4, 14, w - 8, 4, BRASS_D)
        p.rect(7, 4, 2, 14, BRASS_D)
        p.oval(w - 5, 11, 2.2, 6, (70, 36, 20))
        save(name, p.done())
    for name, full in (("shell", True), ("shell_case", False)):
        p = Pic(52, 28)
        p.rect(14, 4, 33, 20, RED, 2)
        p.rect(14, 6, 32, 4, RED_L)
        p.rect(14, 18, 33, 6, RED_D)
        for x in (22, 29, 36):
            p.line([(x, 5), (x, 23)], RED_D, 1.0)
        p.rect(4, 3, 13, 22, BRASS, 1)
        p.rect(6, 5, 11, 4, BRASS_L)
        p.rect(4, 19, 13, 6, BRASS_D)
        p.oval(46, 14, 3, 9.5, RED_D if full else (50, 8, 18))
        save(name, p.done())
    p = Pic(40, 30)
    p.rect(4, 5, 32, 20, DARK, 3)
    p.rect(10, 8, 20, 14, (232, 60, 255), 2)
    p.rect(12, 10, 16, 4, (255, 200, 255), 1)
    p.rect(4, 5, 6, 20, GREY, 2)
    p.rect(30, 5, 6, 20, GREY, 2)
    save("cell", p.done())


def pistol():
    """A chunky red and black handgun in the style of the other guns, in three layers."""
    W, H = 160, 118
    slide, body, mag = Pic(W, H, 3.2), Pic(W, H, 3.2), Pic(W, H, 3.0)
    s = slide
    s.poly([(14, 12), (122, 12), (130, 18), (130, 40), (14, 40)], DARK)
    s.poly([(14, 13), (122, 13), (128, 18), (14, 19)], DARK_L)
    s.rect(14, 34, 116, 6, DARK_D)
    s.poly([(88, 12), (122, 12), (130, 18), (130, 40), (78, 40)], RED)
    s.poly([(88, 13), (121, 13), (128, 18), (85, 19)], RED_L)
    s.poly([(80, 34), (130, 34), (130, 40), (78, 40)], RED_D)
    s.poly([(76, 12), (86, 12), (76, 40), (66, 40)], WHITE)
    for x in (20, 27, 34, 41):
        s.poly([(x, 16), (x + 3, 16), (x + 1, 36), (x - 2, 36)], DARK_D)
    s.rect(54, 17, 16, 9, (22, 16, 26), 1)
    s.poly([(16, 12), (20, 5), (28, 5), (28, 12)], DARK_D)
    s.poly([(112, 12), (116, 5), (122, 5), (122, 12)], (255, 150, 40))
    s.rect(130, 18, 16, 17, (246, 150, 40), 1)
    s.rect(130, 20, 16, 4, (255, 206, 110))
    s.rect(130, 30, 16, 5, (190, 90, 24))
    s.oval(146, 26.5, 3, 7.5, (60, 24, 16))
    b = body
    b.poly([(12, 40), (128, 40), (126, 54), (86, 56), (80, 76), (60, 78), (56, 56), (12, 50)], DARK)
    b.poly([(12, 40), (128, 40), (127, 45), (12, 45)], DARK_L)
    b.poly([(90, 47), (126, 47), (125, 54), (88, 55)], DARK_D)
    b.poly([(62, 56), (78, 56), (75, 70), (64, 71)], (0, 0, 0, 0))
    b.line([(70, 56), (72, 61), (69, 67)], (255, 150, 40), 3)
    b.poly([(18, 48), (57, 48), (47, 102), (10, 98)], RED)
    b.poly([(18, 50), (28, 50), (20, 98), (10, 97)], RED_L)
    b.poly([(46, 50), (57, 50), (47, 102), (37, 101)], RED_D)
    b.poly([(26, 60), (45, 60), (39, 90), (20, 88)], DARK_D)
    for k in range(4):
        b.line([(26 - k * 1.4, 66 + k * 6), (43 - k * 1.2, 67 + k * 6)], DARK_L, 1.4)
    m = mag
    m.poly([(17, 60), (45, 60), (38, 104), (9, 101)], DARK_L)
    m.poly([(34, 60), (45, 60), (38, 104), (28, 103)], DARK_D)
    for k in range(4):
        m.rect(22 - k * 1.3, 66 + k * 8, 13, 5, BRASS, 1)
    m.poly([(6, 99), (42, 103), (41, 111), (4, 107)], RED)
    b_im, s_im, m_im = b.done(), s.done(), m.done()
    b_im.save(GUNS + "pistol_body.png", optimize=True)
    s_im.save(GUNS + "pistol_slide.png", optimize=True)
    m_im.save(GUNS + "pistol_mag.png", optimize=True)
    whole = Image.alpha_composite(Image.alpha_composite(m_im, b_im), s_im)
    save("pistol", whole.rotate(-90, expand=True))            # muzzle down, as the other gun pictures
    whole.rotate(-90, expand=True).save("assets/sprites/hero/w_pistol.png", optimize=True)
    return {"mag": [0, 0], "slide": [0, 0]}, whole.size


def pickups():
    p = Pic(84, 72, 3)
    p.rect(26, 6, 32, 16, DARK, 5)
    p.rect(32, 12, 20, 12, (0, 0, 0, 0), 2)
    p.rect(6, 18, 72, 48, (236, 230, 236), 6)
    p.rect(6, 18, 72, 10, (255, 255, 255), 5)
    p.rect(6, 54, 72, 12, (178, 168, 186), 5)
    p.rect(35, 26, 14, 34, RED, 1)
    p.rect(25, 36, 34, 14, RED, 1)
    p.rect(35, 26, 14, 4, RED_L)
    p.rect(25, 36, 10, 4, RED_L)
    p.rect(6, 40, 8, 6, GREY)
    p.rect(70, 40, 8, 6, GREY)
    save("medkit", p.done())
    p = Pic(92, 74, 3)
    for i in range(6):
        x = 14 + i * 11
        p.poly([(x, 20), (x + 1, 10), (x + 4.5, 5), (x + 8, 10), (x + 9, 20)], COP)
        p.poly([(x + 1.5, 20), (x + 2.5, 11), (x + 4.5, 7), (x + 4.5, 20)], COP_L)
        p.rect(x, 18, 9, 14, BRASS)
        p.rect(x + 1, 18, 3, 14, BRASS_L)
    p.rect(6, 28, 80, 40, (78, 98, 52), 4)
    p.rect(6, 28, 80, 8, (124, 148, 78), 3)
    p.rect(6, 58, 80, 10, (50, 64, 36), 4)
    p.rect(12, 40, 68, 15, (232, 178, 44), 2)
    for i in range(3):
        x = 20 + i * 18
        p.poly([(x, 44), (x + 11, 44), (x + 16, 47.5), (x + 11, 51), (x, 51)], INK)
    save("ammo", p.done())
    p = Pic(40, 40, 2.6)
    p.oval(20, 20, 15, 15, (246, 178, 36))
    p.oval(20, 20, 10.5, 10.5, (255, 214, 84))
    p.poly([(20, 12), (26, 20), (20, 28), (14, 20)], (206, 122, 20))
    p.line([(10, 14), (15, 9)], (255, 250, 214), 2.4)
    save("coin", p.done())
    p = Pic(44, 56, 2.8)
    p.poly([(22, 5), (37, 18), (31, 44), (22, 51), (13, 44), (7, 18)], (48, 150, 255))
    p.poly([(22, 5), (7, 18), (15, 21)], (168, 226, 255))
    p.poly([(22, 5), (37, 18), (29, 21)], (104, 192, 255))
    p.poly([(22, 5), (15, 21), (29, 21)], (214, 244, 255))
    p.poly([(7, 18), (15, 21), (22, 51), (13, 44)], (86, 178, 255))
    p.poly([(37, 18), (29, 21), (22, 51), (31, 44)], (26, 92, 214))
    save("gem", p.done())
    p = Pic(56, 70, 3)
    p.oval(27, 44, 19, 21, (76, 122, 58))
    p.oval(22, 38, 10, 12, (122, 170, 84))
    p.poly([(12, 56), (43, 55), (38, 62), (27, 65), (17, 62)], (46, 78, 40))
    for y in (36, 46, 56):
        p.line([(9, y), (45, y)], (40, 66, 36), 1.8)
    for x in (18, 27, 36):
        p.line([(x, 25), (x, 64)], (40, 66, 36), 1.8)
    p.rect(19, 14, 16, 13, GREY, 2)
    p.poly([(33, 13), (50, 20), (52, 40), (47, 41), (44, 24), (31, 19)], RED)
    save("grenade", p.done())


def cut(im, poly):
    m = np.zeros(im.shape[:2], np.uint8)
    cv2.fillPoly(m, [np.array(poly, np.int32) * 8], 255, cv2.LINE_AA, 3)
    # the piece keeps its own ink outline: dark pixels just outside the polygon, except past its top edge
    y, x = np.mgrid[:im.shape[0], :im.shape[1]]
    (x0, y0), (x1, y1) = poly[0], poly[1]
    below = (x1 - x0) * (y - y0) - (y1 - y0) * (x - x0) > 0
    ring = ndimage.binary_dilation(m > 127, iterations=8) & (im[..., :3].max(2) < 62) & below
    m[ring] = 255
    piece = im.copy()
    piece[..., 3] = (im[..., 3].astype(int) * m // 255).astype(np.uint8)
    seam = (m > 127) & ndimage.binary_dilation((m <= 127) & (im[..., 3] > 60), iterations=3) & (im[..., 3] > 60)
    piece[seam, :3] = INK[:3]
    return piece, m


def guns():
    spec = json.load(open("assets/data/guns.json"))
    for gid, g in spec.items():
        if gid[0] == "_" or "art" in g:            # "art": cut by tools/import_art.py
            continue
        im = np.asarray(Image.open("assets/%s.png" % g["src"]).convert("RGBA").rotate(90, expand=True)).copy()
        for part in ("mag", "pump"):
            if part not in g:
                continue
            piece, m = cut(im, g[part])
            solid = im[..., 3] > 60
            inside = ndimage.binary_erosion(solid, iterations=9, border_value=0)
            Image.fromarray(piece).save(GUNS + "%s_%s.png" % (gid, part), optimize=True)
            gone = m > 127
            im[..., 3] = np.where(gone, 0, im[..., 3])
            # what the piece hid: a dark well, wherever the gun goes on behind it
            behind = gone & inside & ndimage.binary_dilation(~gone & solid, iterations=60 if part == "pump" or "spin" in g else 5)
            im[behind] = (36, 28, 40, 255)
            rim = gone & ~behind & ndimage.binary_dilation(~gone & (im[..., 3] > 60), iterations=3)
            im[rim] = INK
        if "spin" in g:                                         # the muzzle ring, flattened into a disc that can turn
            cx, cy, rx, ry = g["spin"]
            n = 96
            src = np.float32([[cx - rx, cy - ry], [cx + rx, cy - ry], [cx - rx, cy + ry]])
            t = cv2.getAffineTransform(src, np.float32([[0, 0], [n, 0], [0, n]]))
            disc = cv2.warpAffine(im, t, (n, n), flags=cv2.INTER_CUBIC)
            yy, xx = np.mgrid[:n, :n]
            d = np.hypot(xx - n / 2 + 0.5, yy - n / 2 + 0.5)
            disc[..., 3] = (np.clip(n / 2 - d, 0, 1) * 255).astype(np.uint8)
            disc[d > n / 2 - 4, :3] = INK[:3]
            Image.fromarray(disc).save(GUNS + gid + "_spin.png", optimize=True)
        Image.fromarray(im).save(GUNS + gid + "_body.png", optimize=True)


for d in (PROPS, GUNS):
    os.makedirs(d, exist_ok=True)
rounds()
pistol()
pickups()
guns()
