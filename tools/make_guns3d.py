#!/usr/bin/env python3
"""The weapons of the showroom as real bodies, made in Blender (pip install bpy numpy scipy scikit-image pillow).
From the side picture assets/ui/art/<id>.webp every part gets its own thickness: barrels and grips are round, receivers
are boxes with bevelled edges, blades are ground to an edge, the guard of a sword is a disc across the blade, muzzles are
drilled and every painted plate swells a little out of the black lines round it. Blender smooths the body, thins it out,
shades its hollows and writes assets/models/guns/<id>.glb; assets/models/guns/<id>.png is the paint without the black
outer line (src/solid.gd lays it on both sides). usage: python3 tools/make_guns3d.py [id...]"""
import glob, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from skimage import measure
import bpy

OUT = "assets/models/guns/"
W = 440                                      # columns of the grid
FACES = 11000
THICK = {"pistol": .062, "pistol_ice": .058, "minigun": .085, "minigun_octo": .095, "minigun_shark": .085}   # half of the body, parts of the length
ROUND = {"minigun": [(.46, 1.01, None)], "minigun_octo": [(.72, 1.01, None)], "minigun_shark": [(.87, 1.01, None)]}   # columns that turn like a tube
HOLES = {"minigun": 6, "minigun_octo": 0, "minigun_shark": 0, "rifle_gold": 0}   # muzzles: 1 by default, 6 in a ring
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
        col.data[v.index].color = (c[0], 1.0 if dark else 0.0, 0, 1)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT + n + ".glb", export_format="GLB", use_selection=True, export_yup=False, export_materials="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=False)
    return len(me.polygons)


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
    ids = sys.argv[1:] or [os.path.basename(p)[:-5] for p in sorted(glob.glob("assets/ui/art/*.webp"))]
    for n in ids:
        if n.startswith("hero_") or n in ("coins", "gems"):
            continue
        im = Image.open("assets/ui/art/%s.webp" % n).convert("RGBA")
        big = nd.binary_opening(np.asarray(im)[..., 3] > 110)
        os.makedirs(OUT, exist_ok=True)
        paint(im, big).save(OUT + n + ".png")
        sm = im.resize((W, round(W * im.height / im.width)), Image.LANCZOS)
        px = np.asarray(sm)
        a = nd.binary_opening(np.pad(px[..., 3] > 120, 1))[1:-1, 1:-1]
        lab, k = nd.label(a)
        a = np.isin(lab, [i for i in range(1, k + 1) if (lab == i).sum() > 60])
        z, d = heights(n, a, px[..., :3])
        pts, fa, holes = body(n, a, z, d)
        print(n, len(fa), "->", finish(n, pts, fa, holes), "z %.3f" % z.max(), os.path.getsize(OUT + n + ".glb") // 1024, "KB", flush=True)
