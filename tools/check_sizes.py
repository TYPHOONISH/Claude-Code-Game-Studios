#!/usr/bin/env python3
"""Does every picture of a character show it in the same size? Finds the same details (face, clothes, shoes) on two pictures
and measures how much bigger they are on one than on the other, in pixels of the game. 1.00 = the same size.
usage: python3 tools/check_sizes.py [enemies|hero] [kind ...] [--fix]     --fix writes design/art/sources/enemy_sizes.json for make_enemies.py"""
import json, os, sys
from multiprocessing import Pool

import cv2
import numpy as np
from PIL import Image

sift = cv2.SIFT_create(contrastThreshold=0.015)


def load(path, rect):
    im = Image.open(path).convert("RGBA")
    x, y, w, h = rect
    p = im.crop((x, y, x + w, y + h))
    q = Image.new("RGBA", (w + 24, h + 24), (128, 128, 128, 255))
    q.alpha_composite(p, (12, 12))
    g = np.asarray(q.convert("L").resize((q.width * 2, q.height * 2), Image.LANCZOS))
    m = np.pad(np.asarray(p)[..., 3] > 60, 12).astype(np.uint8) * 255
    return sift.detectAndCompute(g, cv2.resize(m, (g.shape[1], g.shape[0])))


def ratio(a, b):
    """How many times bigger b is than a, and on how many details that rests."""
    if a[1] is None or b[1] is None or len(a[0]) < 4 or len(b[0]) < 4:
        return None, 0
    good = [m for m, n in (q for q in cv2.BFMatcher().knnMatch(a[1], b[1], k=2) if len(q) == 2) if m.distance < 0.78 * n.distance]
    if len(good) < 5:
        return None, len(good)
    p = np.float32([a[0][m.queryIdx].pt for m in good])
    q = np.float32([b[0][m.trainIdx].pt for m in good])
    M, ok = cv2.estimateAffinePartial2D(p, q, method=cv2.RANSAC, ransacReprojThreshold=5)
    if M is None or ok.sum() < 5:
        return None, 0
    r = float(np.hypot(M[0, 0], M[1, 0]))
    return (r, int(ok.sum())) if 0.4 < r < 2.2 else (None, 0)


def ref_report(name, ref, frames):
    line, bad, got = [], [], {}
    for label, f in frames:
        r, n = max((ratio(x, f) for x in ref), key=lambda v: v[1])
        if r:
            got[label] = (r, n)
        line.append("%s %s" % (label, "%.2f(%d)" % (r, n) if r else "-"))
        if r and n >= 7 and abs(r - 1) > 0.07:
            bad.append("%s %.2f" % (label, r))
    got["text"] = ("%-10s %s%s" % (name, "  ".join(line), "   << " + ", ".join(bad) if bad else ""))
    return got


FIX = "design/art/sources/enemy_sizes.json"
args = [a for a in sys.argv[1:] if a != "--fix"]
what = args[0] if args else "enemies"


def enemy(k):
    c = json.load(open("assets/data/cast_enemies.json"))[k]
    P = "assets/sprites/cast/enemies/%s_%s.png"
    ref = [load(P % (k, "act"), c["act"][0]["rect"])]
    fr = [(s + str(i), load(P % (k, s), f["rect"])) for s in ("act", "walk", "torn", "bits", "parts") if s in c for i, f in enumerate(c[s])]
    ref += [f for l, f in fr if l == "walk0"]
    return k, ref_report(k, ref, fr)


def out(*a):
    print(ref_report(*a)["text"])


if __name__ == "__main__" and what == "enemies":
    d = json.load(open("assets/data/cast_enemies.json"))
    kinds = [k for k, c in d.items() if isinstance(c, dict) and "act" in c and (len(args) < 2 or k in args[1:])]
    cv2.setNumThreads(1)
    with Pool(4) as pool:
        for k, got in pool.imap(enemy, kinds):
            print(got.pop("text"))
            if "--fix" not in sys.argv:
                continue
            old = json.load(open(FIX)) if os.path.exists(FIX) else {}
            mine = old.setdefault(k, {})
            for l, (r, n) in got.items():                    # sure ones only; heads turn, so small differences are no error
                if l[:3] in ("act", "tor") and n >= 14 and abs(r - 1) > 0.03:
                    mine[l] = round(min(1.35, max(0.75, mine.get(l, 1.0) * r)), 3)
            for s in ("bits", "parts"):                      # loose pieces: each its own, the others by the middle one
                v = {l: (r * mine.get(l, mine.get(s, 1.0))) for l, (r, n) in got.items() if l.startswith(s) and n >= 14}
                if v:
                    mid = float(np.median(list(v.values())))
                    mine[s] = round(mid, 3)
                    for l, r in v.items():
                        mine[l] = round(min(mid * 1.25, max(mid * 0.8, r)), 3)
            json.dump(old, open(FIX, "w"), indent=1)
elif __name__ == "__main__":
    for look in [l for l in ("hunter", "kraken", "fire", "moss", "frost", "volt", "shogun", "lisa", "mefody", "grom", "yuki") if (len(args) < 2 or l in args[1:]) and os.path.exists("assets/data/cast_%s.json" % l)]:
        c = json.load(open("assets/data/cast_%s.json" % look))["sheets"]
        P = "assets/sprites/cast/" + look + "/%s.png"
        ref = [load(P % "rifle", c["rifle"][i]["rect"]) for i in (0, 1)]
        low = [load(P % "legs", c["legs"][i]["rect"]) for i in (0, 2)]
        out(look, ref, [(s + str(i), load(P % s, c[s][i]["rect"])) for s in c if s not in ("legs", "stand") for i in (0, 1, 3)])
        out(look + "/legs", low, [(s + str(i), load(P % s, f["rect"])) for s in ("legs", "stand") for i, f in enumerate(c[s])])
