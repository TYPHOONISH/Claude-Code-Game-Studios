#!/usr/bin/env python3
"""The weapons of the showroom as real bodies, made in Blender (pip install bpy numpy scipy scikit-image pillow).
From the side picture assets/ui/art/<id>.webp every part gets its own thickness: barrels and grips are round, receivers
are boxes with bevelled edges, blades are ground to an edge, the guard of a sword is a disc across the blade, muzzles are
drilled and every painted plate swells a little out of the black lines round it. Blender smooths the body, thins it out,
shades its hollows and writes assets/models/guns/<id>.glb; assets/models/guns/<id>.png is the paint without the black
outer line (src/solid.gd lays it on both sides). usage: python3 tools/make_guns3d.py [paint] [id...]"""
import glob, json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from skimage import measure
import bpy

OUT = "assets/models/guns/"
W = 440                                      # columns of the grid
FACES = 11000
THICK = {"pistol": .062, "pistol_ice": .058, "minigun": .085, "minigun_octo": .095, "minigun_shark": .085}   # half of the body, parts of the length
ROUND = {"minigun": [(.46, 1.01, None)], "minigun_octo": [(.72, 1.01, None)], "minigun_shark": [(.87, 1.01, None)], "flamer": [(.80, 1.01, None)], "tesla": [(.62, .80, None)]}   # columns that turn like a tube
HOLES = {"minigun": 6, "minigun_octo": 0, "minigun_shark": 0, "rifle_gold": 0, "tesla": 0}   # muzzles: 1 by default, 6 in a ring
GATLING = {"minigun_octo": (.885, .60), "minigun_shark": (.885, .74)}   # six real barrels: where the painted ones are cut off, where the real ones begin
GLOW = {"shotgun_moss": "#5dff2a", "plasma": "#ff3cff", "plasma_abyss": "#30e8ff", "minigun_octo": "#30f0ff", "minigun_shark": "#ff9a2a", "pistol_ice": "#7fe8ff", "tesla": "#38e8ff", "shotgun_bolt": "#ffe23a", "katana_abyss": "#c050ff"}   # what shines on the paint
RING = .245                                  # the lower edge of the muzzle ring of the octopus, parts of the length
BLADE = {"katana": (.27, .37), "katana_abyss": (.22, .365), "katana_blood": (.265, .335), "katana_wave": (.22, .345)}   # the guard, where the blade begins


def heights(n, a, rgb):
    """Half thickness at every point of the picture (lengths in parts of the width) and the distance to the outline."""
    h, w = a.shape
    d = nd.distance_transform_edt(np.pad(a, 1))[1:-1, 1:-1] / w
    local = np.zeros_like(d)                 # the radius of the biggest disc round a point that still fits
    for r in np.linspace(.004, d.max(), 26):
        core = d >= r
        if core.any():
            local[(nd.distance_transform_edt(~core) / w <= r) & a] = r
    local = np.maximum(local, d)
    local = np.where(a, nd.gaussian_filter(local, 1.2), 0)
    cap = THICK.get(n, .05)
    full = np.minimum(local * 1.05, cap)
    t = np.clip(d / np.maximum(np.where(local < cap * .8, local, .02), 1e-4), 0, 1)
    p = np.where(local < cap * .8, 2.0, 2.6)
    z = full * (1 - (1 - t) ** p) ** (1 / p)
    x = np.arange(w) / w
    ys = np.arange(h)[:, None] / w
    for x0, x1, _ in ROUND.get(n, []):
        for c in np.where((x >= x0) & (x < x1))[0]:
            col = np.where(a[:, c])[0]
            if len(col):
                lab, k = nd.label(a[:, c])
                big = max(range(1, k + 1), key=lambda i: (lab == i).sum())
                q = np.where(lab == big)[0]
                if n == "minigun_octo" and .74 < x[c] < .84:      # the anchor hangs from the ring: thin, not a part of the tube
                    low = int(RING * w)
                    z[low:, c] = np.minimum(z[low:, c], .012)
                    q = q[q < low]
                r = len(q) / 2 / w
                z[q, c] = np.sqrt(np.maximum(0, r * r - (q / w - (q[0] + q[-1]) / 2 / w) ** 2))
    if n in BLADE:
        g0, g1 = BLADE[n]
        for c in range(w):
            q = np.where(a[:, c])[0]
            if not len(q):
                continue
            mid, r = (q[0] + q[-1]) / 2 / w, len(q) / 2 / w
            if x[c] > g1:                    # a wedge: thick near the back, sharp below
                u = (q - q[0]) / max(1, len(q) - 1)
                z[q, c] = .0135 * np.clip(np.minimum(u / .22, (1 - u) / .78), 0, 1) ** .85 * min(1, r / .02)
            elif g0 < x[c] <= g1 and r > .034:
                z[q, c] = np.sqrt(np.maximum(0, r * r - (q / w - mid) ** 2)) * .8
    # the painted plates swell between their black lines
    ink = (rgb.max(2) < 62) & a
    cell = nd.distance_transform_edt(~ink & a) / w
    z = z + np.where(z > .008, .0075 * np.sqrt(np.clip(cell / .02, 0, 1)) - .0035, 0) * np.clip(d / .012, 0, 1)
    return nd.gaussian_filter(np.maximum(z, 0), .7), d


def body(n, a, z, d):
    """Points and faces of the body."""
    h, w = a.shape
    out = nd.distance_transform_edt(~np.pad(a, 6)) / w
    pad = lambda m: np.pad(m, 6)
    flat = np.where(pad(a), pad(d), -out)
    step = 1.0 / w
    k = int(z.max() / step) + 5
    zs = np.arange(-k, k + 1) * step
    f = np.minimum(pad(z)[:, :, None] - np.abs(zs), flat[:, :, None] * 1.6)
    H, X = f.shape[:2]
    holes = []
    many = HOLES.get(n, 0 if n in BLADE else 1)
    if many:
        c = X - 7 - int(.012 * w)
        lab, m = nd.label(pad(a)[:, c])
        for i in range(1, m + 1):
            q = np.where(lab == i)[0]
            if len(q) * step < .02:
                continue
            y0, r = q.mean(), len(q) / 2
            holes += [(y0, 0, r * .64)] if many == 1 else [(y0 + r * .6 * np.sin(t), r * .6 * np.cos(t), r * .24) for t in np.arange(6) * np.pi / 3]
            if many > 1:
                holes.append((y0, 0, r * .16))
        yy, zz = np.arange(H)[:, None], np.arange(-k, k + 1)[None, :]
        deep = X - 6 - int(.05 * w)
        for y0, z0, r in holes:
            s = (np.hypot(yy - y0, zz - z0) - r) * step
            f[:, deep:, :] = np.minimum(f[:, deep:, :], s[:, None, :])
    if n in GATLING:                         # the painted barrels go, real ones turn round their axis
        cut, start = GATLING[n]
        c = 6 + int(cut * w)
        q = np.where(pad(a)[:, c - 3])[0]
        lab, m = nd.label(pad(a)[:, c - 3])
        q = max((np.where(lab == i)[0] for i in range(1, m + 1)), key=len)
        y0, R = q.mean(), len(q) / 2
        f[:, c:, :] = -.05
        yy, zz = np.arange(H)[:, None], np.arange(-k, k + 1)[None, :]
        last = 6 + int(.992 * w)
        for t in np.arange(6) * np.pi / 3 + .2:
            by, bz, r = y0 + R * .6 * np.sin(t), R * .6 * np.cos(t), R * .255
            tube = (r - np.hypot(yy - by, zz - bz)) * step
            f[:, 6 + int(start * w):last, :] = np.maximum(f[:, 6 + int(start * w):last, :], tube[:, None, :])
            rim = (r * 1.22 - np.hypot(yy - by, zz - bz)) * step
            f[:, last - 9:last, :] = np.maximum(f[:, last - 9:last, :], rim[:, None, :])
            holes.append((by, bz, r * .72))
        plate = (R * .98 - np.hypot(yy - y0, zz)) * step
        mid = 6 + int((cut + .03) * w)
        f[:, mid - 4:mid + 5, :] = np.maximum(f[:, mid - 4:mid + 5, :], plate[:, None, :])
        for by, bz, r in holes:
            s = (np.hypot(yy - by, zz - bz) - r) * step
            f[:, last - 14:, :] = np.minimum(f[:, last - 14:, :], s[:, None, :])
    f = nd.gaussian_filter(f, .6)
    v, fa, _, _ = measure.marching_cubes(f, 0.0)
    pts = np.stack([(v[:, 1] - 6 + .5) * step - .5, (h / 2 - (v[:, 0] - 6 + .5)) * step, (v[:, 2] - k) * step], 1)
    return pts, fa, [((h / 2 - (y - 6 + .5)) * step, zz * step, r * step) for y, zz, r in holes]


def finish(n, pts, fa, holes):
    """Blender: smooth, thin out, flat plates with soft edges, dark hollows, out as .glb"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new(n)
    me.from_pydata(pts.tolist(), [], fa[:, ::-1].tolist())
    o = bpy.data.objects.new(n, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    m = o.modifiers.new("s", "SMOOTH"); m.factor = .5; m.iterations = 3
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, FACES / len(fa))
    for q in ("s", "d"):
        bpy.ops.object.modifier_apply(modifier=q)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    me = o.data
    me.shade_smooth()
    col = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    me.color_attributes.active_color = col
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 48
    sc.world = bpy.data.worlds.new("w"); sc.world.light_settings.distance = .12
    sc.render.bake.target = "VERTEX_COLORS"
    mat = bpy.data.materials.new("m"); mat.use_nodes = True; me.materials.append(mat)
    bpy.ops.object.bake(type="AO")
    end = max(v.co.x for v in me.vertices)
    for v in me.vertices:                    # red: how open to the light, green: inside a muzzle
        c = col.data[v.index].color
        dark = any(np.hypot(v.co.y - y, v.co.z - z) < r * 1.06 for y, z, r in holes) and v.co.x < end - .006 and v.co.x > end - .06
        part = 0.0                           # blue: .4 a barrel that is not on the painting, .8 its bright end
        if n in GATLING and v.co.x > GATLING[n][0] - .5 + .012:
            part = .8 if v.co.x > end - .024 else .4
        col.data[v.index].color = (c[0], 1.0 if dark else 0.0, part, 1)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT + n + ".glb", export_format="GLB", use_selection=True, export_yup=False, export_materials="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=False)
    return len(me.polygons)


def shine(n, art):
    """How much every point of the paint shines by itself (0..255), and where the light sits: [x, y, radius] in parts of the width."""
    want = np.array([int(GLOW[n][i:i + 2], 16) for i in (1, 3, 5)]) / 255
    c = np.asarray(art.convert("RGB")).astype(float) / 255
    top = c.max(2, keepdims=True)
    sat = (top - c.min(2, keepdims=True))[..., 0]
    near = np.abs(c / np.maximum(top, 1e-3) - want).max(2)
    m = np.clip((top[..., 0] - .72) / .2, 0, 1) * np.clip((.5 - near) / .25, 0, 1) * np.clip((sat - .25) / .2, 0, 1)
    m = np.maximum(m, np.maximum(nd.uniform_filter(m, 9), 0) ** .5 * (c.min(2) > .75))
    lab, k = nd.label(nd.binary_dilation(m > .5, iterations=6))
    spots = []
    for i, s in enumerate(nd.find_objects(lab)):
        area = (m[s] > .5).sum()
        if area > 260:
            y, x = nd.center_of_mass(m[s] * (lab[s] == i + 1))
            spots.append([round((x + s[1].start) / m.shape[1], 3), round((y + s[0].start) / m.shape[1], 3), round(min(.09, (area ** .5) / m.shape[1] * 1.3), 3)])
    spots.sort(key=lambda q: -q[2])
    if n == "shotgun_moss":                  # moss and leaves are green too, but only the core behind the window shines
        yy, xx = np.mgrid[:m.shape[0], :m.shape[1]] / m.shape[1]
        m = ((np.abs(xx - .423) < .052) & (np.abs(yy - .119) < .025)) * np.clip((c[..., 1] - .35) / .3, 0, 1)
        spots = [[.39, .119, .05], [.425, .119, .075], [.46, .119, .05]]
    return (nd.gaussian_filter(m, 1) * 255).astype(np.uint8), spots[:5]


def paint(im, a):
    """The picture whose outer black line is replaced by the colours next to it."""
    rgb = np.asarray(im)[..., :3]
    d = nd.distance_transform_edt(a)
    line = ~a | ((rgb.max(2) < 70) & (d < 13)) | (d < 3)
    lab, _ = nd.label(line)                  # only the line that touches the outside
    line = line & np.isin(lab, np.unique(lab[~a]))
    i = nd.distance_transform_edt(line, return_distances=False, return_indices=True)
    fill = nd.median_filter(rgb[i[0], i[1]], size=(5, 5, 1))
    return Image.fromarray(np.where(line[..., None], fill, rgb))


if __name__ == "__main__":
    only = sys.argv[1:2] == ["paint"]        # paint: the pictures and lights alone, without the bodies
    ids = sys.argv[1 + only:] or [os.path.basename(p)[:-5] for p in sorted(glob.glob("assets/ui/art/*.webp"))]
    for n in ids:
        if n.startswith("hero_") or n in ("coins", "gems", "plans", "boost", "cryo") or not os.path.exists("design/art/sources/show_%s.webp" % n):
            continue
        im = Image.open("assets/ui/art/%s.webp" % n).convert("RGBA")
        big = nd.binary_opening(np.asarray(im)[..., 3] > 110)
        os.makedirs(OUT, exist_ok=True)
        art = paint(im, big)
        if n in GLOW:                        # the light lies in the alpha channel turned round: 255 is plain paint
            m, spots = shine(n, art)
            art = Image.fromarray(np.dstack([np.asarray(art), 255 - m]))
            lights = json.load(open(OUT + "lights.json")) if os.path.exists(OUT + "lights.json") else {}
            lights[n] = {"color": GLOW[n], "spots": spots}
            json.dump(lights, open(OUT + "lights.json", "w"), indent=1, sort_keys=True)
        art.save(OUT + n + ".png")
        if only:
            continue
        sm = im.resize((W, round(W * im.height / im.width)), Image.LANCZOS)
        px = np.asarray(sm)
        a = nd.binary_opening(np.pad(px[..., 3] > 120, 1))[1:-1, 1:-1]
        lab, k = nd.label(a)
        a = np.isin(lab, [i for i in range(1, k + 1) if (lab == i).sum() > 60])
        z, d = heights(n, a, px[..., :3])
        if n == "minigun_shark":             # a head narrows towards the nose
            x = np.linspace(0, 1, W)[None, :]
            z = z * np.where(x > .58, 1 - .5 * np.clip((x - .58) / .3, 0, 1) ** 1.4, 1)
        pts, fa, holes = body(n, a, z, d)
        print(n, len(fa), "->", finish(n, pts, fa, holes), "z %.3f" % z.max(), os.path.getsize(OUT + n + ".glb") // 1024, "KB", flush=True)
