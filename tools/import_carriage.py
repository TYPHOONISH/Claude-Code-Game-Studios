"""The inside of the metro train (src/train_car.gd): cuts the generated sheets into the pictures of the place `carriage`.

Sources: design/art/sources/c3_<wall|floor|seats|backs|end|bits|exit>.webp, things on flat magenta.
Run from the project root: python3 tools/import_carriage.py
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_world as W  # noqa: E402
from import_art import key, pieces_at, trim  # noqa: E402

NAMES = {"seats": ["b0", "b1", "b2"], "backs": ["f0", "f1", "f2"], "bits": ["strap", "leaf", "p0", "p1", "p2"]}
TALL = {"b0": 420, "b1": 420, "b2": 470, "f0": 420, "f1": 470, "f2": 420, "strap": 240, "leaf": 560, "p0": 300, "p1": 320, "p2": 360}


def cut(name):
    """The sheet without its magenta, and without the pink that shines through thin things: nothing here is purple."""
    a = key(name, "m").astype(float)
    pink = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    bad = pink > 22
    a[..., 3] = np.where(bad, a[..., 3] * np.clip(1 - (pink - 22) / 90, 0, 1), a[..., 3])
    a[..., 0] = np.where(bad, np.minimum(a[..., 0], a[..., 1] + 24), a[..., 0])
    a[..., 2] = np.minimum(a[..., 2], a[..., 1] + 12)
    return a.astype(np.uint8)


def sized(im, h):
    return im.resize((round(im.width * h / im.height), h), Image.LANCZOS)


def portal(end, rail, pole):
    """The side of a gangway: the rubber doorway of the end wall with its opening made three units wide, a railing across it."""
    k = 1120 / end.height                                       # 200 px are one unit of the world
    end = end.resize((round(end.width * k), 1120), Image.LANCZOS)
    w = end.width
    at = lambda a, b: end.crop((round(a * w), 0, round(b * w), 1120))
    left, right, mid, bit = at(0.19, 0.343), at(0.657, 0.81), at(0.372, 0.628), at(0.3625, 0.3765)
    out = Image.new("RGBA", (left.width + 600 + right.width, 1120))
    x = left.width
    for i in range(600 // bit.width + 1):                        # the lintel goes on, every second piece mirrored
        out.paste(bit if i % 2 else bit.transpose(Image.FLIP_LEFT_RIGHT), (x + i * bit.width, 0))
    out.paste(mid, (x + 300 - mid.width // 2, 0))
    out.paste(left, (0, 0))
    out.paste(right, (x + 600, 0))
    bars = Image.new("RGBA", out.size)
    for px in (0.0, 0.34, 0.66, 1.0):
        q = pole.resize((26, 235), Image.LANCZOS)
        bars.alpha_composite(q, (round(x + px * 574), 1120 - 235))
    for y in (900, 985):
        bars.alpha_composite(rail.resize((600, 30), Image.LANCZOS), (x, y))
    bars.alpha_composite(out)
    return bars


def main():
    wall = cut("c3_wall")
    lit = np.where(wall[..., :3].max(2).max(1) > 60)[0]          # the black bands above and below go
    W.put(Image.fromarray(wall[lit[0] + 2:lit[-1] - 1]), "carriage_wall")
    W.put(Image.open("design/art/sources/c3_floor.webp").convert("RGB").resize((768, 768), Image.LANCZOS), "carriage_floor")
    for sheet, names in NAMES.items():
        found = sorted((p for p in pieces_at(cut("c3_" + sheet), 6) if p[0].height > 90), key=lambda p: p[1])
        assert len(found) == len(names), (sheet, len(found))
        for (im, *_), name in zip(found, names):
            if sheet == "backs":                                 # they are drawn dark, and the car is dark, too
                a = np.asarray(im).astype(float)
                a[..., :3] = 255 * np.clip(a[..., :3] / 255 * 1.12, 0, 1) ** 0.68
                im = Image.fromarray(a.astype(np.uint8))
            if name in ("f1", "b2"):
                continue
            W.put(sized(trim(im), TALL[name]), "carriage_" + name)
            if name == "leaf":
                sized(trim(im), 116).save("assets/sprites/stage/door.png")      # the end of the way on the bar of the fight
    end = Image.fromarray(cut("c3_end"))
    seat = sorted((p for p in pieces_at(cut("c3_seats"), 6) if p[0].height > 90), key=lambda p: p[1])[2][0]
    pole = trim(seat).crop((round(trim(seat).width * 0.86), 0, trim(seat).width, trim(seat).height))
    pole = pole.crop((0, 0, pole.width, round(pole.height * 0.24)))
    pole = trim(pole)
    back = trim(sorted((p for p in pieces_at(cut("c3_backs"), 6) if p[0].height > 90), key=lambda p: p[1])[0][0])
    rail = trim(back.crop((round(back.width * 0.24), 0, round(back.width * 0.76), round(back.height * 0.055))))
    W.put(pole.resize((40, 640), Image.LANCZOS), "carriage_pole")
    W.put(portal(end, rail, pole), "carriage_gang")
    w, h = end.size
    W.put(end.crop((round(0.29 * w), round(0.4 * h), round(0.335 * w), round(0.9 * h))).convert("RGB").resize((64, 512), Image.LANCZOS), "carriage_rubber")
    W.put(end.crop((round(0.075 * w), round(0.212 * h), round(0.32 * w), round(0.243 * h))).convert("RGB").resize((512, 64), Image.LANCZOS), "carriage_stripe")
    door = cut("c3_exit")                                   # what is cut out inside the frame is the warm haze of the station
    lab, _ = ndimage.label(door[..., 3] < 250)
    outside = np.isin(lab, [i for i in np.unique(lab[0]) if i])
    h, w = lab.shape
    v = np.linspace(0, 1, h)[:, None, None]
    haze = np.array([214, 150, 74]) * (1 - v) + np.array([40, 24, 14]) * v
    a = door[..., 3:4] / 255.0
    rgb = np.where(outside[..., None], door[..., :3], door[..., :3] * a + haze * (1 - a))
    full = np.dstack([rgb, np.where(outside, door[..., 3], 255)]).astype(np.uint8)
    W.put(sized(trim(Image.fromarray(full)), 860), "carriage_exit")
    drawn()


def drawn():
    """The second drawing of the seats and of the passage between two cars takes the place of the first."""
    for sheet, names, high in (("d_seats", ["b0", "b1"], 420), ("d_front", ["f0", "f2"], 420), ("d_side", ["p0", "p1"], 320)):
        found = sorted((p for p in pieces_at(cut(sheet), 6) if p[0].height > 90), key=lambda p: p[1])
        assert len(found) == 2, (sheet, len(found))
        for (im, *_), name in zip(found, names):
            if sheet != "d_side":
                a = np.asarray(im).astype(float)
                a[..., :3] = 255 * np.clip(a[..., :3] / 255 * 1.12, 0, 1) ** (0.72 if sheet == "d_front" else 0.9)
                im = Image.fromarray(a.astype(np.uint8))
            W.put(sized(trim(im), high), "carriage_" + name)
    W.put(Image.fromarray(cut("d_gang")).resize((1023, 1120), Image.LANCZOS), "carriage_gang")


if __name__ == "__main__":
    drawn() if "drawn" in sys.argv else main()
