"""Cuts the user's weapon pictures (white background) into in-hand sprites.

Usage: python3 tools/make_weapon_art.py   (paths below point at the downloaded Drive files)
Each picture is cropped, rotated so the barrel points down (the hero's arm frame), scaled to
a length in hero-source pixels and saved with its grip point; weapons.json records the sizes.
"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

D = "/root/.claude/projects/-home-user-Claude-Code-Game-Studios/f5568d57-7aec-5e42-956d-f598290726ea/tool-results/mcp-Google_Drive-blob-"
SC = 0.36   # hero source scale used by parts.json
RES = 1.5   # texture resolution multiplier over SC
# id: (file, length in source px, grip point in the art (px, before cropping), hero-dir name or None)
SPEC = {
    "rifle":        (D + "1797110499637-0qx5i3.png", 590, (540, 650), "hero"),
    "shotgun":      (D + "1797110501042-241hwa.png", 560, (440, 560), "hero"),
    "katana":       (D + "1797110501846-xxo0lq.png", 600, (320, 350), "hero"),
    "plasma":       (D + "1797110501372-q5dku1.png", 590, (430, 560), "weapons"),
    "minigun":      (D + "1797110500363-bignuk.png", 640, (520, 620), "weapons"),
    "minigun_octo": (D + "1797110492878-l58z0c.png", 640, (520, 620), "weapons"),
    "katana_wave":  (D + "1797110508876-bwsit2.png", 600, (320, 350), "weapons"),
}
# Skins from the CONCEPT ART folder: grip placed at the same fraction of the picture as the base weapon.
SKINS = {
    "rifle_kraken":   ("1796984930204-7i69ul.png", "rifle"),
    "shotgun_kitty":    ("1796984930822-9esvts.png", "rifle"),
    "plasma_abyss":   ("1796984931529-jeipbu.png", "plasma"),
    "shotgun_bolt":   ("1796984932350-mqp2wr.png", "shotgun"),
    "katana_abyss":   ("1796984932791-by3176.png", "katana"),
}


def cut(path):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(int)
    light = (a.min(axis=2) > 225)
    lab, n = ndimage.label(light)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    alpha = ndimage.binary_opening(alpha > 0, iterations=1).astype(np.uint8) * 255
    out = im.convert("RGBA")
    out.putalpha(Image.fromarray(alpha))
    return out


def _skin_spec(f, base):
    bf, blen, bgrip, _ = SPEC[base]
    bb = cut(bf).getbbox()
    fx, fy = (bgrip[0] - bb[0]) / (bb[2] - bb[0]), (bgrip[1] - bb[1]) / (bb[3] - bb[1])
    nb = cut(D + f).getbbox()
    return (D + f, blen, (round(nb[0] + fx * (nb[2] - nb[0])), round(nb[1] + fy * (nb[3] - nb[1]))), "weapons")


for sid, (f, base) in SKINS.items():
    SPEC[sid] = _skin_spec(f, base)

meta = {}
for wid, (f, length, grip, where) in SPEC.items():
    im = cut(f)
    box = im.getbbox()
    im = im.crop(box)
    gx, gy = grip[0] - box[0], grip[1] - box[1]
    W, H = im.size
    im = im.rotate(-90, expand=True)            # barrel to the right -> barrel down
    ngx, ngy = H - gy, gx                       # grip after the clockwise turn
    s = length / W                              # source px per art px
    tw, th = int(round(H * s * SC * RES)), int(round(W * s * SC * RES))
    im = im.resize((tw, th), Image.LANCZOS)
    d = "assets/sprites/hero/w_" if where == "hero" else "assets/sprites/weapons/"
    im.save(d + wid + ".png")
    meta[wid] = {"w": round(H * s), "h": round(length), "res": RES, "grip": [round(ngx * s), round(ngy * s)]}
json.dump({k: v for k, v in meta.items()}, open("assets/sprites/weapons/weapons.json", "w"), indent=1)
print(json.dumps(meta))
