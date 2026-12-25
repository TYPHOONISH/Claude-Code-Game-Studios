## An enemy as whole drawn poses (tools/make_enemies.py): eight pictures of the gait, eight of the fight and the fall,
## and four loose parts for the way it comes to pieces. The game feeds it with distance walked, wind-up, blow and flinch.
extends Node3D

const HeroCast := preload("res://src/hero_cast.gd")
const DIR := "res://assets/sprites/cast/enemies/"
# pictures of the "act" sheet
enum {IDLE, WIND, HIT, HURT, THROWN, DEAD, HEADLESS, HEADLESS_DEAD}
# pictures of the "parts" sheet
const PARTS := {"head": 0, "arm_f": 1, "arm_b": 1, "leg_f": 2, "leg_b": 2, "torso": 3}
# pictures of the "torn" sheet (18+): four steps without the near arm, two of crawling, a bite, the body on the ground
enum {T_WALK, T_CRAWL = 4, T_CRAWL2, T_BITE, T_DEAD}
# pictures of the "feed" sheet: it drops upon the fallen, bends low over him, tugs
enum {F_DROP, F_LOW, F_TUG}
# pictures of the "bits" sheet (18+): ragged pieces with bones
const BITS := {"head": 0, "arm_f": 1, "arm_b": 1, "leg_f": 2, "leg_b": 3, "torso": 4}
const LAND := 0.34                 # share of the dying time spent in the air
const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 part;                  // uv rect of this pose
uniform vec2 span = vec2(1.0);      // its size, world units
uniform float sway = 0.0;           // the top trails behind the feet, world units
uniform vec4 tint : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform float wounds = 0.0;         // 0..1: blood soaks through as the hits add up
uniform float gone = 0.0;           // 0..1: crumbles away
uniform float grain = 0.0;
uniform sampler2D coat : source_color, filter_linear_mipmap, repeat_enable;   // ice, lava, sea... over the body
uniform float coated = 0.0;
uniform vec4 gun = vec4(0.0);       // the barrels of the robot, uv: root, top, the gap between them, bottom
uniform vec2 slide = vec2(0.0);     // how far the upper and the lower one have run back, uv
uniform vec2 hot = vec2(0.0);       // how brightly each burns after its shot
uniform float ground = -100.0;      // nothing of it is seen below this height, world units: it is still in the hole
varying vec2 at;
varying float high;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1.0, 0.0)), f.x), mix(rnd(i + vec2(0.0, 1.0)), rnd(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	at = VERTEX.xy * span + vec2(grain);
	VERTEX.x += sway * (1.0 + VERTEX.y) / span.x;
	UV = part.xy + UV * part.zw;
	high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	vec2 uv = UV;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float burn = 0.0;
	float dark = 1.0;
	float lip = part.z * 0.045;       // the edge of the housing is not straight: the barrel is seen through its notches
	vec4 c = textureGrad(sheet, uv, dx, dy);
	if (gun.w > 0.0 && uv.x > gun.x - lip && uv.y > gun.y && uv.y < gun.w) {     // a barrel slips into its housing, the body stands
		float run = uv.y < gun.z ? slide.x : slide.y;
		burn = uv.y < gun.z ? hot.x : hot.y;
		vec4 b = textureGrad(sheet, uv + vec2(run, 0.0), dx, dy);
		b.a *= step(uv.x + run, part.x + part.z);
		dark = mix(1.0, smoothstep(-lip * 0.6, lip * 1.1, uv.x - gun.x), min(1.0, burn * 3.0));
		b.rgb *= 0.12 + 0.88 * dark;
		c = uv.x > gun.x ? b : mix(b, c, c.a);
	}
	c.rgb += vec3(0.35, 0.5, 0.4) * burn * dark * smoothstep(0.1, 0.4, c.b - c.r);
	float lum = max(c.r, max(c.g, c.b));
	float spot = step(1.0 - wounds * 0.42, noise(at * 4.5)) * smoothstep(0.12, 0.2, lum);
	vec3 col = mix(c.rgb * tint.rgb, vec3(0.5, 0.02, 0.07) * (0.45 + lum * 0.7), spot * 0.85);
	if (coated > 0.0) {
		float edge = smoothstep(1.02 - coated * 1.1, 1.18 - coated * 1.1, noise(at * 2.6) * 0.75 + 0.2);
		col = mix(col, texture(coat, at * 0.42).rgb * (0.4 + 0.95 * lum) + vec3(0.12) * smoothstep(0.45, 0.8, lum), edge * smoothstep(0.05, 0.16, lum) * 0.88);
	}
	ALBEDO = mix(col, vec3(1.0, 0.92, 0.88), flash);
	ALPHA = c.a * tint.a * step(gone, noise(at * 14.0) * 0.98 + 0.015) * step(ground, high);
}
"""

static var _data := {}
static var _shader: Shader
static var _cold: Array = []
static var adult := false       # the torn pictures are loaded only for the 18+ mode

var stood := Vector3(0.0, 0.0, 1.0)      # how the body is drawn now: moved aside, turned, stretched
var kind := ""
var cfg := {}                 # its line of assets/data/cast_enemies.json
var ps := 0.01                # world units per picture px
var phase := 0.0              # 0..1 through the gait
var clock := 0.0
var walk_w := 0.0
var strike := 1.0             # 0 at the moment of the blow .. 1 done
var hurt := 0.0
var shown := ""               # sheet and picture shown now, for tests
var headless := false
var torn := ""                # what it has lost and lives on without: "arm" or "legs"
var stance := ""             # a pose that is held: "pods", "land" or "open" (the robot)
var squeeze := 1.0            # how wide it is drawn: whoever comes out of the depth of a door is still small
var feed := false             # on its knees over the fallen
var tugs := 0                 # how often it has torn at him
var burst := false            # nothing left but the pieces
var end := ""                 # a death of its own: ash, void... (assets/data/shots.json)
var _coat := ""
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _snap := 0.0
var _flinch := 0.0            # rest before the next flinch may show
var _drag := 0.0
var _fed := 0.0
var _slide := [0.0, 0.0]      # the barrels of the robot, 1: run all the way back
var _side := 0                # which of them fires next
var _pic := {}                # the picture shown now, a line of cfg
var _foot := Vector2.ZERO     # and where its foot point stands


## The file of one sheet of a kind: "walk", "act", "parts"...
static func file(k: String, sheet: String) -> String:
	return "%s%s_%s.%s" % [DIR, k, sheet, data().get(k, {}).get("ext", "png")]


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/cast_enemies.json"))
	return _data


## Names the enemies of the coming run: their pictures get loaded bit by bit, those of the others are let go.
static func expect(kinds: Array) -> void:
	_cold.clear()
	kinds = kinds.map(func(k: String) -> String: return data().get(k, {}).get("as", k))
	for k in data():
		for s in ["bits", "torn", "parts", "feed", "act", "walk"]:
			if not data()[k].has(s):
				continue
			if s in ["bits", "torn"] and not adult:
				continue
			var path: String = file(k, s)
			if k in kinds:
				if not HeroCast._tex.has(path):
					_cold.append(path)
			else:
				HeroCast._tex.erase(path)


## How many pictures are still to be loaded.
static func left() -> int:
	return _cold.size()


## Adds more pictures to be loaded before the fight.
static func also(paths: Array) -> void:
	for p in paths:
		if not HeroCast._tex.has(p):
			_cold.append(p)


## Loads the next expected picture, so no wave starts with a hitch; false when all are there.
static func warm() -> bool:
	if _cold.is_empty():
		return false
	HeroCast.picture(_cold.pop_back())
	return true


func setup(what: String, height: float) -> void:
	kind = data()[what].get("as", what)            # the small ones wear the pictures of the big
	cfg = data()[kind]
	ps = height / float(cfg.tall)
	_mi = _layer()
	_mat = _mi.material_override
	add_child(_mi)
	_mat.set_shader_parameter("grain", randf() * 50.0)
	_show(_mi, "act", IDLE, Vector2.ZERO)


static func _layer() -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.center_offset = Vector3(0.5, -0.5, 0.0)
	q.subdivide_depth = 6
	q.custom_aabb = AABB(Vector3(-6, -6, -1), Vector3(12, 12, 2))
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _shader
	mi.material_override = m
	return mi


func set_tint(c: Color) -> void:
	_mat.set_shader_parameter("tint", c)


## Hides whatever of it is below this height (world units): it climbs out of a hole.
func set_ground(y: float) -> void:
	_mat.set_shader_parameter("ground", y)


func set_flash(w: float) -> void:
	_mat.set_shader_parameter("flash", w)


## Covers it with a painted material of assets/fx: "ice", "lava"...; `w` 0..1 how much of it.
func set_coat(tex: String, w: float) -> void:
	if tex == "":
		w = 0.0
	elif tex != _coat:
		_coat = tex
		_mat.set_shader_parameter("coat", load("res://assets/fx/%s.webp" % tex))
	_mat.set_shader_parameter("coated", w)


## How battered it looks, 0 whole .. 1 nearly dead.
func set_wounds(w: float) -> void:
	_mat.set_shader_parameter("wounds", w)


## A shot of the robot: the barrel whose turn it is runs back and comes forward again, nothing else moves.
## Gives the end of that barrel, world units from the foot point.
func fire() -> Vector2:
	var i := _side
	_side = 1 - _side
	_slide[i] = 1.0
	var g: Array = _pic.gun
	return _foot + Vector2(_pic.rect[2] - _pic.at[0], _pic.at[1] - (g[1 + i] + g[2 + i]) * 0.5) * ps


## Puts one picture with its foot point at `at` (world units), turned and stretched around it.
func _show(mi: MeshInstance3D, sheet: String, i: int, at: Vector2, turn := 0.0, tall := 1.0, sway := 0.0) -> void:
	var f: Dictionary = cfg[sheet][i]
	var t := HeroCast.picture(file(kind, sheet))
	var r: Array = f.rect
	var m: ShaderMaterial = mi.material_override
	var size := Vector2(r[2] / sqrt(tall), r[3] * tall) * ps
	m.set_shader_parameter("sheet", t)
	m.set_shader_parameter("part", Vector4(r[0] / t.get_width(), r[1] / t.get_height(), r[2] / t.get_width(), r[3] / t.get_height()))
	m.set_shader_parameter("span", size)
	m.set_shader_parameter("sway", sway)
	var corner := Vector2(-f.at[0] / sqrt(tall), f.at[1] * tall) * ps
	mi.transform = Transform3D(Basis(Vector3.BACK, turn), Vector3(at.x, at.y, 0.0)) * Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3(corner.x, corner.y, 0.0))
	if mi == _mi:
		stood = Vector3(at.x, turn, tall)
		var now := sheet + str(i)
		if now != shown and not (sheet == "walk" and shown.begins_with("walk")):
			_snap = 1.0
		shown = now
		if f.has("gun"):
			_pic = f
			_foot = at
			var w := Vector2(t.get_width(), t.get_height())
			var travel := float(cfg.recoil) / w.x
			m.set_shader_parameter("gun", Vector4((r[0] + f.gun[0]) / w.x, (r[1] + f.gun[1]) / w.y, (r[1] + f.gun[2]) / w.y, (r[1] + f.gun[3]) / w.y))
			m.set_shader_parameter("slide", Vector2(_slide[0], _slide[1]) * travel)
			m.set_shader_parameter("hot", Vector2(_slide[0], _slide[1]))


## One frame of a living enemy. fwd: distance walked forward (world units); wind: 0..1 readiness of the next blow.
func animate(dt: float, moving: bool, fwd: float, wind: float) -> void:
	clock += dt
	strike = minf(1.0, strike + dt / float(cfg.strike_time))
	if hurt >= 1.0 and _flinch <= 0.0:
		_flinch = 0.55
	hurt = maxf(0.0, hurt - dt * 5.0)
	_flinch = maxf(0.0, _flinch - dt)
	_snap = maxf(0.0, _snap - dt * 7.0) if not cfg.has("recoil") else 0.0      # steel does not squash
	for n in 2:
		_slide[n] = move_toward(_slide[n], 0.0, dt / float(cfg.get("return", 0.3)))
	walk_w = move_toward(walk_w, 1.0 if moving else 0.0, dt * 7.0)
	phase = fposmod(phase + fwd / float(cfg.stride), 1.0)
	_drag = lerpf(_drag, clampf(fwd / maxf(dt, 0.001) * 0.06, -0.2, 0.2), minf(1.0, dt * 6.0))
	var breath := sin(clock * float(cfg.breath))
	var at := Vector2(0.0, float(cfg.get("float", 0.0)) * (1.0 + 0.45 * breath))
	var turn := 0.0
	var tall := 1.0 + breath * 0.012 * (1.0 - walk_w)
	var sheet := "act"
	var i := IDLE
	if strike < 0.6:
		i = HIT
		at.x += sin(minf(strike / 0.2, 1.0) * PI * 0.5) * 0.22
		turn = -0.05 * _snap
	elif wind > 0.2:
		i = WIND
		at.x -= wind * 0.12
		turn = 0.06 * wind + sin(clock * 46.0) * 0.012 * wind      # it shakes before the blow
		tall += 0.05 * wind
	elif _flinch > 0.38:
		i = HURT
	elif walk_w > 0.3:
		sheet = "walk"
		var n: int = cfg.walk.size()
		i = int((phase if not cfg.has("float") else fposmod(clock * 0.9, 1.0)) * n) % n
		at.y += absf(sin(phase * TAU)) * float(cfg.bob)
		turn = sin(phase * TAU) * float(cfg.rock)
		tall += sin(phase * 2.0 * TAU) * 0.012
	if stance != "":
		sheet = "act"
		i = {"pods": WIND, "land": THROWN, "open": HEADLESS_DEAD}[stance]
		turn = 0.0
		at = Vector2.ZERO
	_fed = _fed + dt if feed else 0.0
	if feed and torn == "" and cfg.has("feed"):
		sheet = "feed"
		at = Vector2.ZERO
		turn = 0.0
		var p := fposmod(_fed * 1.25 + 0.55, 1.0)
		if _fed < 0.2:
			i = F_DROP
			tall = 1.0
		elif p < 0.64:                             # head down, busy
			i = F_LOW
			at.x = sin(clock * 24.0) * 0.018
			tall = 1.0 + 0.035 * sin(clock * 12.0)
		else:
			if shown != "feed%d" % F_TUG:
				tugs += 1
			i = F_TUG
			turn = 0.07 * sin((p - 0.64) / 0.36 * PI)
			tall = 1.0
	elif feed and torn == "arm":
		strike = 0.0 if fposmod(_fed, 0.9) < 0.5 else 1.0
	if torn == "legs":                             # drags itself on its hands
		sheet = "torn"
		i = T_CRAWL2 if strike < 0.6 or feed and fposmod(_fed, 0.7) < 0.4 or fposmod(phase * 2.0, 1.0) > 0.5 else T_CRAWL
		at = Vector2(sin(phase * 2.0 * TAU) * 0.06, 0.0)
		turn = 0.0
		tall = 1.0 + 0.03 * sin(phase * 2.0 * TAU)
	elif torn == "arm":
		sheet = "torn"
		i = T_BITE if strike < 0.6 else (T_WALK + int(phase * 8.0) % 4 if walk_w > 0.3 else T_WALK + 1)
	at.x -= hurt * 0.08
	turn += hurt * 0.09
	tall *= 1.0 - 0.07 * _snap * _snap
	_show(_mi, sheet, i, at, turn, tall, -_drag * walk_w + 0.02 * breath)


## One frame of dying, k = 0..1: thrown on its back (or staggering without a head), a bounce, then it crumbles.
func animate_death(dt: float, k: float) -> void:
	clock += dt
	set_flash(maxf(0.0, 0.8 - k * 14.0))
	_mi.visible = not burst
	if burst:
		return
	if end == "void":                              # sucked into a point
		var u := clampf(k / 0.42, 0.0, 1.0)
		_show(_mi, "act", THROWN, Vector2(0.0, 1.1 * u), u * u * 7.0, 1.0)
		_mi.scale = _mi.scale * maxf(0.01, 1.0 - u * u)
		_mi.visible = u < 1.0
		return
	if end == "ash":                               # chars and falls to dust on its feet
		set_coat("lava", maxf(0.0, 0.8 - k * 2.6))
		set_tint(Color.WHITE.lerp(Color(0.1, 0.08, 0.1), clampf(k * 7.0, 0.0, 1.0)))
		_show(_mi, "act", HURT, Vector2.ZERO, 0.05 * sin(k * 40.0) * (1.0 - k), 1.0 - 0.25 * k)
		_mat.set_shader_parameter("gone", clampf((k - 0.12) / 0.5, 0.0, 1.0))
		return
	if end != "":
		_mat.set_shader_parameter("coated", 0.85)
	_snap = maxf(0.0, _snap - dt * 7.0)
	var lands := 0.5 if headless else LAND
	if k < lands:
		var u := k / lands
		if headless:                               # two more steps, then it folds
			_show(_mi, "act", HEADLESS, Vector2(sin(u * 9.0) * 0.08, 0.0), sin(u * 11.0) * 0.07 + u * u * 0.5, 1.0 - 0.06 * u)
		else:
			_show(_mi, "torn" if torn != "" else "act", T_DEAD if torn != "" else THROWN, Vector2(-0.35 * u, sin(u * PI) * 0.55 + (1.0 - u) * 0.35), lerpf(-0.3, 0.12, u))
	else:
		var b := clampf((k - lands) / 0.14, 0.0, 1.0)
		_show(_mi, "torn" if torn != "" and not headless else "act", HEADLESS_DEAD if headless else (T_DEAD if torn != "" else DEAD), Vector2(-0.35, sin(b * PI) * 0.12), 0.0, 1.0 - 0.2 * sin(b * PI))
	_mat.set_shader_parameter("gone", clampf((k - 0.78) / 0.22, 0.0, 1.0))


## Can it lose a limb and go on? Only with drawn wounds.
func can_tear() -> bool:
	return adult and torn == "" and cfg.has("torn")


## A loose part of this body, ready to fly: metas "mat", "at" (where it came from) and "size" (how high it lies).
func piece(part: String) -> Node3D:
	var ragged: bool = adult and cfg.has("bits")
	var sheet := "bits" if ragged else "parts"
	var i: int = (BITS if ragged else PARTS)[part]
	var f: Dictionary = cfg[sheet][i]
	var limb := Node3D.new()
	var mi := _layer()
	limb.add_child(mi)
	_show(mi, sheet, i, Vector2.ZERO)
	var h: float = float(cfg.tall) * ps
	var where: Vector2 = {"head": Vector2(0.1, 0.85), "torso": Vector2(0.0, 0.55), "arm_f": Vector2(0.2, 0.6), "arm_b": Vector2(-0.15, 0.6)}.get(part, Vector2(0.1 if part == "leg_f" else -0.1, 0.25))
	limb.set_meta("mat", mi.material_override)
	limb.set_meta("at", Vector3(where.x * h * 0.5, where.y * h, 0.0))
	limb.set_meta("size", minf(f.rect[2], f.rect[3]) * ps * 0.42)
	limb.set_meta("upright", f.rect[3] > f.rect[2])
	return limb
