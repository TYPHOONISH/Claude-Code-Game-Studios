#!/usr/bin/env python3
"""Rounded frames, buttons and medallions of the interface, drawn from formulas at twice the size they are shown.

Every picture is a nine-patch: a rounded box with PAD px of soft shadow or glow round it. The sizes here and the
corner sizes in src/ui_layer.gd (SMOOTH) belong together. Usage: python3 tools/make_frames.py"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets/ui/frames/")
K = 2            # px of the picture per unit of the 1280x720 screen
SS = 3           # oversampling
PAD = 10


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)])


class Box:
    """A picture of w x h units that grows layer by layer."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        n = K * SS
        y, x = np.mgrid[0:(h + 2 * PAD) * n, 0:(w + 2 * PAD) * n]
        self.x, self.y = (x + 0.5) / n - PAD, (y + 0.5) / n - PAD
        self.c = np.zeros(self.x.shape + (3,))
        self.a = np.zeros(self.x.shape)

    def dist(self, inset, r, top=0.0, bottom=0.0):
        """Signed distance to a rounded box `inset` units inside the picture (negative inside)."""
        x0, x1, y0, y1 = inset, self.w - inset, inset + top, self.h - inset - bottom
        r = min(r, (x1 - x0) / 2, (y1 - y0) / 2)
        qx = np.abs(self.x - (x0 + x1) / 2) - (x1 - x0) / 2 + r
        qy = np.abs(self.y - (y0 + y1) / 2) - (y1 - y0) / 2 + r
        return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r

    def put(self, mask, col, alpha=1.0):
        m = np.clip(mask, 0, 1) * alpha
        col = col if isinstance(col, np.ndarray) and col.ndim == 3 else np.broadcast_to(col, self.c.shape)
        out = m + self.a * (1 - m)
        self.c = np.where(out[..., None] > 0, (col * m[..., None] + self.c * (self.a * (1 - m))[..., None]) / np.maximum(out, 1e-6)[..., None], 0)
        self.a = out

    def fill(self, d, top, bottom=None, alpha=1.0):
        t = np.clip(self.y / self.h, 0, 1)[..., None]
        self.put(np.clip(0.5 - d * K * SS, 0, 1), rgb(top) * (1 - t) + rgb(bottom or top) * t, alpha)

    def soft(self, d, col, reach, alpha):
        self.put(np.clip(1 - d / reach, 0, 1) ** 2, rgb(col), alpha)

    def save(self, name):
        im = Image.fromarray((np.dstack([self.c, self.a]).clip(0, 1) * 255).astype(np.uint8))
        im = im.convert("RGBa").resize((im.width // SS, im.height // SS), Image.BOX).convert("RGBA")
        im.save(OUT + name + ".png")


INK = "#0b0618"


def button(name, top, bottom, lip, shine):
    b = Box(84, 76)
    b.soft(b.dist(1, 30, 4, -4), "#000000", 9, 0.45)
    b.fill(b.dist(0, 30), INK)
    b.fill(b.dist(3.5, 27), lip)                               # the thick lower edge
    face = b.dist(3.5, 26, 0, 7)
    b.fill(face, top, bottom)
    b.put(np.clip(0.5 - np.abs(face + 1.6) * 2.4 + 0.9, 0, 1) * np.clip(1.15 - b.y / 40, 0, 1), rgb(shine), 0.85)
    gloss = b.dist(9, 19, 0, 34)
    b.put(np.clip(0.5 - gloss * 3, 0, 1) * np.clip(1 - b.y / 36, 0.1, 1), rgb("#ffffff"), 0.30)
    b.save(name)


def panel(name, w, r, top, bottom, rim_top, rim_bottom, glow=None, alpha=0.95, rim=3.2):
    b = Box(w, w)
    if glow:
        b.soft(b.dist(0, r), glow, 10, 0.75)
    else:
        b.soft(b.dist(1, r, 3, -3), "#000000", 9, 0.5)
    b.fill(b.dist(0, r), INK)
    b.fill(b.dist(2.6, r - 2.6), rim_top, rim_bottom)
    b.fill(b.dist(2.6 + rim, r - 2.6 - rim), INK)
    d = b.dist(4.4 + rim, r - 4.4 - rim)
    b.a = np.where(d < 0, 0, b.a) if alpha < 1 else b.a
    b.fill(d, top, bottom, alpha)
    b.put(np.clip(1 + d / 14, 0, 1) ** 2 * (d < 0), rgb(rim_top), 0.16)     # light that falls inside from the rim
    b.put(np.clip(0.5 - np.abs(b.dist(2.6 + rim * 0.35, r - 3.6)) * 2.2, 0, 1) * np.clip(1.1 - b.y / (w * 0.5), 0, 1), rgb("#ffffff"), 0.45)
    b.save(name)


def bar():
    b = Box(60, 44)
    b.soft(b.dist(1, 21, 2, -2), "#000000", 8, 0.45)
    b.fill(b.dist(0, 22), INK)
    b.fill(b.dist(2.5, 19), "#a99be8", "#4c3f8f")
    b.fill(b.dist(5.5, 16), INK)
    b.a *= np.clip(b.dist(7, 15) * K * SS + 0.5, 0, 1)             # hollow: the game fills it from behind
    b.save("bar")


def disc(name, top, bottom, rim_top, rim_bottom, glow=None):
    b = Box(120, 120)
    if glow:
        b.soft(b.dist(0, 60), glow, 10, 0.6)
    else:
        b.soft(b.dist(1, 60, 4, -4), "#000000", 9, 0.5)
    b.fill(b.dist(0, 60), INK)
    b.fill(b.dist(3, 57), rim_top, rim_bottom)
    b.put(np.clip(0.5 - np.abs(b.dist(5, 55)) * 1.6, 0, 1) * np.clip(1.1 - b.y / 60, 0, 1), rgb("#ffffff"), 0.6)
    b.fill(b.dist(9.5, 50), INK)
    d = b.dist(12, 48)
    b.fill(d, top, bottom)
    r = np.hypot((b.x - 60) / 40, (b.y - 34) / 21)
    b.put(np.clip(1.1 - r, 0, 1) * (d < -2), rgb("#ffffff"), 0.28)
    b.put(np.clip(1 + d / 9, 0, 1) ** 2 * (d < 0) * np.clip(b.y / 70 - 0.7, 0, 1), rgb("#ffffff"), 0.28)
    b.save(name)


if __name__ == "__main__":
    button("gold", "#ffd23e", "#ff9412", "#a84a06", "#fff3b0")
    button("red", "#ff5a68", "#d8163c", "#780823", "#ffc0c0")
    button("violet", "#a06bff", "#6433dc", "#331184", "#ddc8ff")
    button("grey", "#6a5fa6", "#443a7c", "#231b4c", "#beb4f0")
    panel("panel", 120, 40, "#2c2259", "#150e30", "#b7a3ff", "#5a43b8", None, 0.94, 4.0)
    panel("slot", 90, 28, "#33286a", "#1a1240", "#8f7fd8", "#43358a", None, 0.95)
    panel("slot_on", 90, 28, "#4a2f6e", "#24143f", "#ffe07a", "#ff9a1e", "#ffae2b", 0.97, 4.0)
    bar()
    disc("ring", "#3c3078", "#1b1342", "#b7a3ff", "#4f3ca4")
    disc("disc_gold", "#ffcf3a", "#f0820c", "#fff0a8", "#b85a08")
    disc("disc_red", "#ff6a74", "#c9123a", "#ffc7c2", "#7d0b28")
    disc("disc_violet", "#a878ff", "#5a2bd0", "#e2d2ff", "#37168c")
    disc("disc_teal", "#3fe0cf", "#0d8794", "#c4fff2", "#0a4a5c")
    disc("disc_blue", "#5cb6ff", "#1f5fd8", "#cfeaff", "#143a8a")
    disc("disc_green", "#8be04a", "#2f9a2c", "#e2ffb8", "#1a5a1c")
    disc("disc_pink", "#ff7fc8", "#c92a8e", "#ffd6ee", "#74104e")
