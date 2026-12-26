## A place in real 3D: textured floor, walls, columns and props seen through a perspective camera in its own
## small viewport, shown behind the flat figures. The scale at z = 0 equals the game's flat camera, so the
## figures stand exactly on the floor. Places are described in assets/data/world.json.
## Lamps, muzzle flashes and explosions light the surfaces; wet spots of the floor mirror what stands on it.
extends "res://src/living_picture.gd"

const TrainCar := preload("res://src/train_car.gd")
const ART := "res://assets/world/"
const EYE := 12.0              # camera distance from the fight
const HIGH := 7.2              # visible height at z = 0, same as the flat camera
const LIGHTS := 6
const LEFT := -14.0            # the built stretch of world
const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, %s;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0);   // the used piece of the picture
uniform vec2 slide = vec2(0.0);                 // how far a wall that rushes past has gone
uniform vec3 ambient = vec3(0.5);
uniform vec3 fog_c = vec3(0.1);
uniform vec3 fog_d = vec3(14.0, 40.0, 0.8);
uniform vec3 eye;
uniform vec4 lp[6];
uniform vec3 lc[6];
uniform float flip_y = 1.0;    // -1 for the mirror image under the floor
uniform float bump = 1.0;
uniform float snow = 0.0;
uniform bool fine = true;            // off on slow phones
uniform float kind = 0.0;      // 0 upright, 1 floor, 2 sky
varying vec3 wp;
varying vec3 wn;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1.0, 0.0)), f.x), mix(rnd(i + vec2(0.0, 1.0)), rnd(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = abs(mod(UV + slide + 1.0, 2.0) - 1.0);      // every second repeat is mirrored: no seams
	vec2 at = part.xy + uv * part.zw;
	vec4 t = texture(tex, at, flip_y < 0.0 ? 2.5 : 0.0);
	vec3 col = t.rgb;
	if (kind < 1.5) {
		vec3 p = vec3(wp.x, wp.y * flip_y, wp.z);
		vec3 n = vec3(wn.x, wn.y * flip_y, wn.z);
		if (fine && bump > 0.0) {                          // the picture's own brightness serves as relief
			vec2 px = 1.6 / vec2(textureSize(tex, 0));
			float h = dot(t.rgb, vec3(0.33));
			float dx = dot(texture(tex, at + vec2(px.x, 0.0)).rgb, vec3(0.33)) - h;
			float dy = dot(texture(tex, at + vec2(0.0, px.y)).rgb, vec3(0.33)) - h;
			n = normalize(n + (kind > 0.5 ? vec3(-dx, 0.0, -dy) : vec3(-dx, dy, 0.0)) * 2.4 * bump);
		}
		if (snow > 0.0) {                          // it lies in drifts on the ground and on every ledge
			float lie;
			if (kind > 0.5) {
				float d = noise(wp.xz * 0.55) * 0.6 + (fine ? noise(wp.xz * 2.3) * 0.28 + noise(wp.xz * 9.0) * 0.12 : 0.2);
				lie = smoothstep(0.72 - snow * 0.42, 0.92 - snow * 0.42, d + 0.14 * dot(t.rgb, vec3(0.33)));
			} else {
				vec2 up = 5.0 / vec2(textureSize(tex, 0));
				float over = dot(texture(tex, at - vec2(0.0, up.y)).rgb, vec3(0.33));
				lie = smoothstep(0.05, 0.16, dot(t.rgb, vec3(0.33)) - over) * snow;
				lie = max(lie, smoothstep(0.35, 0.0, p.y + noise(vec2(wp.x * 2.0, wp.z)) * 0.3 - 0.1) * snow * 0.9);
			}
			col = mix(col, vec3(0.62, 0.72, 0.9) * (0.85 + 0.15 * noise(wp.xz * 22.0 + wp.yy * 9.0)), lie * 0.86);
		}
		vec3 sum = ambient * (0.72 + 0.28 * n.y + 0.2 * n.z);
		for (int i = 0; i < 6; i++) {
			vec3 d = lp[i].xyz - p;
			float r = length(d);
			float a = max(0.0, 1.0 - r / lp[i].w);
			sum += lc[i] * a * a * (0.3 + 0.7 * max(0.0, dot(n, d / max(r, 0.01))));
		}
		if (kind < 0.5) sum *= 0.55 + 0.45 * smoothstep(0.0, 1.3, p.y);   // darker where things meet the ground
		col *= sum;
		float far = clamp((distance(eye, p) - fog_d.x) / (fog_d.y - fog_d.x), 0.0, 1.0);
		col = mix(col, fog_c, far * fog_d.z);
		if (kind > 0.5) {
			float skim = clamp((eye.z - p.z - 8.0) / 22.0, 0.0, 1.0);
			t.a = mix(t.a, min(t.a, 0.72), skim);
		}
	}
	ALBEDO = col;
	%s
}
"""

const STAND_IN := "platform"

static var _places := {}
static var _solid: Shader
static var _clear: Shader

var snow := 0.0                # 0..1: how much of the ground and the ledges it covers; set before setup()
var right := 38.0              # the longer the lane, the further it is built; set before setup()
var shown := ""                # the place that was built: the one asked for, or the stand-in
var spec_: Dictionary
var room: SubViewport
var eye: Camera3D
var sheet: TextureRect
var mats: Array = []           # every lit material
var mats_all: Array[ShaderMaterial] = []
var lamps: Array = []          # {p: Vector3, c, r, power, kind, size}
var sky: MeshInstance3D
var burst := {"p": Vector3.ZERO, "c": Color.WHITE, "r": 1.0, "v": 0.0, "fade": 8.0}   # the light of a shot or a blast
var posts: Array = []          # [x, z, half width] of the columns: they hide the glow of lamps behind them
var spots := {}                # prop picture -> [[x, z, w, h], ...]
var sharp := 1.0               # picture size of the 3D view, and what else src/quality.gd saves on slow phones
var fine := true
var gone := Vector2.ZERO       # how far the ground under a moving place has gone (world units)
var go := 1.0                  # how fast a riding place rides, share of its usual speed
var car: TrainCar              # what a train is made of inside, when this place is one
var exit_x := INF              # a door out of the train; set before setup()
var deep := {}                 # a place of assets/data/depth.json: niches in the wall, mist, a second row; set before setup()
var trains := {}               # picture -> {cars, w, x, dir, on}: the trains of this place
var _rush: Array = []          # layers that rush past: [material, width, height, share of the speed]
var _twins: Array[MeshInstance3D] = []   # reflections under the floor
var _near: Array = []
var walls: Array = []          # the pieces of the painted wall: [left x, width, height, z, mirrored, from u, to u]
var dip := 0.0                 # 0..1: the current fails, the lamps go down; it comes back by itself
var bolt := 0.0                # lightning, 0..1
var _k := 100.0                # screen px per world unit at z = 0
var _mid := Vector2.ZERO


static func places() -> Dictionary:
	if _places.is_empty():
		_places = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/world.json"))
	return _places


## Are all the pictures of this place here?
static func here(key: String) -> bool:
	var d: Dictionary = places()[key]
	var all: Array = [d.floor, d.get("ceiling", d.floor), d.get("behind", d.floor)] + (d.get("props", []) as Array).slice(0, 1) + ([d.wall] if d.has("wall") else [])
	return all.all(func(l: Dictionary) -> bool: return ResourceLoader.exists(ART + String(l.tex) + ".webp"))


## Builds the place `key`.
func setup(key: String, _side := 0.0) -> void:
	if not here(key):   # its pictures are still on their way (src/packs.gd)
		key = STAND_IN
	shown = key
	spec_ = places()[key]
	if not deep.is_empty() and shown == key:
		spec_ = _deeper(spec_)
	cfg = {}
	for old in [_a, lamps, trains, _rush, posts, spots]:
		old.clear()
	_rng.seed = hash(key)
	if _solid == null:
		_solid = Shader.new()
		_solid.code = CODE % ["depth_draw_opaque", ""]
		_clear = Shader.new()
		_clear.code = CODE % ["blend_mix, depth_draw_never", "ALPHA = t.a;"]
	room = SubViewport.new()
	room.own_world_3d = true
	room.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	room.msaa_3d = Viewport.MSAA_DISABLED
	add_child(room)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(String(spec_.fog[0]))
	room.add_child(env)
	eye = Camera3D.new()
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.fov = rad_to_deg(2.0 * atan(HIGH * 0.5 / EYE))
	eye.far = 90.0
	eye.position = Vector3(3.0, 2.3, EYE)
	room.add_child(eye)
	eye.current = true
	sheet = TextureRect.new()
	sheet.texture = room.get_texture()
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.show_behind_parent = true
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	_build()
	for d in spec_.life:
		if d.kind == "train":
			_make_train(d)
	if spec_.has("line"):
		_make_train(spec_.line)
	_glow = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_light)
	add_child(_glow)
	for d in spec_.life:
		var a := _make_actor(d)
		if d.kind == "train":
			a.t = -float(d.every) * 0.35
		if d.kind == "bats":
			a.t = -float(d.every) * 0.5
		_a.append(a)
	look(3.0, 2.3)


# ---------------------------------------------------------------- building
## The same place with more room behind the fight. Nothing of the street itself moves.
func _deeper(plain: Dictionary) -> Dictionary:
	var s: Dictionary = plain.duplicate(true)
	if deep.has("floor"):
		s.floor.far = float(deep.floor)
	if deep.has("back") and s.has("mid"):
		s.mid.back = deep.back
	if deep.has("relief") and s.has("wall"):
		var most := 0.0
		for c in deep.relief:
			most = maxf(most, float(c[2]))
		s.floor.far = minf(float(s.floor.far), float(s.wall.z) - most)
		s.wall.relief = deep.relief
	return s


## Mist before the far end of the place: what is behind it is far away.
func _haze(z: float) -> void:
	var c := Color(String(deep.haze[0]))
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(c, 0.12 * float(deep.haze[1])), Color(c, 0.55 * float(deep.haze[1])), Color(c, float(deep.haze[1]))])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 4
	t.height = 64
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = t
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = 0
	var mi := MeshInstance3D.new()
	mi.mesh = _card(right - LEFT + 30.0, 9.0)
	mi.material_override = mat
	mi.position = Vector3((LEFT + right) * 0.5, 0, z)
	room.add_child(mi)


## The wall in pieces that stand back by turns: the flanks between them show how deep a niche is.
func _relief(wl: Dictionary, on_wall: Array) -> void:
	var w: float = float(wl.h) * _size(wl.tex).aspect()
	var most := 0.0
	for c in wl.relief:
		most = maxf(most, float(c[2]))
	for i in range(floori(LEFT / w), ceili(right / w)):
		var turned := posmod(i, 2) == 1
		for c in wl.relief:
			var a := float(c[0])
			var b := float(c[1])
			var wide := (b - a) * w
			var x := i * w + (1.0 - b if turned else a) * w + wide * 0.5
			var front := Rect2(b, 0, a - b, 1) if turned else Rect2(a, 0, b - a, 1)
			var z := float(wl.z) - float(c[2])
			if float(c[2]) < most:                  # the flank: a strip of the wall from its own edge
				_put(_block(wide, wl.h, most - float(c[2]), front, Rect2(b - 0.05, 0, 0.05, 1)), wl.tex, Vector3(x, 0, z), 0, false, true, {"half": wide})
			else:
				_put(_card(wide, wl.h, front), wl.tex, Vector3(x, 0, z), 0, false, true, {"half": wide, "dark": 0.86})
			on_wall.append([i * w, w, float(wl.h), z, turned, a, b])


## prio orders the see-through layers, far to near; mirror adds the reflection under the floor.
func _put(mesh: Mesh, tex: String, at: Vector3, prio: int, clear: bool, mirror: bool, more := {}) -> MeshInstance3D:
	var first: MeshInstance3D
	for m in ([1.0, -1.0] if mirror else [1.0]):
		var mat := ShaderMaterial.new()
		mat.shader = _clear if clear else _solid
		mat.render_priority = prio if m > 0.0 else prio - 60
		mat.set_shader_parameter("tex", load(ART + tex + ".webp"))
		mat.set_shader_parameter("ambient", _rgb(Color(String(spec_.ambient))) * float(more.get("dark", 1.0)))
		mat.set_shader_parameter("fog_c", _rgb(Color(String(spec_.fog[0]))))
		mat.set_shader_parameter("fog_d", Vector3(spec_.fog[1], spec_.fog[2], spec_.fog[3]))
		mat.set_shader_parameter("flip_y", m)
		mat.set_shader_parameter("snow", snow)
		mat.set_shader_parameter("kind", more.get("kind", 0.0))
		mat.set_shader_parameter("bump", 0.0 if m < 0.0 else more.get("bump", 1.0))
		mat.set_shader_parameter("part", more.get("part", Vector4(0, 0, 1, 1)))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(at.x, at.y * m, at.z)
		mi.scale = Vector3(-1.0 if more.get("flip", false) else 1.0, m, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(mi)
		if more.get("kind", 0.0) < 1.5:
			mats.append([mat, at.x - float(more.get("half", 100.0)), at.x + float(more.get("half", 100.0))])
		if m < 0.0:
			_twins.append(mi)
		mats_all.append(mat)
		if first == null:
			first = mi
	return first


## Takes a line of assets/data/quality.json.
func set_quality(q: Dictionary) -> void:
	sharp = float(q.sharp)
	fine = bool(q.fine)
	for t in _twins:
		t.visible = bool(q.mirror)
	for m in mats_all:
		m.set_shader_parameter("fine", fine)


func _rgb(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b) * 1.9


## A mesh of flat four-cornered faces: [corners from top left clockwise, normal, uv rect].
func _faces(list: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for f in list:
		var b := v.size()
		var r: Rect2 = f[2]
		for i in range(4):
			v.append(f[0][i])
			n.append(f[1])
		uv.append_array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## An upright picture standing on y = 0, centred on x.
func _card(w: float, h: float, uv := Rect2(0, 0, 1, 1)) -> ArrayMesh:
	return _faces([[[Vector3(-w / 2, h, 0), Vector3(w / 2, h, 0), Vector3(w / 2, 0, 0), Vector3(-w / 2, 0, 0)], Vector3.BACK, uv]])


## A box standing on y = 0 with its front at z = 0: the picture on the front, `side` of it on both flanks.
func _block(w: float, h: float, deep: float, front: Rect2, side: Rect2) -> ArrayMesh:
	var a := -w / 2
	var b := w / 2
	return _faces([
		[[Vector3(a, h, 0), Vector3(b, h, 0), Vector3(b, 0, 0), Vector3(a, 0, 0)], Vector3.BACK, front],
		[[Vector3(b, h, 0), Vector3(b, h, -deep), Vector3(b, 0, -deep), Vector3(b, 0, 0)], Vector3.RIGHT, side],
		[[Vector3(a, h, -deep), Vector3(a, h, 0), Vector3(a, 0, 0), Vector3(a, 0, -deep)], Vector3.LEFT, side]])


## The near half of a round column.
func _tube(w: float, h: float) -> ArrayMesh:
	var list := []
	var n := 9
	for i in range(n):
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var p0 := Vector3(-cos(u0 * PI), 0, sin(u0 * PI)) * w * 0.5
		var p1 := Vector3(-cos(u1 * PI), 0, sin(u1 * PI)) * w * 0.5
		var up := Vector3(0, h, 0)
		list.append([[p0 + up, p1 + up, p1, p0], (p0 + p1).normalized(), Rect2(0.5 - 0.5 * cos(u0 * PI), 0, 0.5 * (cos(u0 * PI) - cos(u1 * PI)), 1)])
	return _faces(list)


func _size(tex: String) -> Vector2:
	return (load(ART + tex + ".webp") as Texture2D).get_size()


func _plane(y: float, near: float, far: float, tile: float, down: bool) -> ArrayMesh:
	var nor := Vector3.DOWN if down else Vector3.UP
	return _faces([[[Vector3(LEFT, y, far), Vector3(right, y, far), Vector3(right, y, near), Vector3(LEFT, y, near)], nor,
		Rect2(LEFT / tile, far / tile, (right - LEFT) / tile, (near - far) / tile)]])


func _lamp_at(l: Dictionary, p: Vector3) -> void:
	lamps.append({"p": p, "c": Color(String(l.c)), "r": float(l.r), "power": float(l.p), "kind": l.kind, "size": float(l.size), "n": lamps.size()})


func _build() -> void:
	var far: float = spec_.floor.far
	if spec_.has("sky"):
		var s: Dictionary = spec_.sky
		var w: float = float(s.h) * _size(s.tex).aspect()
		sky = _put(_card(w * 3.0, s.h, Rect2(-1, 0, 3, 1)), s.tex, Vector3(0, s.y, -38.0), -128, false, false, {"kind": 2.0})
	if spec_.has("cars"):
		_layer(spec_.behind, false)
		car = TrainCar.new()
		car.exit_x = exit_x
		car.build(self)
	else:
		_put(_plane(0.0, 6.0, far, spec_.floor.tile, false), spec_.floor.tex, Vector3.ZERO, -40, true, false, {"kind": 1.0})
	var on_wall: Array = walls                       # [left x, width, height, z, mirrored]
	if spec_.has("wall"):
		var wl: Dictionary = spec_.wall
		var w: float = float(wl.h) * _size(wl.tex).aspect()
		var low: float = wl.get("y", 0.0)
		var glass: bool = spec_.has("behind")
		if glass:
			_layer(spec_.behind, false)
		var wall: MeshInstance3D = null
		if wl.has("relief"):
			_relief(wl, on_wall)
		else:
			wall = _layer(wl, glass or bool(wl.get("clear", false)))
		if spec_.has("move") and not glass:
			_rush.append([wall.material_override, w, float(wl.h), 1.0])
		var from := floori(LEFT / w)
		var to := ceili(right / w)
		if not _rush.is_empty() and not glass:       # whole pairs, so a lamp that leaves on one side comes in on the other
			from -= posmod(from, 2)
			to += posmod(to, 2)
		for i in range(from, to if wall != null else from):
			on_wall.append([i * w, w, float(wl.h), float(wl.z), posmod(i, 2) == 1, 0.0, 1.0, low])
	if spec_.has("mid"):
		var md: Dictionary = spec_.mid
		var w: float = float(md.h) * _size(md.tex).aspect()
		_put(_faces([[[Vector3(LEFT, md.h, 0), Vector3(right, md.h, 0), Vector3(right, 0, 0), Vector3(LEFT, 0, 0)], Vector3.BACK, Rect2(LEFT / w, 0, (right - LEFT) / w, 1)]]),
			md.tex, Vector3(0, 0, md.z), -20, true, true)
		if md.has("back"):                       # the same row again, further off in the mist
			var bw: float = float(md.back[1]) * _size(md.tex).aspect()
			var many := ceilf((right - LEFT + 36.0) / bw)
			_put(_card(bw * many, md.back[1], Rect2(0, 0, many, 1)), md.tex, Vector3((LEFT + right) * 0.5 + float(md.back[2]), 0, md.back[0]), -30, true, true)
		for i in range(floori(LEFT / w), ceili(right / w)):
			on_wall.append([i * w, w, float(md.h), float(md.z), posmod(i, 2) == 1])
	if spec_.has("blocks"):                      # houses with real sides, sky between them
		var bl: Dictionary = spec_.blocks
		var full: float = float(bl.h) * _size(bl.tex).aspect()
		var side := Rect2(bl.side[0], bl.side[1], bl.side[2], bl.side[3])
		var x := LEFT
		var i := 0
		while x < right:
			var c: Array = bl.cuts[i % bl.cuts.size()]
			var w: float = (float(c[1]) - float(c[0])) * full
			_put(_block(w, bl.h, bl.deep, Rect2(c[0], 0, float(c[1]) - float(c[0]), 1), side), bl.tex, Vector3(x + w / 2, 0, bl.z), 0, false, true, {"half": w})
			on_wall.append([x - float(c[0]) * full, full, float(bl.h), float(bl.z), false, c[0], c[1]])
			x += w + float(bl.gaps[i % bl.gaps.size()])
			i += 1
	if deep.has("haze"):
		_haze(float((spec_.get("wall", spec_.get("mid", spec_.get("blocks")))).z) + 0.4)
	if spec_.has("ceiling"):
		var ce: Dictionary = spec_.ceiling
		var y: float = spec_.wall.h
		_put(_plane(y, 6.0, far, ce.tile, true), ce.tex, Vector3.ZERO, 0, false, false, {"kind": 1.0, "dark": ce.dark, "bump": 0.4})
		var deep := 6.0 - far
		var beam := _faces([                     # a girder across the hall: belly and both flanks
			[[Vector3(-0.3, -0.5, -deep), Vector3(0.3, -0.5, -deep), Vector3(0.3, -0.5, 0), Vector3(-0.3, -0.5, 0)], Vector3.DOWN, Rect2(0, 0, 0.12, 3)],
			[[Vector3(0.3, 0, 0), Vector3(0.3, 0, -deep), Vector3(0.3, -0.5, -deep), Vector3(0.3, -0.5, 0)], Vector3.RIGHT, Rect2(0, 0, 3, 0.1)],
			[[Vector3(-0.3, 0, -deep), Vector3(-0.3, 0, 0), Vector3(-0.3, -0.5, 0), Vector3(-0.3, -0.5, -deep)], Vector3.LEFT, Rect2(0, 0, 3, 0.1)]])
		var bx := LEFT + 1.0
		while bx < right:
			_put(beam, ce.tex, Vector3(bx, y, 6.0), 0, false, false, {"dark": float(ce.dark) * 1.9, "half": 4.0, "bump": 0.4})
			bx += float(ce.beams)
	for so in spec_.get("solids", []):
		var sx: float = so.from
		while sx < right:
			var mesh := _tube(so.w, so.h) if so.get("round", false) else _block(so.w, so.h, so.w, Rect2(0, 0, 1, 1), Rect2(0, 0, 1, 1))
			var front: float = float(so.z) + (0.0 if so.get("round", false) else float(so.w) * 0.5)
			_put(mesh, so.tex, Vector3(sx, 0, front), 0, so.get("round", false), true, {"half": 1.0})
			_ground(sx, so.z, float(so.w) * 1.5)
			posts.append([sx, float(so.z) + float(so.w) * 0.5, float(so.w) * 0.5])
			sx += float(so.every)
	var list: Array = (spec_.props as Array).duplicate()
	var set_w := 34.0                             # long roads repeat the furniture, every second time the other way round
	for lap in range(1, ceili((right - 30.0) / set_w) + 1):
		for pr in spec_.props:
			var x: float = lap * set_w + (float(pr.x) if lap % 2 == 0 else 25.0 - float(pr.x))
			if x < right:
				list.append((pr as Dictionary).merged({"x": x, "flip": pr.get("flip", false) != (lap % 2 == 1)}, true))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.z) < float(b.z))
	for i in range(list.size()):
		var pr: Dictionary = list[i]
		var w: float = float(pr.h) * _size(pr.tex).aspect()
		var flip: bool = pr.get("flip", false)
		_put(_card(w, pr.h), pr.tex, Vector3(pr.x, 0, pr.z), 1 + i, true, true, {"flip": flip, "half": w * 0.5})
		_ground(pr.x, pr.z, w * 1.1)
		if not spots.has(pr.tex):
			spots[pr.tex] = []
		spots[pr.tex].append([float(pr.x), float(pr.z), w, float(pr.h)])
		for l in spec_.lamps:
			if l.get("prop", "") == pr.tex:
				_lamp_at(l, Vector3(float(pr.x) + (float(l.at[0]) - 0.5) * w * (-1.0 if flip else 1.0), (1.0 - float(l.at[1])) * float(pr.h), float(pr.z) + 0.35))
	for l in spec_.lamps:
		if not l.has("prop"):
			for p in _wall_points(l.at, on_wall):
				_lamp_at(l, p)
				if spec_.has("move"):
					lamps[-1].merge({"rides": not spec_.has("behind"), "x0": p.x, "y0": p.y})
	for d in spec_.life:                          # eyes and the ghost train look out of points on the wall
		if d.has("at"):
			var pts := _wall_points(d.at, on_wall)
			d["pts"] = pts


func _wall_points(at: Array, on_wall: Array) -> Array:
	var out := []
	for t in on_wall:
		var u: float = at[0]
		if t.size() > 5 and (u < float(t[5]) or u > float(t[6])):
			continue
		var x: float = t[0] + (1.0 - u if t[4] else u) * float(t[1])
		if x > LEFT and x < right or t.size() > 7 and spec_.has("move"):
			out.append(Vector3(x, (1.0 - float(at[1])) * float(t[2]) + (float(t[7]) if t.size() > 7 else 0.0), float(t[3]) + 0.5))
	return out


## A wall over the whole length of the place.
func _layer(d: Dictionary, clear: bool) -> MeshInstance3D:
	var w: float = float(d.h) * _size(d.tex).aspect()
	var low: float = d.get("y", 0.0)
	var mi := _put(_faces([[[Vector3(LEFT, d.h, 0), Vector3(right, d.h, 0), Vector3(right, 0, 0), Vector3(LEFT, 0, 0)], Vector3.BACK, Rect2(LEFT / w, 0, (right - LEFT) / w, 1)]]),
		d.tex, Vector3(0, low, d.z), -70 if clear else 0, clear, low == 0.0 and not clear)
	if d.has("rush"):
		_rush.append([mi.material_override, w, float(d.h), float(d.rush)])
	return mi


## The wagons of a train that can come by: {tex, h, z, cars}. They wait out of sight.
func _make_train(d: Dictionary) -> void:
	var w: float = float(d.h) * _size(d.tex).aspect()
	var cars: Array = []
	for i in range(int(d.cars)):
		cars.append(_put(_card(w, d.h), d.tex, Vector3(-999.0, float(d.get("y", 0.0)), d.z), 40 if float(d.z) > -2.0 else (-75 if spec_.has("cars") else 0), true, false, {"half": 1e6}))
	trains[d.tex] = {"cars": cars, "w": w, "x": -999.0, "dir": 1.0, "on": false, "len": w * cars.size(), "z": float(d.z), "h": float(d.h)}


## Puts the nose of a train at x; it runs towards dir.
func train_at(tex: String, x: float, dir: float) -> void:
	var t: Dictionary = trains[tex]
	t.x = x
	t.dir = dir
	t.on = true
	for i in range(t.cars.size()):
		var c: MeshInstance3D = t.cars[i]
		c.position.x = x - dir * (i + 0.5) * float(t.w)
		c.position.y = 0.03 * sin(clock * 31.0 + i * 1.7)
		c.scale.x = dir


func train_off(tex: String) -> void:
	trains[tex].on = false
	for c in trains[tex].cars:
		c.position.x = -999.0


## The dark patch a thing leaves on the floor it stands on.
func _ground(x: float, z: float, w: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w * 1.25, 1.1)
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = puff()
	mat.albedo_color = Color(0, 0, 0, 0.62)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = -39
	mi.material_override = mat
	mi.position = Vector3(x, 0.01, z + 0.1)
	mi.rotation.x = -PI / 2
	room.add_child(mi)


# ---------------------------------------------------------------- every frame
## Points the 3D camera where the flat camera of the game is.
func look(x: float, y: float) -> void:
	var vs := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	_k = vs.y / HIGH
	_mid = vs * 0.5
	var want := Vector2i((vs * sharp).round())
	if room.size != want:
		room.size = want
	sheet.size = vs
	eye.position = Vector3(x, y, EYE)
	if sky != null:
		sky.position.x = x * 0.86 + 1.5


## World point -> this canvas, px.
func at(p: Vector3) -> Vector2:
	var s := EYE / (EYE - p.z)
	return _mid + Vector2((p.x - eye.position.x) * s, -(p.y - eye.position.y) * s) * _k


func _scale_at(z: float) -> float:
	return EYE / (EYE - z) * _k


## True when a column stands between the eye and this point.
func _hidden(p: Vector3) -> bool:
	for s in posts:
		if s[1] > p.z:
			var x: float = eye.position.x + (p.x - eye.position.x) * (EYE - float(s[1])) / (EYE - p.z)
			if absf(x - float(s[0])) < float(s[2]):
				return true
	for key in trains:
		var t: Dictionary = trains[key]
		if t.on and t.z > p.z:
			var q := eye.position + (p - eye.position) * (EYE - float(t.z)) / (EYE - p.z)
			var back: float = (t.x - q.x) * t.dir
			if back > 0.0 and back < t.len and q.y < float(t.h) * 0.94:
				return true
	return false


## A shot or a blast lights the place for a moment.
func flare(x: float, y: float, c: Color, reach: float, power: float, fade := 9.0) -> void:
	if power >= burst.v:
		burst = {"p": Vector3(x, y, 0.4), "c": c, "r": reach, "v": power, "fade": fade}


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	clock += dt
	_fear = maxf(0.0, _fear - dt)
	rumble = 0.0
	if spec_.has("move"):
		_go(dt)
	for a in _a:
		a.t += dt
		_live(a, dt)
	burst.v = maxf(0.0, burst.v - dt * burst.fade * maxf(burst.v, 0.3))
	dip = maxf(0.0, dip - dt * 0.9)
	_light_up()
	queue_redraw()
	_glow.queue_redraw()


## The place rides on: what stands outside goes by, its lamps with it.
func _go(dt: float) -> void:
	gone += Vector2(spec_.move[0], spec_.move[1]) * dt * go
	rumble = float(spec_.get("rattle", 0.0)) * go
	for r in _rush:
		(r[0] as ShaderMaterial).set_shader_parameter("slide", Vector2(fposmod(gone.x * r[3] / r[1], 2.0), fposmod(gone.y * r[3] / r[2], 2.0)))
	if spec_.has("behind"):
		return
	var wl: Dictionary = spec_.wall
	var w: float = float(wl.h) * _size(wl.tex).aspect()
	var from := floori(LEFT / w)
	from -= posmod(from, 2)
	var to := ceili(right / w)
	to += posmod(to, 2)
	for l in lamps:
		if not l.get("rides", false):
			continue
		l.p.x = from * w + fposmod(float(l.x0) - gone.x - from * w, (to - from) * w)
		if gone.y != 0.0:                            # a shaft: the picture and its mirror image, one above the other
			var h: float = wl.h
			var low: float = wl.get("y", 0.0)
			var v := fposmod(float(l.y0) - low + gone.y, 2.0 * h)
			l.p.y = low + v
			l["off"] = v > h


## Gives the shader the strongest lights near the camera.
func _light_up() -> void:
	var cx := eye.position.x
	_near = lamps.filter(func(l: Dictionary) -> bool: return absf(l.p.x - cx) < 14.0 and not l.get("off", false))
	_near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a.p.x - cx) - a.r < absf(b.p.x - cx) - b.r)
	var pos := PackedVector4Array()
	var col := PackedVector3Array()
	pos.resize(LIGHTS)
	col.resize(LIGHTS)
	pos.fill(Vector4(0, 0, 0, 0.01))
	var n := 0
	if burst.v > 0.01:
		pos[0] = Vector4(burst.p.x, burst.p.y, burst.p.z, burst.r)
		col[0] = _rgb(burst.c) * burst.v
		n = 1
	for l in _near:
		l.v = _lamp(l.kind, l.n) * (1.0 - dip * (0.75 + 0.25 * sin(clock * 60.0)))
		if n < LIGHTS:
			pos[n] = Vector4(l.p.x, l.p.y, l.p.z, l.r)
			col[n] = _rgb(l.c) * float(l.power) * float(l.v) * clampf((14.0 - absf(l.p.x - cx)) / 3.0, 0.0, 1.0)
			n += 1
	for m in mats:
		if m[2] > cx - 14.0 and m[1] < cx + 14.0:
			m[0].set_shader_parameter("lp", pos)
			m[0].set_shader_parameter("lc", col)
			m[0].set_shader_parameter("eye", eye.position)


func _live(a: Dictionary, dt: float) -> void:
	var cx := eye.position.x
	match a.k:
		"tunnel":
			if a.t > 0.0:
				if a.t - dt <= 0.0:
					heard.emit("train")
				rumble = sin(clampf(a.t / 3.2, 0.0, 1.0) * PI)
			if a.t > 3.2:
				_again(a)
		"bats":
			if a.t > 0.0 and a.p.is_empty():
				heard.emit("bats")
				var dir := 1.0 if _rng.randf() < 0.5 else -1.0
				for i in range(_rng.randi_range(3, 6)):
					a.p.append([cx - dir * (11.0 + _rng.randf() * 3.0), float(a.d.y) + _rng.randf_range(-0.8, 0.8), dir * _rng.randf_range(2.6, 4.0), _rng.randf() * 9.0, float(a.d.z) + _rng.randf_range(-2.5, 1.5)])
			var gone := true
			for b in a.p:
				b[0] += b[2] * dt
				gone = gone and (b[0] - cx) * signf(b[2]) > 13.0
			if gone and not a.p.is_empty():
				a.p.clear()
				_again(a)
		"rat":
			if a.t > 0.0 and a.p.is_empty():
				var dir := 1.0 if _rng.randf() < 0.5 else -1.0
				a.p.append([cx - dir * 11.0, dir, 0.0])
			if not a.p.is_empty():
				var r: Array = a.p[0]
				var stop := fmod(clock, 3.1) < 0.7 and _fear <= 0.0
				r[2] = lerpf(r[2], 0.0 if stop else (5.0 if _fear > 0.0 else 3.0), minf(1.0, dt * 9.0))
				r[0] += r[1] * r[2] * dt
				if (r[0] - cx) * r[1] > 12.0:
					a.p.clear()
					_again(a)
		"crow", "eyes":
			_step(a, dt)
		"train":                                     # goes by behind everybody
			var tr: Dictionary = trains[a.d.tex]
			if car != null:                          # it comes whenever he steps out between two carriages
				var gap := TrainCar.gap_near(spec_.cars, car.walker)
				a["rest"] = float(a.get("rest", 0.0)) - dt
				if absf(car.walker - gap) < 1.7 and a.t <= 0.0 and (a.rest <= 0.0 or a.get("gap", INF) != gap) and go > 0.5:
					a.t = dt * 0.5
					a["gap"] = gap
					a["rest"] = 16.0
			if a.t > 0.0:
				if a.t - dt <= 0.0:
					heard.emit("train")
					a["dir"] = float(a.d.get("dir", 1.0 if _rng.randf() < 0.5 else -1.0))
					a["x"] = cx - float(a.dir) * 22.0
				a["x"] = float(a.x) + float(a.dir) * float(a.d.speed) * dt
				train_at(a.d.tex, a.x, a.dir)
				rumble = maxf(rumble, 0.6)
				if (float(a.x) - cx) * float(a.dir) > 22.0 + float(tr.len):
					train_off(a.d.tex)
					_again(a)
		"storm":                                     # a flash, a second weaker one, then the thunder
			if a.t > 0.0:
				if a.t - dt <= 0.0:
					heard.emit("thunder")
				bolt = maxf(0.0, 1.0 - a.t * 5.0) + (maxf(0.0, 1.0 - absf(a.t - 0.34) * 7.0) * 0.7)
				if a.t > 0.8:
					bolt = 0.0
					_again(a)


func _draw() -> void:
	var cx := eye.position.x if eye != null else 0.0
	for a in _a:
		var d: Dictionary = a.d
		match a.k:
			"fog":
				for p in a.p:
					var z: float = lerpf(-5.5, 0.6, p[1])
					var w: float = 3.2 + 3.0 * p[2]
					var span := 34.0
					var x: float = cx - span * 0.5 + fposmod(p[0] * span + clock * (0.12 + 0.2 * p[3]) - cx, span)
					var k := _scale_at(z)
					var edge: float = clampf((span * 0.5 - absf(x - cx)) / 4.0, 0.0, 1.0)
					_blob(self, at(Vector3(x, float(d.y) + 0.12 * sin(clock * 0.4 + p[3] * 9.0), z)), Vector2(w * k, float(d.h) * (0.7 + 0.4 * p[2]) * k), Color(a.c, float(d.a) * edge * (0.8 + 0.2 * sin(clock * 0.6 + p[2] * 9.0))), puff())
			"leaves":
				for p in a.p:
					var life: float = 8.0 + 5.0 * p[2]
					var u: float = fposmod(clock / life + p[3], 1.0)
					var z: float = lerpf(-5.0, 1.5, p[1])
					var x: float = cx - 11.0 + fposmod(p[0] * 22.0 + u * 4.0 + 0.5 * sin(clock * 1.6 + p[2] * 9.0) - cx, 22.0)
					var turn: float = clock * (1.2 + p[1] * 2.0) + p[2] * 9.0
					draw_set_transform(at(Vector3(x, 6.4 * (1.0 - u), z)), turn, Vector2(1.0, 0.3 + 0.7 * absf(sin(turn * 1.7))) * (0.6 + 0.5 * p[1]))
					draw_colored_polygon(PackedVector2Array([Vector2(-9, 0), Vector2(-2, -5), Vector2(9, 0), Vector2(-2, 5)]), Color((a.c as Color).darkened(p[2] * 0.5), clampf((1.0 - u) * 6.0, 0.0, 1.0)))
				draw_set_transform(Vector2.ZERO)
			"rain":
				var far := PackedVector2Array()
				var near := PackedVector2Array()
				var wind: float = d.wind
				for p in a.p:
					var z: float = lerpf(-6.0, 3.0, p[1])
					var u: float = fposmod(clock * (1.7 + 0.5 * p[2]) + p[3], 1.0)
					var y := 6.8 * (1.0 - u)
					var x: float = cx - 12.0 + fposmod(p[0] * 24.0 - wind * u - cx, 24.0)
					var w := at(Vector3(x, y, z))
					var tail := Vector2(wind * 0.055, -0.42) * _scale_at(z)
					if p[1] > 0.6:
						near.append_array([w, w + tail])
					else:
						far.append_array([w, w + tail])
					if u < 0.22 and p[1] < 0.75:         # where the one before it broke on the floor
						draw_set_transform(at(Vector3(x + wind * 0.2, 0.0, z)), 0.0, Vector2(1.0, 0.28))
						draw_arc(Vector2.ZERO, 3.0 + 60.0 * u, 0.0, TAU, 10, Color(a.c, 0.5 * (1.0 - u / 0.22)), 2.0)
						draw_set_transform(Vector2.ZERO)
				if not far.is_empty():
					draw_multiline(far, Color(a.c, float(d.a)), 1.6)
				if not near.is_empty():
					draw_multiline(near, Color(a.c, float(d.a) * 1.3), 2.6)
			"steam":                                     # white breath out of the floor and the pipes
				for i in range(int(ceilf((right - LEFT) / float(d.gap)))):
					var x: float = LEFT + (i + 0.5) * float(d.gap)
					if absf(x - cx) > 12.0:
						continue
					var gust := clampf(sin(clock * 0.8 + i * 2.1) * 2.0, 0.0, 1.0)
					for p in a.p:
						var u: float = fposmod(clock * 0.42 + p[3], 1.0)
						_blob(self, at(Vector3(x + (p[0] - 0.5) * 0.3 + 0.7 * u * u, 0.1 + u * 2.8, d.z)), Vector2.ONE * (0.12 + 0.6 * u) * _k, Color(a.c, float(d.a) * gust * sin(u * PI)), puff())
			"drops":
				for p in a.p:
					var x: float = cx - 10.0 + fposmod(p[0] * 20.0 - cx, 20.0)
					var z: float = lerpf(-5.0, 1.0, p[1])
					var t: float = fposmod(clock + p[2] * 7.0, 2.2 + 2.0 * p[3])
					var y := 6.4 - 8.0 * t * t
					if y > 0.0:
						draw_line(at(Vector3(x, y, z)), at(Vector3(x, y + 0.05 + 0.3 * t, z)), Color(a.c, 0.5), 2.0)
					elif t < 1.35:
						var su := (t - sqrt(0.8)) / 0.45
						draw_set_transform(at(Vector3(x, 0.0, z)), 0.0, Vector2(1.0, 0.25))
						draw_arc(Vector2.ZERO, 5.0 + 24.0 * su, 0.0, TAU, 18, Color(a.c, 0.6 * (1.0 - su)), 2.5)
						draw_set_transform(Vector2.ZERO)
			"smoke":
				for s in spots.get(d.tex, []):
					if absf(s[0] - cx) > 13.0:
						continue
					for p in a.p:
						var u: float = fposmod(clock * 0.16 + p[3], 1.0)
						_blob(self, at(Vector3(float(s[0]) + (p[0] - 0.5) * 0.3 + u * u * 0.9, float(s[3]) + u * 3.4, s[1])), Vector2.ONE * (0.18 + 0.7 * u) * _k, Color(0.12, 0.08, 0.12, 0.3 * sin(u * PI)), puff())
			"draft":                                     # streaks of air past a moving roof
				for p in a.p:
					var z: float = lerpf(-3.0, 2.5, p[1])
					var x: float = cx - 14.0 + fposmod(p[0] * 28.0 - float(spec_.move[0]) * (1.0 + 0.8 * p[2]) * clock - cx, 28.0)
					var y: float = 0.4 + 5.8 * p[3]
					if spec_.move[0] != 0.0:
						draw_line(at(Vector3(x, y, z)), at(Vector3(x + 1.2 + 1.6 * p[2], y, z)), Color(a.c, float(d.a)), 2.0)
					else:
						y = -1.0 + fposmod(p[3] * 9.0 + float(spec_.move[1]) * (1.0 + 0.8 * p[2]) * clock, 9.0)
						draw_line(at(Vector3(x, y, z)), at(Vector3(x, y - 0.8 - 0.8 * p[2], z)), Color(a.c, float(d.a)), 2.0)
			"bats":
				for b in a.p:
					_bat(at(Vector3(b[0], b[1] + 0.18 * sin(clock * 2.4 + b[3]), b[4])), sin(clock * 17.0 + b[3]), 0.16 * _scale_at(b[4]), signf(b[2]))
			"rat":
				if not a.p.is_empty():
					_rat(at(Vector3(a.p[0][0], 0.0, d.z)), a.p[0][1], a.p[0][2] * 85.0)
			"crow":
				if absf(float(d.x) - cx) < 14.0:
					var c := at(Vector3(d.x, d.y, d.z))
					_crow({"d": {"x": c.x, "y": c.y}, "p": a.p})


## Everything that shines, drawn additively over the 3D picture.
func _draw_light() -> void:
	var cx := eye.position.x
	for l in _near:
		if _hidden(l.p):
			continue
		var c := at(l.p)
		var k := _scale_at(l.p.z) * float(l.size)
		var v: float = l.v
		_blob(_glow, c, Vector2.ONE * k * 1.5, Color(l.c, 0.20 * v * v))
		_blob(_glow, c, Vector2.ONE * k * 0.5, Color(l.c, 0.34 * v * v))
	if burst.v > 0.02:
		_blob(_glow, at(burst.p), Vector2(1.6, 1.0) * float(burst.r) * 0.55 * _k, Color(burst.c, minf(0.16, 0.07 * burst.v)))
	if bolt > 0.01:
		_glow.draw_rect(Rect2(Vector2.ZERO, _mid * 2.0), Color(0.62, 0.72, 1.0, 0.42 * bolt))
	for key in trains:                               # the headlight and the lit windows on the ground
		var t: Dictionary = trains[key]
		if t.on:
			var nose := at(Vector3(t.x, 1.1, t.z))
			_blob(_glow, nose, Vector2.ONE * 1.5 * _k, Color(1.0, 0.92, 0.7, 0.75))
			_blob(_glow, nose + Vector2(float(t.dir) * 2.6 * _k, 0), Vector2(3.6, 0.9) * _k, Color(1.0, 0.92, 0.7, 0.4))
			_blob(_glow, at(Vector3(float(t.x) - float(t.dir) * float(t.len) * 0.5, 0.0, t.z)), Vector2(float(t.len) * 0.55, 0.7) * _k, Color(1.0, 0.8, 0.5, 0.35))
	for a in _a:
		var d: Dictionary = a.d
		match a.k:
			"shafts":                                    # dusty light falling from the lamps to the floor
				for l in _near:
					if l.p.y < 2.5 or l.kind == "pulse" or _hidden(l.p):
						continue
					var top := at(l.p)
					var foot := at(Vector3(l.p.x, 0.0, l.p.z + 0.6))
					var w: float = 0.18 * _k
					var sw := 0.12 * _k * sin(clock * 0.5 + l.p.x)
					var c0 := Color(l.c, float(d.a) * float(l.v))
					_glow.draw_polygon(PackedVector2Array([top + Vector2(-w, 0), top + Vector2(w, 0), foot + Vector2(w * 7.0 + sw, 0), foot + Vector2(-w * 7.0 + sw, 0)]), PackedColorArray([c0, c0, Color(l.c, 0.0), Color(l.c, 0.0)]))
			"sparks":                                    # a broken cable spits
				for i in range(int(ceilf((right - LEFT) / float(d.gap)))):
					var x: float = LEFT + (i + 0.35) * float(d.gap)
					var u: float = fposmod(clock * 0.31 + i * 0.37, 1.0) * 6.0
					if absf(x - cx) > 12.0 or u > 1.0:
						continue
					var o := at(Vector3(x, d.y, d.z))
					_blob(_glow, o, Vector2.ONE * 60.0 * (1.0 - u), Color(0.7, 0.85, 1.0, 0.8 * (1.0 - u)))
					for p in a.p:
						var v := Vector2((p[0] - 0.5) * 3.4, (p[1] - 0.2) * 2.0)
						var q := Vector2(v.x * u, v.y * u - 3.4 * u * u) * _k
						var q0 := Vector2(v.x * (u - 0.06), v.y * (u - 0.06) - 3.4 * (u - 0.06) * (u - 0.06)) * _k
						_glow.draw_line(o + Vector2(q.x, -q.y), o + Vector2(q0.x, -q0.y), Color(1.0, 0.85, 0.5, 1.0 - u), 2.5)
			"embers":
				for s in spots.get(d.tex, []):
					if absf(s[0] - cx) > 13.0:
						continue
					for p in a.p:
						var u: float = fposmod(clock * (0.25 + 0.3 * p[1]) + p[3], 1.0)
						var pos := Vector3(float(s[0]) + (p[0] - 0.5) * float(s[2]) * 0.7 + 0.25 * sin(u * 7.0 + p[2] * 9.0) * u + 0.5 * u * u, float(s[3]) * 0.8 + u * 2.6 * (0.5 + 0.5 * p[2]), s[1])
						_blob(_glow, at(pos), Vector2.ONE * (7.0 - 4.0 * u), Color(1.0, 0.75 - 0.45 * u, 0.2, 1.0 - u))
			"motes":
				for p in a.p:
					var z: float = lerpf(-5.0, 2.0, p[1])
					var x: float = cx - 10.0 + fposmod(p[0] * 20.0 + clock * (0.06 + 0.1 * p[2]) - cx, 20.0)
					_blob(_glow, at(Vector3(x, 0.4 + 4.6 * p[3] + 0.16 * sin(clock * 0.7 + p[3] * 9.0), z)), Vector2.ONE * (2.0 + 2.6 * p[2]), Color(a.c, 0.24 + 0.2 * sin(clock * 1.5 + p[3] * 20.0)))
			"wisps":
				for p in a.p:
					var x: float = cx - 12.0 + fposmod(p[0] * 24.0 - cx, 24.0) + 1.6 * sin(clock * (0.2 + 0.1 * p[2]) + p[0] * 9.0)
					var pos := at(Vector3(x, 1.0 + 1.6 * p[1] + 0.3 * sin(clock * 0.8 + p[3] * 9.0), lerpf(-5.5, -2.0, p[2])))
					var v: float = 0.55 + 0.45 * sin(clock * 2.0 + p[3] * 20.0)
					_blob(_glow, pos, Vector2.ONE * 30.0, Color(a.c, 0.35 * v))
					_blob(_glow, pos, Vector2.ONE * 7.0, Color(1, 1, 1, 0.8 * v))
			"eyes":
				var open: float = clampf(a.t * 3.0, 0.0, 1.0) * clampf((float(d.every) - a.t) * 4.0, 0.0, 1.0)
				if fmod(clock + float(d.every), 2.7) < 0.13 or _fear > 0.0:
					open = 0.0
				if open > 0.0:
					for w in d.pts:
						if _hidden(w):
							continue
						for s in [-0.09, 0.09]:
							var c := at(w + Vector3(s, 0, 0))
							_blob(_glow, c, Vector2(9, 9), Color(a.c, 0.5 * open))
							_blob(_glow, c, Vector2(3.6, 3.6 * open), Color(1, 1, 0.8, open))
			"tunnel":
				if a.t > 0.0:
					var u: float = a.t / 3.2
					var near := u * u
					var v := clampf(u * 4.0, 0.0, 1.0) * clampf((1.0 - u) * 6.0, 0.0, 1.0)
					for w in d.pts:
						if absf(w.x - cx) > 13.0:
							continue
						for s in [-1.0, 1.0]:
							var h := at(w + Vector3(s * (0.06 + 0.5 * near), -0.4 * near, 0))
							_blob(_glow, h, Vector2.ONE * (12.0 + 70.0 * near), Color(1.0, 0.93, 0.7, 0.9 * v))
							_blob(_glow, h, Vector2.ONE * (4.0 + 14.0 * near), Color(1, 1, 1, v))
						_blob(_glow, at(w), Vector2(2.3, 2.0) * _k, Color(1.0, 0.85, 0.5, 0.45 * near * v))
