## A skinned 2D character: one textured mesh bent by a small bone tree in the vertex shader.
## Data comes from tools/make_rigs.py (assets/sprites/rigs/), motion values from assets/data/anim.json.
## Rig space is picture pixels, y down; a positive angle turns clockwise on screen.
extends Node3D

const DIR := "res://assets/sprites/rigs/"
const MAX_BONES := 24
const FALL := 0.24             # share of the death time spent falling
const CUT := "res://assets/sprites/props/gib_cut.png"
const JOINT := {"arm_b": "arm_b1", "arm_f": "arm_f1", "leg_b": "leg_b1", "leg_f": "leg_f1", "head": "head"}
const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint = vec4(1.0);
uniform float flash = 0.0;
uniform float gone = 0.0;
uniform vec4 rot[24];
uniform vec4 off[24];
uniform vec3 place;    // feet x, floor y, world units per pixel
vec2 bone(int i, vec2 p) { return rot[i].xy * p.x + rot[i].zw * p.y + off[i].xy; }
void vertex() {
	int code = int(UV2.x + 0.5);
	vec2 q = mix(bone(code % 32, VERTEX.xy), bone(code / 32, VERTEX.xy), UV2.y);
	VERTEX = vec3((q.x - place.x) * place.z, (place.y - q.y) * place.z, 0.0);
}
void fragment() {
	vec4 t = texture(tex, UV);
	float n = fract(sin(dot(floor(UV * 160.0), vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = mix(t.rgb * tint.rgb, vec3(1.0, 0.92, 0.88), flash);
	ALPHA = t.a * tint.a * step(gone, n + 0.001);
}
"""

static var _cache := {}
static var _shader: Shader
static var _anim := {}

var data: Dictionary          # shared, read-only
var cfg: Dictionary           # this character's block of anim.json
var ps := 0.01                # world units per pixel
var ang := PackedFloat32Array()     # local angle per bone
var mov := PackedVector2Array()     # local shift per bone, px
var glob: Array[Transform2D] = []
var phase := 0.0
var walk_w := 0.0             # 0 idle .. 1 walking
var clock := 0.0
var strike := 1.0             # 0 at the moment of the blow .. 1 done
var hurt := 0.0
var extra: Array = []         # [[pose, weight], ...] laid over the gait by the caller
var body: MeshInstance3D
var hook := Callable()         # called when the body stands but before the pose is final (hands, held things)
var _gang := PackedFloat32Array()
var _lag := PackedFloat32Array()
var _lagv := PackedFloat32Array()
var _mat: ShaderMaterial
var _tex: Array = []
var _state := -1
var lost := {}                 # limbs torn off -> the red cut that is left
var hem := Vector2.ZERO        # how far the legs push the skirt out, front and rear
var stance := 0.0             # px each foot stands further out
var lame := 0.0                # 1 with a leg missing: the body hops


## Motion settings of one character (assets/data/anim.json).
static func anim_for(key: String) -> Dictionary:
	if _anim.is_empty():
		_anim = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/anim.json"))
	return _anim[key]


static func _load(rig: String) -> Dictionary:
	if _cache.has(rig):
		return _cache[rig]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + rig + ".json"))
	var n: int = d.verts.size()
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for i in range(n):
		v.append(Vector3(d.verts[i][0], d.verts[i][1], 0.0))
		uv.append(Vector2(d.uvs[i][0], d.uvs[i][1]))
		uv2.append(Vector2(float(d.weights[i][0]) + float(d.weights[i][1]) * 32.0, d.weights[i][2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(d.tris)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.custom_aabb = AABB(Vector3(-6, -3, -1), Vector3(12, 14, 2))
	var ids := {}
	for i in range(d.bones.size()):
		ids[d.bones[i].name] = i
	var tex: Array = []
	for i in range(int(d.states)):
		tex.append(load(DIR + "%s_%d.png" % [rig, i]))
	var legs: Array = []
	for b in ids:
		if (b as String).begins_with("leg_") and (b as String).ends_with("1"):
			legs.append((b as String).left(-1))
	var out := {"legs": legs, "arr": arr, "spans": d.spans, "mesh": mesh, "bones": d.bones, "ids": ids, "tex": tex, "h": float(d.h), "feet": float(d.feet)}
	_cache[rig] = out
	return out


## Builds the character: `key` is its block in anim.json, `height` its size in world units.
func setup(key: String, height: float) -> void:
	cfg = anim_for(key)
	data = _load(cfg.rig)
	ps = height / data.h
	var n: int = data.bones.size()
	ang.resize(n)
	mov.resize(n)
	_gang.resize(n)
	_lag.resize(n)
	_lagv.resize(n)
	glob.resize(n)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("place", Vector3(data.feet, data.h, ps))
	_tex = data.tex
	set_state(0)
	var mi := MeshInstance3D.new()
	mi.mesh = data.mesh
	mi.material_override = _mat
	add_child(mi)
	body = mi
	clear_pose()
	solve(0.0)


## Shows damage state / skin `i`.
func set_state(i: int) -> void:
	i = clampi(i, 0, _tex.size() - 1)
	if i != _state:
		_state = i
		_mat.set_shader_parameter("tex", _tex[i])


func set_tint(c: Color) -> void:
	_mat.set_shader_parameter("tint", c)


func set_flash(v: float) -> void:
	_mat.set_shader_parameter("flash", v)


func has_bone(b: String) -> bool:
	return data.ids.has(b)


func rest(b: String) -> Vector2:
	var d: Dictionary = data.bones[data.ids[b]]
	return Vector2(d.x, d.y)


func clear_pose() -> void:
	ang.fill(0.0)
	mov.fill(Vector2.ZERO)


## Adds `a` radians to a bone (ignored when this character has no such bone).
func turn(b: String, a: float) -> void:
	if data.ids.has(b):
		ang[data.ids[b]] += a


func shift(b: String, v: Vector2) -> void:
	if data.ids.has(b):
		mov[data.ids[b]] += v


## Adds a named pose ({bone: angle, "x": px, "y": px}) with weight w.
func add_pose(pose: Dictionary, w: float) -> void:
	if w == 0.0:
		return
	for b in pose:
		if b == "x":
			shift("root", Vector2(float(pose[b]) * w, 0.0))
		elif b == "y":
			shift("root", Vector2(0.0, float(pose[b]) * w))
		else:
			turn(b, float(pose[b]) * w)


func _bone_xf(i: int) -> void:
	var b: Dictionary = data.bones[i]
	var p := Vector2(b.x, b.y)
	var par: int = int(b.parent)
	var l := Transform2D(ang[i], p + mov[i]) * Transform2D(0.0, -p)
	glob[i] = l if par < 0 else glob[par] * l
	_gang[i] = ang[i] + (0.0 if par < 0 else _gang[par])


## Where a rest-pose picture point of bone `b` is now, in this node's space.
func point(b: String, p: Vector2) -> Vector3:
	var q: Vector2 = glob[data.ids[b]] * p
	return Vector3((q.x - data.feet) * ps, (data.h - q.y) * ps, 0.0)


func bone_angle(b: String) -> float:
	return _gang[data.ids[b]]


## Two-bone leg: hip and knee are set so that the ankle lands on `target` (px); the foot keeps `pitch`.
func plant(leg: String, target: Vector2, pitch: float) -> void:
	var ids: Dictionary = data.ids
	var i1: int = ids[leg + "1"]
	var i2: int = ids[leg + "2"]
	var i3: int = ids[leg + "3"]
	var par: int = int(data.bones[i1].parent)
	var hip := rest(leg + "1")
	var knee := rest(leg + "2")
	var ankle := rest(leg + "3")
	var pg: Transform2D = glob[par]
	var h: Vector2 = pg * hip
	var l1 := hip.distance_to(knee)
	var l2 := knee.distance_to(ankle)
	var to := target - h
	var d := clampf(to.length(), absf(l1 - l2) + 1.0, (l1 + l2) * 0.998)
	var side := signf((knee - hip).cross(ankle - knee))
	var c1 := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var thigh := to.angle() - side * acos(c1)
	var k := h + Vector2.from_angle(thigh) * l1
	var shin := (h + to.normalized() * d - k).angle()
	var g1 := wrapf(thigh - (knee - hip).angle(), -PI, PI)
	var g2 := wrapf(shin - (ankle - knee).angle(), -PI, PI)
	ang[i1] = wrapf(g1 - _gang[par], -PI, PI)
	ang[i2] = wrapf(g2 - g1, -PI, PI)
	ang[i3] = wrapf(pitch - g2, -PI, PI)


## The shared mesh of a set of parts (all of them but `without`, or `only` one).
func _mesh_of(only: String, without: Array) -> ArrayMesh:
	var key := "m:" + only + ":" + ",".join(without)
	if data.has(key):
		return data[key]
	var ix := PackedInt32Array()
	for part in data.spans:
		if (only == "" and not without.has(part)) or part == only:
			ix.append_array((data.arr[Mesh.ARRAY_INDEX] as PackedInt32Array).slice(int(data.spans[part][0]), int(data.spans[part][1])))
	var arr: Array = (data.arr as Array).duplicate()
	arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.custom_aabb = data.mesh.custom_aabb
	data[key] = mesh
	return mesh


func has_limb(part: String) -> bool:
	return data.spans.has(part) and JOINT.has(part) and not lost.has(part)


func _stump(part: String, on: Node3D, z: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = load(CUT)
	s.shaded = false
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.pixel_size = ps * {"head": 1.15, "leg_f": 0.9, "leg_b": 0.9}.get(part, 0.72) * float(data.h) / 555.0 * 0.62 * float(cfg.get("cut", 1.0))
	s.scale.y = 0.8
	s.position.z = z
	on.add_child(s)
	return s


## Takes a limb off the body and returns it frozen as it was, its joint at the node's origin (null: already gone).
## The caller throws it; it shares no state with the body any more.
func tear(part: String) -> Node3D:
	if not has_limb(part):
		return null
	var limb := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_of(part, [])
	var mat: ShaderMaterial = _mat.duplicate()
	var j: Vector2 = glob[data.ids[JOINT[part]]] * rest(JOINT[part])
	mat.set_shader_parameter("place", Vector3(j.x, j.y, ps))
	mat.set_shader_parameter("flash", 0.0)
	mi.material_override = mat
	limb.add_child(mi)
	limb.set_meta("mat", mat)
	limb.set_meta("at", Vector3((j.x - data.feet) * ps, (data.h - j.y) * ps, 0.0))
	limb.set_meta("size", ps * float(data.h) * (0.16 if part == "head" else 0.05))
	_stump(part, limb, 0.004)
	lost[part] = _stump(part, self, -0.01 if part.ends_with("_b") else 0.01)
	body.mesh = _mesh_of("", lost.keys())
	if part.begins_with("leg"):
		lame = 1.0
	_seat_stumps()
	return limb


func _seat_stumps() -> void:
	for part in lost:
		var p := point(JOINT[part], rest(JOINT[part]))
		lost[part].position = Vector3(p.x, p.y, lost[part].position.z)


## A copy of one body part with its own sorting offset, so a held thing can sit between body and hand.
func overlay(part: String, z: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_of(part, [])
	mi.material_override = _mat
	mi.sorting_offset = z
	add_child(mi)
	return mi


## Leaves these parts out of the body (they are shown by overlays of their own); an empty list brings them back.
func without(parts: Array) -> void:
	body.mesh = _mesh_of("", lost.keys() + parts)


## Bends a two-bone arm so that its rest point `palm` lands on `target` (px); the elbow hangs down.
func reach(arm: String, palm: Vector2, target: Vector2, w: float) -> void:
	if w <= 0.0:
		return
	var i1: int = data.ids[arm + "1"]
	var i2: int = data.ids[arm + "2"]
	var par: int = int(data.bones[i1].parent)
	var sh := rest(arm + "1")
	var el := rest(arm + "2")
	var from: Vector2 = glob[par] * sh
	var l1 := sh.distance_to(el)
	var l2 := el.distance_to(palm)
	var to := target - from
	var d := clampf(to.length(), absf(l1 - l2) + 1.0, (l1 + l2) * 0.998)
	var up := to.angle() + acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var k := from + Vector2.from_angle(up) * l1
	var low := (from + to.normalized() * d - k).angle()
	var g1 := wrapf(up - (el - sh).angle(), -PI, PI)
	var g2 := wrapf(low - (palm - el).angle(), -PI, PI)
	ang[i1] = lerp_angle(ang[i1], wrapf(g1 - _gang[par], -PI, PI), w)
	ang[i2] = lerp_angle(ang[i2], wrapf(g2 - g1, -PI, PI), w)


## Turns the local angles into bone matrices, lets the loose bones trail, uploads the pose.
func solve(dt: float) -> void:
	var n: int = data.bones.size()
	var r := PackedVector4Array()
	var o := PackedVector4Array()
	r.resize(MAX_BONES)
	o.resize(MAX_BONES)
	for i in range(n):
		var nm: String = data.bones[i].name
		if nm.begins_with("hair") or nm.begins_with("cloth") or nm.begins_with("spine"):
			_trail(i, dt, 0.35 if nm.begins_with("spine") else 1.0)
		elif nm.begins_with("hem"):
			_trail(i, dt, 0.7)
			ang[i] += hem.x if nm == "hem1" else hem.y
		_bone_xf(i)
		var t := glob[i]
		r[i] = Vector4(t.x.x, t.x.y, t.y.x, t.y.y)
		o[i] = Vector4(t.origin.x, t.origin.y, 0.0, 0.0)
	_mat.set_shader_parameter("rot", r)
	_mat.set_shader_parameter("off", o)
	if not lost.is_empty():
		_seat_stumps()


## Hair and cloth: a damped spring that chases the parent's angle, so it lags and overshoots.
func _trail(i: int, dt: float, amount: float) -> void:
	var par: int = int(data.bones[i].parent)
	var goal: float = _gang[par] - mov[0].x * 0.004
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, 0.012)
		_lagv[i] += ((goal - _lag[i]) * 210.0 - _lagv[i] * 13.0) * h
		_lag[i] += _lagv[i] * h
		left -= h
	var wind := sin(clock * 2.3 + float(i) * 1.7) * 0.035
	if (data.bones[i].name as String).begins_with("cloth"):      # a ghost's tail swims
		wind += sin(clock * 3.6 - float(i) * 0.9) * float(cfg.get("wave", 0.0))
	ang[i] = clampf((_lag[i] - goal) * 1.5, -0.45, 0.45) * amount + wind * amount


## Foot path over one gait cycle: on the ground for `duty`, then a lifted swing. x is forward.
static func foot(p: float, duty: float) -> Vector2:
	p = fposmod(p, 1.0)
	if p < duty:
		return Vector2(1.0 - 2.0 * p / duty, 0.0)
	var u := (p - duty) / (1.0 - duty)
	return Vector2(-1.0 + 2.0 * (u * u * (3.0 - 2.0 * u)), sin(u * PI))


## How far (0..1) the blow is thrown, `s` running 0..1 after the hit lands.
static func hit_curve(s: float) -> float:
	if s < 0.16:
		return sin(s / 0.16 * PI * 0.5)
	if s < 0.38:
		return 1.0
	var u := (s - 0.38) / 0.62
	return 1.0 - u * u * (3.0 - 2.0 * u) if s < 1.0 else 0.0


## One frame of a living character. fwd: distance walked forward this frame (world units);
## wind: 0..1 readiness of the next blow (the visible warning before it lands).
func animate(dt: float, moving: bool, fwd: float, wind: float) -> void:
	clock += dt
	strike = minf(1.0, strike + dt / float(cfg.strike_time))
	hurt = maxf(0.0, hurt - dt * 5.0)
	walk_w = move_toward(walk_w, 1.0 if moving else 0.0, dt * 6.0)
	var step: float = cfg.step
	var duty: float = cfg.duty
	var hop: float = cfg.get("hop", 0.0)
	phase = fposmod(phase + fwd / ps * (1.0 / step if hop > 0.0 else duty / (2.0 * step)), 1.0)
	clear_pose()
	var face: float = cfg.face
	var w := walk_w
	var s := sin(phase * TAU)
	var c2 := cos(phase * 2.0 * TAU)
	var breath := sin(clock * float(cfg.breath))
	add_pose(cfg.idle, 1.0 - w)
	add_pose(cfg.walk, w)
	shift("root", Vector2(0.0, w * float(cfg.bob) * c2 + (1.0 - w) * (breath + 1.0) * float(cfg.breath_y)))
	turn("root", w * s * float(cfg.sway))
	if hop > 0.0:
		_hop(face, w, step, duty, hop)
	if cfg.has("float"):                         # hangs in the air, rising and sinking
		shift("root", Vector2(sin(clock * 1.3) * 6.0, -float(cfg.float) + sin(clock * 2.1) * 9.0))
		turn("neck1", sin(clock * 1.7) * 0.07)
		turn("neck2", sin(clock * 1.7 - 0.8) * 0.12)
		turn("neck3", sin(clock * 1.7 - 1.6) * 0.14)
	if cfg.has("clack"):                         # the lid snaps while it runs
		turn("head", -float(cfg.clack) * (0.25 * (1.0 - w) * (0.5 + 0.5 * breath) + w * absf(sin(phase * TAU))))
	if lame > 0.0:                               # one leg left: sink on the missing side, jerk up on the good one
		var dip := (s if lost.has("leg_f") else -s) * w
		shift("root", Vector2(0.0, 10.0 + 16.0 * maxf(0.0, dip)))
		turn("root", face * (0.1 + 0.16 * dip * w))
	turn("chest", (1.0 - w) * breath * 0.025 - w * s * float(cfg.sway) * 1.4)
	turn("head", (1.0 - w) * sin(clock * float(cfg.breath) - 0.8) * 0.04 + w * sin(phase * 2.0 * TAU - 1.0) * float(cfg.nod))
	var sw: float = float(cfg.arm_swing) * w
	turn("arm_f1", s * sw + (1.0 - w) * breath * 0.05)
	turn("arm_f2", sin(phase * TAU - 0.7) * sw * 0.6)
	turn("arm_f3", sin(phase * TAU - 1.3) * sw * 0.5 + breath * 0.05)
	var sb: float = sw * float(cfg.get("arm_b", 1.0))
	turn("arm_b1", -s * sb - (1.0 - w) * breath * 0.05)
	turn("arm_b2", -sin(phase * TAU - 0.7) * sb * 0.6)
	turn("arm_b3", -sin(phase * TAU - 1.3) * sb * 0.5 - breath * 0.05)
	turn("jaw", (0.5 + 0.5 * sin(clock * 3.1)) * float(cfg.jaw) * 0.25)
	var hit := hit_curve(strike)
	if cfg.get("shout", false):                  # the angry face: before a blow, during it, and when hurt
		set_state(1 if wind > 0.3 or strike < 0.7 or hurt > 0.1 else 0)
	add_pose(cfg.wind, wind * (1.0 - hit))
	add_pose(cfg.hit, hit)
	for x in extra:
		add_pose(x[0], x[1])
	turn("chest", -face * hurt * 0.16)
	turn("head", -face * hurt * 0.26)
	turn("arm_f1", face * hurt * 0.25)
	turn("arm_b1", face * hurt * 0.25)
	shift("root", Vector2(-face * hurt * 7.0, hurt * 3.0))
	for i in range(int(data.ids.chest) + 1):
		_bone_xf(i)
	_legs(face, w, step, duty)
	if hook.is_valid():
		hook.call()
	solve(dt)


## Jumping in one piece: stands still and squats for `duty` of the cycle, then flies one `step` ahead.
func _hop(face: float, w: float, step: float, duty: float, high: float) -> void:
	var sq := 0.0
	var there := 0.0
	if phase < duty:
		sq = sin(phase / duty * PI) * 0.16
	else:
		var u := (phase - duty) / (1.0 - duty)
		there = u
		sq = -sin(u * PI) * 0.07
		shift("root", Vector2(0.0, -sin(u * PI) * high * w))
		turn("root", face * cos(u * PI) * 0.16 * w)
		turn("arm_f1", face * sin(u * PI) * 0.9 * w)
		turn("arm_b1", face * -sin(u * PI) * 0.9 * w)
	shift("root", Vector2(face * (there - phase) * step * w, 0.0))
	body.scale = Vector3(1.0 + sq * 0.6 * w, 1.0 - sq * w, 1.0)


func _legs(face: float, w: float, step: float, duty: float) -> void:
	var legs: Array = data.legs
	var beat: Dictionary = cfg.get("beat", {})          # when each leg of a many-legged one steps
	if legs.is_empty():
		return
	var mid := 0.0
	for l in legs:
		mid += rest(l + "3").x / legs.size()
	hem = Vector2.ZERO
	for l in legs:
		var a := rest(l + "3")
		var f := foot(phase + float(beat.get(l, 0.0 if l == "leg_f" else 0.5)), duty)
		var gather: float = float(cfg.gather) * w
		var home := lerpf(a.x, mid, gather) + float(cfg.get("feet_x", 0.0)) * w
		home += signf(a.x - mid) * stance * (1.0 - w)
		var t := Vector2(home + face * f.x * step * w, a.y - f.y * float(cfg.lift) * w)
		# heel first on landing, toes last on leaving
		var p := face * (f.y * float(cfg.toe) - maxf(0.0, f.x - 0.7) * 0.5 * (1.0 if f.y > 0.0 else 0.4)) * w
		plant(l, t, p)
		var out := f.x * 0.2 * w                     # a thigh swinging out lifts its side of the hem
		hem = Vector2(maxf(hem.x, out), minf(hem.y, out))


## One frame of dying, k = 0..1: thrown on its back, bounces once, then crumbles away.
func animate_death(dt: float, k: float) -> void:
	clock += dt
	clear_pose()
	var face: float = cfg.face
	var u := minf(k / FALL, 1.0)
	var fall := u * u
	if k > FALL and k < FALL + 0.12:
		fall = 1.0 - sin((k - FALL) / 0.12 * PI) * 0.09
	turn("root", -face * float(cfg.get("topple", 1.42)) * fall)
	body.scale = Vector3.ONE
	var lie: float = data.h - rest("root").y - float(cfg.get("lie", 45.0))
	shift("root", Vector2(-face * 40.0 * fall, lie * fall - sin(u * PI) * 26.0))
	var fl := sin(minf(k / 0.17, 1.0) * PI * 0.5)
	turn("chest", -face * 0.22 * sin(u * PI))
	turn("head", -face * 0.4 * fl + face * 0.25 * fall)
	var flop := smoothstep(FALL * 0.9, FALL + 0.14, k)           # the arms drop to the floor after the body
	turn("arm_f1", face * -lerpf(1.1 * fl, 0.25, flop))
	turn("arm_f2", face * -lerpf(0.7 * fl, 0.1, flop))
	turn("arm_b1", face * -lerpf(1.5 * fl, 2.75, flop))
	turn("arm_b2", face * -lerpf(0.5 * fl, 0.1, flop))
	turn("leg_f1", face * -0.75 * sin(u * PI) - face * 0.15 * fall)
	turn("leg_f2", face * 0.5 * fall)
	turn("leg_b1", face * -0.35 * sin(u * PI) + face * 0.12 * fall)
	turn("jaw", face * -float(cfg.jaw) * 0.8)
	var curl: float = float(cfg.get("curl", 0.0)) * fall         # a spider on its back draws the legs in
	if curl > 0.0:
		for l in data.legs:
			var out := signf(rest(l + "3").x - rest(l + "1").x)
			turn(l + "1", out * curl * (0.4 + 0.12 * sin(k * 40.0 + rest(l + "1").x)))
			turn(l + "2", out * -curl)
	if cfg.get("shout", false):
		set_state(1 if k < FALL + 0.12 else 0)       # shouts while falling, sleeps on the ground
	set_flash(maxf(0.0, 0.8 - k * 14.0))
	_mat.set_shader_parameter("gone", clampf((k - 0.74) / 0.26, 0.0, 1.0))
	for part in lost:
		lost[part].modulate.a = 1.0 - clampf((k - 0.74) / 0.2, 0.0, 1.0)
	solve(dt)
