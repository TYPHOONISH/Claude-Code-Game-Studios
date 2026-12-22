"""Cuts the generated art sheets (design/art/sources/*.webp, prompts beside them) into game pictures.

Zombies -> assets/sprites/mutants/ (then run tools/make_rigs.py), guns in moving parts -> assets/sprites/guns/,
rounds and pickups -> assets/sprites/props/, icons -> assets/sprites/icons/, portraits -> assets/ui/avatars/, title screen -> assets/ui/title.jpg.
Run after tools/make_props.py:  python3 tools/import_art.py
"""
import os
import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

SRC, SPR = "design/art/sources/", "assets/sprites/"
INK = (14, 9, 16, 255)


def key(name, bg="g"):
    """Removes the flat green or magenta backdrop and its spill."""
    a = np.asarray(Image.open(SRC + name + ".webp").convert("RGB")).astype(float)
    k = a[..., 1] - np.maximum(a[..., 0], a[..., 2]) if bg == "g" else np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    hard = k > (120 if bg == "g" else 170)
    lab, n = ndimage.label(hard)
    size = ndimage.sum(hard, lab, range(1, n + 1))
    hard = np.isin(lab, [i + 1 for i, s in enumerate(size) if s > 25])
    near = ndimage.binary_dilation(hard, iterations=4)
    al = np.ones(k.shape)
    al[near] = np.clip(1 - (k[near] - 8) / 190, 0, 1)
    al[hard] = 0
    if bg == "g":
        a[..., 1] = np.where(near, np.minimum(a[..., 1], np.maximum(a[..., 0], a[..., 2])), a[..., 1])
    else:
        for c in (0, 2):
            a[..., c] = np.where(near, np.minimum(a[..., c], a[..., 1] + 18), a[..., c])
    e = near & ~hard
    a[e] = a[e] * 0.45 + 6
    return np.dstack([a, al * 255]).clip(0, 255).astype(np.uint8)


def trim(im):
    return im.crop(im.getchannel("A").point(lambda v: 255 * (v > 30)).getbbox())


def pieces(a):
    """Separate objects of a sheet, the biggest first."""
    lab, _ = ndimage.label(ndimage.binary_dilation(a[..., 3] > 40, iterations=3))
    out = []
    for i, s in enumerate(ndimage.find_objects(lab)):
        b = a[s].copy()
        b[lab[s] != i + 1] = 0
        if (b[..., 3] > 40).sum() > 400:
            out.append(trim(Image.fromarray(b)))
    return sorted(out, key=lambda p: -p.width * p.height)


def size(im, w, h):
    return im.convert("RGBa").resize((max(1, round(w)), max(1, round(h))), Image.LANCZOS).convert("RGBA")


def save(im, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)


def zombies():
    for n in ("builder", "runner", "butcher", "digger", "spitter", "boss"):
        a = key(n, "m" if n == "spitter" else "g")
        lab, k = ndimage.label(a[..., 3] > 40)
        s = ndimage.sum(a[..., 3] > 40, lab, range(1, k + 1))
        a[~np.isin(lab, [i + 1 for i, v in enumerate(s) if v > max(s) * 0.004])] = 0
        im = trim(Image.fromarray(a))
        im = size(im, im.width * 548 / im.height, 548)
        out = Image.new("RGBA", (im.width + 16, 560))
        out.paste(im, (8, 6))
        save(out, SPR + "mutants/%s.png" % n)


def gun(gid, sheet, width, mag, shop, h):
    """mag: scale, x, y of the magazine behind the body."""
    parts = pieces(key(sheet))
    k = width / parts[0].width
    body, m = Image.new("RGBA", (width, h)), Image.new("RGBA", (width, h))
    body.alpha_composite(size(parts[0], width, parts[0].height * k))
    p = size(parts[1], parts[1].width * k * mag[0], parts[1].height * k * mag[0])
    m.alpha_composite(p, (mag[1], mag[2]))
    save(body, SPR + "guns/%s_body.png" % gid)
    save(m, SPR + "guns/%s_mag.png" % gid)
    save(Image.alpha_composite(m, body).rotate(-90, expand=True), SPR + shop)
    return body, p


def guns():
    _, mag = gun("rifle", "g_rifle", 319, (0.85, 150, 62), "hero/w_rifle.png", 134)
    gun("plasma", "g_plasma", 319, (0.6, 150, 88), "weapons/plasma.png", 156)
    body, _ = gun("minigun", "g_minigun", 346, (0.7, 88, 84), "weapons/minigun.png", 172)
    a = np.asarray(body).copy()                    # the barrels half a step further round: shown in turn with the first
    strip = a[36:78, 204:314].copy()
    a[:] = 0
    a[36:78, 204:314] = np.roll(strip, 6, axis=0)
    save(Image.fromarray(a), SPR + "guns/minigun_turn.png")
    # pistol: the slide is the top of the picture, the magazine hides in the grip
    im = pieces(key("w_pistol"))[0]
    a = np.asarray(size(im, 160, 160 * im.height / im.width)).copy()
    h, w = a.shape[:2]
    y, x = np.mgrid[:h, :w]
    top = ((x < 143) & (y < 31)) | ((x < 150) & (y < 10))
    slide, body = a.copy(), a.copy()
    slide[~top] = 0
    slide[29:31][slide[29:31, :, 3] > 60] = INK
    body[top] = 0
    out = Image.fromarray(np.zeros_like(a))
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([12, 14, 146, 36], 3, fill=INK)
    d.rectangle([15, 17, 143, 28], fill=(74, 70, 92, 255))
    d.rectangle([15, 17, 143, 20], fill=(118, 114, 140, 255))
    out.alpha_composite(Image.fromarray(body))
    m = Image.new("RGBA", (w, h))
    m.alpha_composite(size(mag, 22, 46).rotate(-14, expand=True, resample=Image.BICUBIC), (6, 36))
    for n, p in (("body", out), ("slide", Image.fromarray(slide)), ("mag", m)):
        save(p, SPR + "guns/pistol_%s.png" % n)
    for p in ("props/pistol.png", "hero/w_pistol.png"):
        save(Image.fromarray(a).rotate(-90, expand=True), SPR + p)


def grid(name, cols, rows):
    a = key(name)
    h, w = a.shape[:2]
    lab, n = ndimage.label(ndimage.binary_dilation(a[..., 3] > 40, iterations=2))
    cells = {}
    for i, (cy, cx) in enumerate(ndimage.center_of_mass(lab > 0, lab, range(1, n + 1))):
        c = (int(cy * rows / h), int(cx * cols / w))
        cells.setdefault(c, np.zeros(lab.shape, bool))
        cells[c] |= lab == i + 1
    return [[trim(Image.fromarray(np.where(cells[(r, c)][..., None], a, 0).astype(np.uint8))) for c in range(cols)] for r in range(rows)]


def fit(im, w, h):
    k = min(w / im.width, h / im.height)
    p = size(im, im.width * k, im.height * k)
    out = Image.new("RGBA", (w, h))
    out.alpha_composite(p, ((w - p.width) // 2, (h - p.height) // 2))
    return out


def icons():
    g = grid("props", 4, 4)
    names = [["coin", "gem", "medkit", "ammo"], ["round_rifle", "round_small", "shell", "cell"], ["case_rifle", "case_small", "shell_case", "grenade"], [None, "heart", "star", "skull"]]
    box = {"coin": (40, 40), "gem": (56, 60), "medkit": (84, 80), "ammo": (92, 86), "round_rifle": (72, 26), "round_small": (50, 26), "shell": (58, 28),
           "cell": (58, 26), "case_rifle": (48, 20), "case_small": (32, 21), "shell_case": (56, 28), "grenade": (62, 76)}
    for r in range(4):
        for c in range(4):
            n = names[r][c]
            if n is None:
                continue
            if n in box:
                save(fit(g[r][c], *box[n]), SPR + "props/%s.png" % n)
            if n in ("coin", "gem", "medkit", "heart", "star", "skull"):
                save(fit(g[r][c], 112, 112), SPR + "icons/%s.png" % n)
    g = grid("perks", 4, 4)
    names = [["damage", "rate", "maxhp", "speed"], ["pierce", "vampire", "coins", "combo"], ["mags", "dash", "gear", "lock"], ["play", "pause", "wrench", "cup"]]
    for r in range(4):
        for c in range(4):
            save(fit(g[r][c], 128, 128), SPR + "icons/%s.png" % names[r][c])


def avatars():
    im = Image.open(SRC + "avatars.webp").convert("RGB")
    s = im.width / 4
    for i, n in enumerate(("hero", "hero_neon", "hero_toxic", "hero_gold", "builder", "digger", "spitter", "boss")):
        x, y = i % 4 * s, i // 4 * s
        save(im.crop((round(x + 10), round(y + 10), round(x + s - 10), round(y + s - 10))).resize((192, 192), Image.LANCZOS), "assets/ui/avatars/%s.png" % n)


def title():
    a = np.asarray(Image.open(SRC + "title.webp").convert("RGB").resize((1280, 720), Image.LANCZOS)).copy()
    # the version is drawn by the game: painted, it showed up mirrored on wide phones
    box = a[665:710, 1195:1272]
    text = ndimage.binary_dilation(box.min(2) > 105, iterations=6)
    a[665:710, 1195:1272] = cv2.inpaint(box, text.astype(np.uint8), 5, cv2.INPAINT_TELEA)
    Image.fromarray(a).save("assets/ui/title.jpg", quality=94, subsampling=0)


if __name__ == "__main__":
    zombies()
    guns()
    icons()
    avatars()
    title()
