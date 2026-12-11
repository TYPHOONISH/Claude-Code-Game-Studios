"""Builds the Vesperrot hero in Blender (bpy) and exports assets/models/hero/hero_rig.glb.

Run:  python make_hero.py <out.glb>      (needs the `bpy` module)

The hero faces +X, stands on z=0, is 2 units tall. Soft ellipsoid parts (smooth normals, so the
inverted-hull outline in Godot stays closed), one bone per limb segment, parts skinned rigidly to
their bone. Clips: idle, run, idle_aim, run_aim, slash. Swing angles are "forward" radians.
"""
import math
import sys

import bpy

OUT = sys.argv[-1]

bpy.ops.wm.read_factory_settings(use_empty=True)

SKIN = (0.96, 0.78, 0.66)
JACKET = (0.17, 0.16, 0.20)
PANTS = (0.30, 0.30, 0.40)
RED = (0.86, 0.12, 0.17)
GREY = (0.52, 0.52, 0.60)
HAIR = (0.15, 0.14, 0.19)
WHITE = (0.97, 0.97, 0.97)

_mats = {}


def mat(color):
    key = tuple(color)
    if key not in _mats:
        m = bpy.data.materials.new("m%d" % len(_mats))
        m.use_nodes = True
        lin = tuple(c ** 2.2 for c in color)           # colours above are sRGB-looking; the file stores linear
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*lin, 1.0)
        _mats[key] = m
    return _mats[key]


# ---------------------------------------------------------------- armature
arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones

BONES = {  # name: (parent, head, tail)
    "hips": (None, (0, 0, 0.80), (0, 0, 0.98)),
    "chest": ("hips", (0, 0, 0.98), (0, 0, 1.46)),
    "head": ("chest", (0, 0, 1.46), (0, 0, 2.2)),
    "thigh_R": ("hips", (0, -0.14, 0.80), (0, -0.14, 0.42)),
    "shin_R": ("thigh_R", (0, -0.14, 0.42), (0, -0.14, 0.05)),
    "thigh_L": ("hips", (0, 0.14, 0.80), (0, 0.14, 0.42)),
    "shin_L": ("thigh_L", (0, 0.14, 0.42), (0, 0.14, 0.05)),
    "upper_R": ("chest", (0, -0.34, 1.40), (0, -0.34, 1.12)),
    "lower_R": ("upper_R", (0, -0.34, 1.12), (0, -0.34, 0.84)),
    "upper_L": ("chest", (0, 0.34, 1.40), (0, 0.34, 1.12)),
    "lower_L": ("upper_L", (0, 0.34, 1.12), (0, 0.34, 0.84)),
}
for name, (parent, head, tail) in BONES.items():
    b = eb.new(name)
    b.head, b.tail = head, tail
    if parent:
        b.parent = eb[parent]
bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------- parts
def ellipsoid(name, center, radii, color, bone, rot=(0, 0, 0), segs=24, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=center)
    o = bpy.context.active_object
    o.name = name
    o.scale = radii
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.shade_smooth()
    skin(o, color, bone)
    return o


def rounded_box(name, center, size, color, bone, bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = o.modifiers.new("b", "BEVEL")
    m.width = bevel
    m.segments = 3
    bpy.ops.object.modifier_apply(modifier="b")
    bpy.ops.object.shade_smooth()
    skin(o, color, bone)
    return o


def cone(name, center, radius, depth, color, bone, rot):
    bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=radius, radius2=0.0, depth=depth, location=center, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth()
    skin(o, color, bone)
    return o


def skin(o, color, bone):
    o.data.materials.append(mat(color))
    vg = o.vertex_groups.new(name=bone)
    vg.add([v.index for v in o.data.vertices], 1.0, "REPLACE")
    o.parent = arm
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = arm


def torus(name, center, major, minor, color, bone, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=24, minor_segments=8, location=center, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth()
    skin(o, color, bone)
    return o


PANTS = (0.22, 0.21, 0.27)
SHOE_W = (0.93, 0.93, 0.95)
HOOD = (0.84, 0.84, 0.88)
SILVER = (0.78, 0.78, 0.85)
# legs: cargo trousers, white sneakers with red toe and heel
for side, y in (("R", -0.14), ("L", 0.14)):
    ellipsoid("thigh_" + side, (0, y, 0.61), (0.16, 0.15, 0.26), PANTS, "thigh_" + side)
    ellipsoid("pocket_" + side, (0, y * 1.75, 0.55), (0.1, 0.05, 0.13), PANTS, "thigh_" + side)
    ellipsoid("shin_" + side, (0, y, 0.25), (0.14, 0.13, 0.23), PANTS, "shin_" + side)
    ellipsoid("cuff_leg_" + side, (0, y, 0.12), (0.15, 0.14, 0.05), (0.14, 0.13, 0.17), "shin_" + side)
    ellipsoid("shoe_" + side, (0.08, y, 0.08), (0.27, 0.15, 0.1), SHOE_W, "shin_" + side)
    ellipsoid("toe_" + side, (0.27, y, 0.085), (0.1, 0.14, 0.085), RED, "shin_" + side)
    ellipsoid("heel_" + side, (-0.15, y, 0.09), (0.07, 0.14, 0.07), RED, "shin_" + side)
    ellipsoid("sole_" + side, (0.08, y, 0.022), (0.285, 0.155, 0.035), (0.8, 0.8, 0.83), "shin_" + side)
# torso: black jacket, white shirt, big white hood, belt, pack
ellipsoid("hips", (0, 0, 0.88), (0.23, 0.28, 0.17), PANTS, "hips")
ellipsoid("belt", (0.02, 0, 0.93), (0.24, 0.3, 0.05), GREY, "chest")
ellipsoid("buckle", (0.25, 0, 0.93), (0.03, 0.07, 0.045), (0.9, 0.9, 0.95), "chest")
ellipsoid("torso", (0, 0, 1.18), (0.26, 0.34, 0.35), JACKET, "chest")
ellipsoid("shirt", (0.22, 0, 1.2), (0.09, 0.17, 0.3), WHITE, "chest")
ellipsoid("panel_R", (0.2, -0.2, 1.1), (0.09, 0.1, 0.22), RED, "chest")
ellipsoid("panel_L", (0.2, 0.2, 1.1), (0.09, 0.1, 0.22), RED, "chest")
torus("hood", (-0.04, 0, 1.46), 0.3, 0.1, HOOD, "chest")
ellipsoid("hood_back", (-0.22, 0, 1.3), (0.13, 0.3, 0.22), HOOD, "chest")
ellipsoid("pack", (-0.36, 0, 1.15), (0.14, 0.21, 0.24), GREY, "chest")
# arms: jacket sleeves, red cuffs, fists
for side, y in (("R", -0.36), ("L", 0.36)):
    ellipsoid("upper_" + side, (0, y, 1.25), (0.115, 0.115, 0.2), JACKET, "upper_" + side)
    ellipsoid("lower_" + side, (0, y, 0.99), (0.105, 0.105, 0.19), JACKET, "lower_" + side)
    ellipsoid("cuff_" + side, (0, y, 0.84), (0.125, 0.125, 0.075), RED, "lower_" + side)
    ellipsoid("hand_" + side, (0.01, y, 0.75), (0.115, 0.11, 0.115), SKIN, "lower_" + side)
rounded_box("pistol", (0.03, -0.36, 0.58), (0.09, 0.09, 0.32), (0.35, 0.35, 0.42), "lower_R", 0.025)
# head: big, chibi
ellipsoid("head", (0, 0, 1.72), (0.38, 0.38, 0.36), SKIN, "head")
ellipsoid("neck", (0, 0, 1.47), (0.1, 0.1, 0.1), SKIN, "head")
ellipsoid("hair_back", (-0.1, 0, 1.84), (0.43, 0.42, 0.37), HAIR, "head")
ellipsoid("hair_side_R", (-0.16, -0.3, 1.8), (0.2, 0.12, 0.27), HAIR, "head")
ellipsoid("hair_side_L", (-0.16, 0.3, 1.8), (0.2, 0.12, 0.27), HAIR, "head")
ellipsoid("fringe_black", (0.18, 0, 1.99), (0.25, 0.36, 0.13), HAIR, "head")
ellipsoid("fringe_white", (0.3, -0.04, 1.93), (0.17, 0.2, 0.2), WHITE, "head", rot=(0, 0.35, 0))
ellipsoid("fringe_white2", (0.24, -0.27, 1.97), (0.12, 0.1, 0.13), WHITE, "head", rot=(0.3, 0.2, 0))
SPIKES = ((-0.05, 0.0, 2.12, 0.17, -20, HAIR), (-0.28, 0.0, 2.05, 0.16, -55, HAIR), (-0.45, 0.0, 1.9, 0.15, -80, HAIR),
          (-0.38, -0.2, 1.78, 0.13, -95, HAIR), (0.05, 0.12, 2.14, 0.12, -5, WHITE), (-0.3, 0.2, 2.0, 0.13, -60, HAIR))
for k, (cx, cy, cz, r, ang, col) in enumerate(SPIKES):
    cone("spike%d" % k, (cx, cy, cz), r, 0.36, col, "head", (0, math.radians(ang), 0))
for side, y in (("R", -1), ("L", 1)):          # eyes and glasses sit on the side of the face: the camera sees a profile
    ellipsoid("eye_w_" + side, (0.27, y * 0.255, 1.7), (0.075, 0.04, 0.095), WHITE, "head")
    ellipsoid("eye_" + side, (0.3, y * 0.285, 1.69), (0.05, 0.03, 0.07), (0.05, 0.05, 0.08), "head")
    ellipsoid("brow_" + side, (0.28, y * 0.25, 1.84), (0.1, 0.035, 0.03), HAIR, "head", rot=(0, y * -0.3, 0))
    torus("glasses_" + side, (0.27, y * 0.285, 1.7), 0.125, 0.017, (0.08, 0.08, 0.1), "head", rot=(math.radians(90), 0, 0))
    ellipsoid("ear_" + side, (-0.06, y * 0.37, 1.67), (0.065, 0.045, 0.1), SKIN, "head")
    torus("ring_" + side, (-0.06, y * 0.38, 1.54), 0.055, 0.012, SILVER, "head", rot=(math.radians(90), 0, 0))
ellipsoid("bridge", (0.37, 0, 1.7), (0.02, 0.1, 0.012), (0.08, 0.08, 0.1), "head")
ellipsoid("nose", (0.39, 0.0, 1.62), (0.05, 0.05, 0.05), SKIN, "head")

# ---------------------------------------------------------------- animation
arm.animation_data_create()
pose = arm.pose.bones
for pb in pose:
    pb.rotation_mode = "XYZ"


def key(frame, **angles):
    """angles: bone=forward radians (about world Y). hips_z moves the hips up and down."""
    for bone, a in angles.items():
        if bone == "hips_z":
            pose["hips"].location = (0, 0, a)
            pose["hips"].keyframe_insert("location", frame=frame)
        else:
            pose[bone].rotation_euler = (0, 0, -a)    # bones point down: forward = negative Z roll
            pose[bone].keyframe_insert("rotation_euler", frame=frame)


def reset():
    for pb in pose:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)


def new_clip(name):
    reset()
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    return act


def finish(act):
    tr = arm.animation_data.nla_tracks.new()
    tr.name = act.name
    tr.strips.new(act.name, int(act.frame_range[0]), act)
    arm.animation_data.action = None


AIM = {"upper_R": 1.5, "lower_R": 0.05}


def stride(frame, ph, aim, amp=0.95):
    s = math.sin(ph)
    c = math.cos(ph)
    a = dict(thigh_R=s * amp, thigh_L=-s * amp,
             shin_R=max(0.0, -c) * 1.1 + 0.1, shin_L=max(0.0, c) * 1.1 + 0.1,
             upper_L=s * 0.8, lower_L=-0.35 - abs(s) * 0.3,
             chest=0.12, hips_z=-abs(math.cos(ph)) * 0.06)
    if aim:
        a.update(AIM)
    else:
        a.update(upper_R=-s * 0.8, lower_R=-0.35 - abs(s) * 0.3)
    key(frame, **a)


for aim in (False, True):
    # run: 24 frames, two steps
    act = new_clip("run_aim" if aim else "run")
    for f in range(0, 25, 3):
        stride(f + 1, f / 24.0 * math.tau, aim)
    finish(act)
    # idle: 48 frames, slow breathing
    act = new_clip("idle_aim" if aim else "idle")
    for f, br in ((1, 0.0), (25, 0.02), (49, 0.0)):
        a = dict(hips_z=br * 0.5, chest=0.02 + br, upper_L=0.05, lower_L=-0.25, thigh_R=0.0, thigh_L=0.0, shin_R=0.0, shin_L=0.0)
        if aim:
            a.update(AIM)
        else:
            a.update(upper_R=-0.05, lower_R=-0.25)
        key(f, **a)
    finish(act)

# slash: 14 frames, wind up behind then a wide cut, the pistol arm doubles as the sword arm
act = new_clip("slash")
base = dict(thigh_R=0.35, thigh_L=-0.35, shin_R=0.3, shin_L=0.1, upper_L=-0.4, lower_L=-0.5, hips_z=-0.05)
key(1, upper_R=-2.4, lower_R=-0.2, chest=-0.25, **base)
key(5, upper_R=-2.6, lower_R=-0.3, chest=-0.35, **base)
key(9, upper_R=1.7, lower_R=0.1, chest=0.35, **base)
key(14, upper_R=0.4, lower_R=-0.2, chest=0.1, **base)
finish(act)

# ---------------------------------------------------------------- export
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animation_mode="NLA_TRACKS",
                          export_yup=True, export_apply=False, export_materials="EXPORT",
                          export_image_format="NONE", export_force_sampling=True)
print("exported", OUT)
