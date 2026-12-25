## The hero as whole drawn poses (tools/make_hero.py): one picture of the upper body with the weapon in both hands,
## laid at the belt buckle over one picture of the coat tails and legs. No arm is ever a part of its own.
## The game sets the inputs below each frame; tick() and solve() pick the pictures and report reload events.
extends Node3D

const DIR := "res://assets/sprites/cast/"
const SKINS := DIR + "skins/"
const PROPS := "res://assets/sprites/props/"
# drawing order against the other see-through pictures
const Z_LOW := 10.0
const Z_UP := 12.0
const Z_SKIN := 12.2
# upper pictures of a gun
enum {CARRY, AIM, GRIP, FRESH, PUSH, RACK}
# lower pictures of the "stand" sheet
enum {STAND, BRACED, LUNGE, DASH, CROUCH, STAGGER}
# pictures of the "sly" sheet: 0-3 a cut from the knee, 4-5 of a lying one, then empty hands
const TAKES := 6              # both hands deep in a chest
const FINDS := 7              # one hand up, the palm open
# pictures of the "leap" sheet: on a ladder (right arm up, level, left arm up), over the edge, then with the weapon in his hands
enum {REACH, LEVEL, OTHER, HEAVE, SPRING, SOAR, DROP, SLIDE}
const RUNGS := 1.25           # world units he climbs from one reach of an arm to the next
const GUARD := 125.0          # px from the pommel to the guard in the pictures of the swords
const CUT_OVER := 0.72        # share of the cut after which he is on guard again
# pictures of the "down" sheet: the whole hero, knocked off his feet and back again
enum {GIVE, KNEES, SEATED, WEARY, LYING, RISING, HELPING}
const FELL := 0.46                # s from the blow to the ground
const STRIDE := 2.7                # world units one full running cycle covers
const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 part;                  // uv rect of this pose
uniform float sway = 0.0;           // the coat tails lag behind the body
uniform vec3 cloth = vec3(0.0);     // colour skins: the teal of the coat becomes this
uniform float dyed = 0.0;
uniform vec4 accent = vec4(0.0);    // weapon skins: the bright red parts become this
uniform vec4 blade = vec4(0.0);     // the plain blade under a painted one: from here to there, px of the cell
uniform float wide = 0.0;           // half its width; 0 = it is shown
uniform vec2 cell = vec2(1.0);
uniform float floor_y = -100.0;     // nothing of him shows under this height: he goes down into a hole
varying vec2 spot;
varying float high;
void vertex() {
	float low = UV.y * UV.y;
	VERTEX.x += sway * low;
	spot = UV * cell;
	UV = part.xy + UV * part.zw;
	high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	vec4 c = texture(sheet, UV);
	float top = max(c.r, max(c.g, c.b));
	float teal = smoothstep(0.012, 0.05, min(c.g, c.b) - c.r) * (1.0 - smoothstep(0.3, 0.5, top)) * dyed;
	vec3 col = mix(c.rgb, cloth * top * 1.7, teal);
	float red = smoothstep(0.10, 0.26, c.r - max(c.g, c.b)) * (1.0 - smoothstep(0.10, 0.2, c.g - c.b)) * accent.a;
	ALBEDO = mix(col, accent.rgb * c.r * 1.25 + vec3(min(c.g, c.b)) * 0.7, red);
	ALPHA = c.a * step(floor_y, high);
	if (wide > 0.0) {
		vec2 way = normalize(blade.zw - blade.xy), off = spot - blade.xy;
		ALPHA *= 1.0 - step(0.0, dot(off, way)) * step(abs(off.x * way.y - off.y * way.x), wide);
	}
}
"""

static var _tex := {}
static var _spec := {}
static var _data := {}
static var _shader: Shader
static var _skins := {}       # painted weapons cut out for everybody (tools/make_weapon_patches.py)

# inputs
var aim := 0.0                # 0 carried low .. 1 levelled
var reload := -1.0            # 0..1 while reloading, below 0 otherwise
var shells := 1               # rounds pushed in one by one during this reload
var blade_up := false         # this cut goes from below
var cut := 1.0                # 0..1 through the cut
var dash := 0.0               # 0..1
var hurt := 0.0               # 1 at a blow, fades by itself
var fallen := -1.0            # s since he was knocked down; below 0 he stands
var slain := false            # he will not sit up again
var raised := 0.0             # 0..1: how far a friend has got him up
var helping := false          # he kneels at a fallen friend
var stance := 0               # 0 stands, 1 crouches, 2 lies on his belly (Dead Royale)
var air := 0.0                 # in a jump: which moment of a stride the legs show, 0 on the ground
var climb := false             # on a ladder
var crest := 0.0               # and how far his soles are from its upper end, world units
var slide := false             # on one hip along the ground
var busy := false             # his empty hands are at a chest or at a wound: the weapon is put away
var aid := ""                 # the picture of what lies in his open palm meanwhile
var tilt := 0.0               # the slope of his own aim, up or down
var bitten := false           # something gnaws at him
# outputs, world units from the hero's feet, facing right
var muzzle := Vector2.ZERO
var eject := Vector2.ZERO
var well := Vector2.ZERO
var events: Array = []        # "out", "in", "shell", "rack" since the last read

var id := ""                  # the gun in the hands, by art id
var blade := ""               # or the sword
var g := {}                   # its line of guns.json
var phase := 0.0              # 0..1 through the running cycle: two steps
var walk_w := 0.0
var clock := 0.0
var ps := 0.01                # world units per picture px
var sheets := {}
var look_id := ""             # whose pictures these are (cast_<look>.json)
var upper := -1               # the pictures shown now
var lower := ""
var _dir := ""
var _up: MeshInstance3D
var _low: MeshInstance3D
var _skin: MeshInstance3D     # the painted weapon over the plain one, for a look that has no pictures with it
var _kick := 0.0
var _pump := 1.0
var _snap := 0.0              # a new pose arrives with a little swing
var _was := -1.0
var _drag := 0.0
var _flew := 0.0              # s he still gives in the knees after a leap or a ladder
var _off := 0.0               # s since he left the ground
var _duck := 0.0              # 0..1 on the way into a crouch
var _flat := 0.0              # 0..1 on the way to the ground
var _rise := 0.0              # s left of getting to his feet
var _seen := [null, null, null]


static func picture(path: String) -> Texture2D:
	if not _tex.has(path):
		if not ResourceLoader.exists(path):
			return null                                   # it may still arrive (src/packs.gd)
		_tex[path] = load(path)
	return _tex[path]


## Lets go of the pictures of every costume but these: a phone's memory is small.
static func keep_only(looks: Array) -> void:
	for path in _tex.keys():
		var look: String = String(path).trim_prefix(DIR).get_slice("/", 0)
		if _data.has(look) and not look in looks:
			_tex.erase(path)


## How each gun is loaded and what it throws out (assets/data/guns.json).
static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/guns.json"))
	return _spec


## look: a set of poses (assets/data/cast_<look>.json); dye: the colour of the coat, transparent = as drawn.
func setup(look: String, height: float, dye := Color(0, 0, 0, 0)) -> void:
	_dir = DIR + look + "/"
	look_id = look
	if not _data.has(look):
		_data[look] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/cast_%s.json" % look))
	sheets = _data[look].sheets.duplicate()
	if _data[look].has("down"):
		sheets["down"] = _data[look].down
	if _data[look].has("sly"):
		sheets["sly"] = _data[look].sly
	if _data[look].has("leap") and ResourceLoader.exists(DIR + look + "/leap.png"):
		sheets["leap"] = _data[look].leap
	if _data[look].has("low") and ResourceLoader.exists(DIR + look + "/low.png"):      # comes with the royale part (tools/pack_web.py)
		sheets["low"] = _data[look].low
	ps = height / float(_data[look].tall)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_low = _layer(Z_LOW, dye)
	_up = _layer(Z_UP, dye)
	_skin = _layer(Z_SKIN, Color(0, 0, 0, 0))
	_skin.visible = false
	if _skins.is_empty():
		_skins = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/cast_skins.json"))


func _layer(z: float, dye: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.center_offset = Vector3(0.5, -0.5, 0.0)      # hangs from its top left corner
	q.subdivide_depth = 6
	q.custom_aabb = AABB(Vector3(-6, -6, -1), Vector3(12, 12, 2))
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("cloth", Vector3(dye.r, dye.g, dye.b))
	m.set_shader_parameter("dyed", dye.a)
	mi.material_override = m
	mi.sorting_offset = z
	add_child(mi)
	return mi


## The sheet of a weapon; a look without this weapon shows the nearest one it has.
func _sheet_of(art: String) -> String:
	if sheets.has(art):
		return art
	var base := art.get_slice("_", 0)
	return base if sheets.has(base) else "rifle"


## Puts frame `i` of a sheet on a layer with its buckle at `at` (world units), turned around the buckle.
func _show(mi: MeshInstance3D, sheet: String, i: int, at: Vector2, turn: float, tall := 1.0, sway := 0.0) -> void:
	var over := mi == _skin
	var f: Dictionary = _skins[sheet][i] if over else sheets[sheet][i]
	var t := picture(SKINS + sheet + ".png" if over else _dir + sheet + ".png")
	var m: ShaderMaterial = mi.material_override
	var r: Array = f.rect
	m.set_shader_parameter("sheet", t)
	m.set_shader_parameter("part", Vector4(r[0] / t.get_width(), r[1] / t.get_height(), r[2] / t.get_width(), r[3] / t.get_height()))
	m.set_shader_parameter("sway", sway / float(r[2]))
	var size := Vector2(r[2], r[3] * tall) * ps
	var corner := Vector2(-f.at[0], f.at[1] * tall) * ps
	mi.transform = Transform3D(Basis(Vector3.BACK, turn), Vector3(at.x, at.y, 0.0)) * Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3(corner.x, corner.y, 0.0))
	_seen[2 if over else 1 if mi == _up else 0] = [t, Rect2(r[0], r[1], r[2], r[3]), mi.transform]


## Hides the plain blade of frame `i` when a painted sword lies over it: the two are never quite the same shape.
func _bare(over: String, i: int) -> void:
	var m: ShaderMaterial = _up.material_override
	var all: Dictionary = _skins.blades
	if not over.begins_with("katana") or not all.has(look_id):
		m.set_shader_parameter("wide", 0.0)
		return
	var b: Array = all[look_id][i]
	var f: Dictionary = sheets.katana[i]
	m.set_shader_parameter("cell", Vector2(f.rect[2], f.rect[3]))
	m.set_shader_parameter("blade", Vector4(b[0] + f.at[0], b[1] + f.at[1], b[2] + f.at[0], b[3] + f.at[1]))
	m.set_shader_parameter("wide", b[4])
	var size := Vector2(f.rect[2], f.rect[3])
	var from := Vector2(b[0], b[1]) + Vector2(f.at[0], f.at[1])
	var to := Vector2(b[2], b[3]) + Vector2(f.at[0], f.at[1])
	var side := (to - from).normalized().orthogonal() * float(b[4])
	_seen[1].append(Geometry2D.clip_polygons(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]),
		PackedVector2Array([(from - side) / size, (to - side) / size, (to + side) / size, (from + side) / size])))


## What is shown now, back to front: [picture, its used part, the transform of the unit square that carries it,
## and, when a painted sword hides the plain one, the pieces of that square that are left].
func pictures() -> Array:
	return _seen


## The cut-out of a painted weapon that this look has to borrow, "" when it has its own pictures or nothing is painted.
func patch_of(art: String) -> String:
	return art if not sheets.has(art) and _skins.has(art) and sheets.has(art.get_slice("_", 0)) else ""


## Files of the pictures he needs (creeps: he may crouch and lie down there, too) to carry these weapons (art ids), and to run, fall and stand.
func sheets_for(arts: Array, creeps := false) -> Array:
	var list := {}
	for a in arts + ["stand", "legs", "down"] + (["sly"] if sheets.has("sly") else []):
		var sheet := _sheet_of(a) if a not in ["stand", "legs", "down", "sly"] else String(a)
		if ResourceLoader.exists(_dir + sheet + ".png"):
			list[_dir + sheet + ".png"] = true
		if patch_of(a) != "":
			list[SKINS + patch_of(a) + ".png"] = true
	if creeps and sheets.has("low"):
		list[_dir + "low.png"] = true
		if sheets.has("leap"):
			list[_dir + "leap.png"] = true
	return list.keys()


## Takes gun `art` (a key of guns.json) into the hands; "" puts it away.
func hold(art: String) -> void:
	if art == id:
		return
	id = art
	_was = -1.0
	_pump = 1.0
	_snap = 1.0
	if art != "":
		blade = ""
		g = spec()[art]


## Takes a sword into both hands; "" puts it away.
func hold_blade(art: String) -> void:
	if art == blade:
		return
	blade = art
	_snap = 1.0


## A weapon skin that only changes the colour of the bright parts.
func set_accent(c: Color) -> void:
	(_up.material_override as ShaderMaterial).set_shader_parameter("accent", Vector4(c.r, c.g, c.b, c.a))


## A shot went off: recoil, and the pump goes back.
func fired() -> void:
	_kick = 1.0
	_pump = 0.0


func aim_now() -> void:
	aim = 1.0
	_snap = 0.0


static func _ramp(p: float, a: float, b: float) -> float:
	return smoothstep(0.0, 1.0, clampf((p - a) / (b - a), 0.0, 1.0))


func _crossed(p: float, mark: float) -> bool:
	return _was < mark and p >= mark


## Which picture a gun shows; also reports what a reload does on the way.
func _gun_pose() -> int:
	var p := reload
	if p < 0.0:
		_was = p
		if aim < 0.5:
			return CARRY
		return GRIP if g.reload == "shells" and not g.has("magless") and _pump > 0.2 and _pump < 0.75 else AIM
	var pose := AIM
	if g.reload == "mag":
		if _crossed(p, 0.2):
			events.append("out")
		if _crossed(p, 0.62):
			events.append("in")
			_kick = 0.35
		if _crossed(p, 0.8):
			events.append("rack")
			_kick = 0.25
		pose = GRIP if p < 0.2 else FRESH if p < 0.46 else PUSH if p < 0.7 else RACK if p < 0.92 else AIM
	else:
		var each := 0.76 / shells
		pose = RACK if p < 0.86 else GRIP if p < 0.94 else AIM
		for i in range(shells):
			var a0 := 0.06 + i * each
			if p >= a0 and p < a0 + each:
				pose = FRESH if p < a0 + each * 0.5 else PUSH
			if _crossed(p, a0 + each * 0.62):
				events.append("shell")
				_kick = 0.2
		if _crossed(p, 0.87):
			events.append("rack")
	_was = p
	return pose


func _blade_pose() -> int:
	if cut >= 0.72:
		return 0
	if cut < 0.14:
		return 4 if blade_up else 1
	if cut < 0.26:
		return 2
	return 5 if blade_up else 3


## Knocked off his feet; `dead`: for good.
func fall(dead := false) -> void:
	if fallen < 0.0:
		fallen = 0.0
		_snap = 1.0
	slain = dead


## On his feet again: over one knee, or at once.
func stand_up(at_once := false) -> void:
	_rise = 0.0 if at_once or fallen < 0.0 else 0.4
	fallen = -1.0
	slain = false
	raised = 0.0


## The picture of the "down" sheet that fits now, -1 when he is on his feet.
func _down_pose() -> int:
	if not sheets.has("down"):
		return -1
	if fallen < 0.0:
		return RISING if _rise > 0.0 else HELPING if helping else -1
	if fallen < 0.15:
		return GIVE
	if fallen < FELL:
		return KNEES
	if slain:
		return LYING
	return RISING if raised > 0.72 else SEATED if aim > 0.4 else WEARY


## The whole hero in one picture, on the ground.
func _solve_down(pose: int) -> void:
	if pose != upper - 100:
		_snap = 1.0
		upper = pose + 100                         # apart from the numbers of the standing poses
	lower = "down" + str(pose)
	_up.material_override.set_shader_parameter("wide", 0.0)      # nothing is cut out of these: the sword of the pose before may have left its gap
	var breath := sin(clock * 3.2)
	var at := Vector2(-_kick * 0.05, 0.0)
	var turn := _kick * 0.03
	var tall := 1.0 - 0.1 * _snap * _snap
	match pose:
		GIVE:
			turn = -0.35 * fallen
		KNEES:
			turn = -0.05 * sin(minf(1.0, (fallen - 0.15) / 0.3) * PI)
		LYING:                                       # he lands and bounces a little
			var u := clampf((fallen - FELL) / 0.26, 0.0, 1.0)
			at.y = sin(u * PI) * 0.1
			tall = 1.0 - 0.16 * sin(u * PI)
			at.x += sin(clock * 19.0) * 0.025 if bitten else 0.0
		HELPING:
			tall += 0.02 * sin(clock * 9.0)
			at.x += 0.03 * sin(clock * 9.0)
		_:
			tall += 0.014 * breath
			at.x += sin(clock * 23.0) * 0.02 if bitten else 0.0
	_show(_low, "down", pose, at, turn, tall)
	_seen[1] = null
	var tip: Array = sheets.down[pose].tip
	muzzle = at + Vector2(tip[0], -tip[1]) * ps
	eject = muzzle * Vector2(0.7, 1.0)
	well = muzzle * 0.5


## The picture of the "sly" sheet for a sword kept low: on guard, or a stage of the cut, from above or from below.
func _low_cut() -> int:
	if stance == 2:
		return 5 if cut > 0.12 and cut < CUT_OVER else 4
	if cut >= CUT_OVER:
		return 0
	var stage: int = 0 if cut < 0.16 else 1 if cut < 0.34 else 2
	return 3 - stage if blade_up else 1 + stage


## The whole hero in one picture: a sword kept low, or empty hands at work. The sword lies under his fingers.
func _solve_sly(pose: int) -> void:
	if upper != 300 + pose:
		_snap = 0.6 if pose in [1, 2, 3, 5] else 1.0
		upper = 300 + pose
	lower = "sly" + str(pose)
	_up.visible = true
	_up.material_override.set_shader_parameter("wide", 0.0)
	var work: bool = pose >= TAKES
	var at := Vector2(0.03 * sin(clock * 17.0) if work and aid == "" else 0.06 * _snap * _snap if pose in [2, 5] else 0.0, 0.0)
	var tall := 1.0 + (0.018 * sin(clock * 11.0) if work else 0.012 * sin(clock * 2.6)) - 0.1 * _snap * _snap
	_show(_up, "sly", pose, at, 0.0, tall)
	_skin.visible = false
	_seen[2] = null
	var f: Dictionary = sheets.sly[pose]
	var tex: Texture2D
	var grip := Vector2.ZERO                       # px of the picture, which hangs point down
	var put := Vector2(0.0, 150.0)
	var turn := 0.0
	var k := ps
	if work:
		tex = picture(aid) if aid != "" else null
		if tex != null:                            # on the open palm, the highest thing at his far side
			put = Vector2(float(f.rect[2]) - float(f.at[0]) - 34.0, float(f.palm) + 30.0)
			k = ps * 92.0 / maxf(tex.get_width(), tex.get_height())
			grip = tex.get_size() * 0.5
	else:
		tex = picture(PROPS.replace("props", "weapons") + blade + ".png")
		if tex == null:
			tex = picture("res://assets/sprites/hero/w_katana.png")
		grip = Vector2(tex.get_width() * 0.5, GUARD)
		put = Vector2(f.rod[0], f.rod[1])
		turn = PI * 0.5 + float(f.rod[2]) + 0.05 * sin(clock * 2.6) + 0.25 * _snap * _snap * (-1.0 if blade_up else 1.0) * float(cut < CUT_OVER)
	var hold := at + Vector2(put.x, put.y * tall) * ps
	muzzle = hold
	eject = hold
	well = hold
	_low.visible = tex != null
	_seen[0] = null
	if tex == null:
		return
	var m: ShaderMaterial = _low.material_override
	m.set_shader_parameter("sheet", tex)
	m.set_shader_parameter("part", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("sway", 0.0)
	_low.transform = Transform3D(Basis(Vector3.BACK, turn), Vector3(hold.x, hold.y, 0.0)) \
		* Transform3D(Basis.from_scale(Vector3(tex.get_width() * k, tex.get_height() * k, 1.0)), Vector3(-grip.x * k, grip.y * k, 0.0))
	_seen[0] = [tex, Rect2(Vector2.ZERO, tex.get_size()), _low.transform]


## Keeping low: where the grip of a gun is, px from the foot, y up. The grip goes into the fist and the fore end comes
## down onto the open hand; a pistol lies with its belly on it.
static func hold_low(gun: Dictionary, pose: Dictionary) -> Vector2:
	var two: bool = int(gun.hands) == 2
	var y: float = float(pose.bar[1]) - 9.0
	var rise: float = (float(gun.grip[1]) - (float(gun.fore[1]) if two else 38.0)) * float(gun.scale)
	return Vector2(float(pose.bar[0]) - (22.0 if two else 8.0), clampf(float(pose.palm[1]) - (6.0 if two else 2.0) - rise, y - 36.0, y))


## The whole hero in one picture, crouching or on his belly; the weapon is drawn behind it, under his fingers.
func _solve_low(sheet := "low", way := 0, lean := 0.0) -> void:
	var steps: Array = [1, 2, 3, 2] if stance == 1 else [5, 6, 7, 6]
	var pose: int = way if sheet != "low" else steps[int(phase * 8.0) % 4] if walk_w > 0.35 else 0 if stance == 1 else 4
	var mark: int = 400 + way if sheet != "low" else 200 + stance      # apart from the numbers of the standing poses
	if upper != mark:
		_snap = 1.0 if sheet == "low" or way in [SPRING, SLIDE] else 0.4
		upper = mark
	lower = sheet + str(pose)
	_up.material_override.set_shader_parameter("wide", 0.0)      # nothing is cut out of these: the sword of the pose before may have left its gap
	if id != "" and blade == "":
		_gun_pose()                                # a reload is heard as ever
	var bent := sin(clampf(reload, 0.0, 1.0) * PI) if reload >= 0.0 else 0.0
	var at := Vector2(-_kick * 0.05, 0.0)
	var tall := 1.0 + 0.012 * sin(clock * 2.6) * (1.0 - walk_w) - 0.12 * _snap * _snap
	if way == SLIDE and sheet == "leap":
		at.y += 0.02 * absf(sin(clock * 38.0))         # over the stones
	_show(_up, sheet, pose, at, 0.02 * _kick + lean, tall)
	_skin.visible = false
	_seen[2] = null
	if sheets[sheet][pose].has("back"):            # his chest behind a slim gun
		var q: Array = sheets[sheet][pose].back
		_quad(_skin, _dark(), Transform3D(Basis(Vector3.BACK, 0.02 * _kick + lean), Vector3(at.x, at.y, 0.0)) \
			* Transform3D(Basis.from_scale(Vector3(q[2] * ps, q[3] * ps * tall, 1.0)), Vector3(q[0] * ps, q[1] * ps * tall, 0.0)))
		_skin.sorting_offset = Z_LOW - 1.0
	var bar: Array = sheets[sheet][pose].bar
	var put := Vector2(bar[0], bar[1])             # where the fist holds it
	var art := blade if blade != "" else id
	if art == "":
		_low.visible = false
		_seen[0] = null
		return
	var tex: Texture2D
	var grip: Vector2                              # px of the picture, which hangs muzzle down
	var end: Vector2
	var size := 1.0
	var turn := PI * 0.5 + (tilt if aim > 0.4 else 0.0) - 0.45 * bent + lean
	if blade != "":
		for path in [PROPS.replace("props", "weapons") + blade + ".png", "res://assets/sprites/hero/w_katana.png"]:
			tex = picture(path)
			if tex != null:
				break
		grip = Vector2(tex.get_width() * 0.35, 70.0)
		end = Vector2(tex.get_width() * 0.5, tex.get_height())
		turn += lerpf(1.1, -0.5, smoothstep(0.0, 0.45, cut)) * (-1.0 if blade_up else 1.0) if cut < 0.72 else 0.25
	else:
		tex = picture("res://assets/" + String(g.src) + ".png")
		var w := float(tex.get_width())
		grip = Vector2(w - float(g.grip[1]), g.grip[0])
		end = Vector2(w - float(g.muzzle[1]), g.muzzle[0])
		size = float(g.scale)
		put = hold_low(g, sheets[sheet][pose])
	var hold := at + Vector2(put.x, put.y * tall).rotated(lean) * ps
	var k := ps * size
	_low.visible = true
	var m: ShaderMaterial = _low.material_override
	m.set_shader_parameter("sheet", tex)
	m.set_shader_parameter("part", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("sway", 0.0)
	_low.transform = Transform3D(Basis(Vector3.BACK, turn), Vector3(hold.x - _kick * 0.06, hold.y, 0.0)) \
		* Transform3D(Basis.from_scale(Vector3(tex.get_width() * k, tex.get_height() * k, 1.0)), Vector3(-grip.x * k, grip.y * k, 0.0))
	_seen[0] = [tex, Rect2(Vector2.ZERO, tex.get_size()), _low.transform]
	var far := func(p: Vector2) -> Vector2: return hold + (Vector2(p.x - grip.x, grip.y - p.y) * k).rotated(turn)
	muzzle = far.call(end)
	eject = far.call(grip.lerp(end, 0.3))
	well = far.call(grip.lerp(end, 0.25))


## One frame. fwd: distance run forward this frame, world units (below 0 backwards).
func tick(dt: float, moving: bool, fwd: float) -> void:
	clock += dt
	hurt = maxf(0.0, hurt - dt * 4.0)
	_rise = maxf(0.0, _rise - dt)
	if fallen >= 0.0:
		fallen += dt
	_kick = maxf(0.0, _kick - dt * 9.0)
	_pump = minf(1.0, _pump + dt / 0.42)
	_snap = maxf(0.0, _snap - dt * 9.0)
	_duck = move_toward(_duck, 1.0 if stance == 1 else 0.0, dt * 7.0)
	_flat = move_toward(_flat, 1.0 if stance == 2 else 0.0, dt * 5.0)
	_flew = 0.16 if air > 0.0 or climb else maxf(0.0, _flew - dt)
	_off = _off + dt if air > 0.0 else 0.0
	walk_w = move_toward(walk_w, 1.0 if moving else 0.0, dt * 8.0)
	phase = fposmod(phase + fwd / STRIDE, 1.0)
	_drag = lerpf(_drag, clampf(fwd / maxf(dt, 0.001) * 0.1, -1.0, 1.0), minf(1.0, dt * 7.0))
	solve()


## A jolt goes through his knees: a lift has stopped, he has landed.
func settle() -> void:
	_flew = 0.16


static var _black: ImageTexture


static func _dark() -> Texture2D:
	if _black == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		im.fill(Color8(24, 22, 27))
		_black = ImageTexture.create_from_image(im)
	return _black


func _quad(mi: MeshInstance3D, tex: Texture2D, where: Transform3D) -> void:
	var m: ShaderMaterial = mi.material_override
	m.set_shader_parameter("sheet", tex)
	m.set_shader_parameter("part", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("sway", 0.0)
	mi.visible = true
	mi.transform = where


## Nothing of him shows under this height of the world (a hole in the street); -100: all of him.
func set_ground(high: float) -> void:
	for mi in [_low, _up, _skin]:
		mi.material_override.set_shader_parameter("floor_y", high)


## On a ladder, seen from behind, the weapon across his back: arm over arm, both palms on the edge, up onto his feet.
func _solve_climb() -> void:
	var h: float = float(sheets.leap[HEAVE].hold) * ps
	if crest < 0.4:                                # he is over the edge, his knees still bent
		_solve_low("leap", SPRING)
		for mi in [_up, _low, _skin]:
			mi.position.y += crest
		return
	var u := fposmod(-crest / RUNGS * 0.5, 1.0) * 4.0
	var pose: int = HEAVE if crest < h + 0.2 else [REACH, LEVEL, OTHER, LEVEL][int(u)]
	if upper != 400 + pose:
		_snap = 0.7
		upper = 400 + pose
	lower = "leap" + str(pose)
	var at := Vector2(0.0, 0.0)
	if pose == HEAVE:                              # the palms stay on the edge
		at.y = (crest - h) * 0.8
	else:                                          # his weight hangs from the arm that is up
		at.x = 0.05 * sin(u * PI * 0.5)
	var lean: float = 0.0 if pose == HEAVE else 0.05 * sin(u * PI * 0.5)
	var tall := 1.0 - 0.05 * _snap * _snap
	_up.visible = true
	_up.material_override.set_shader_parameter("wide", 0.0)
	_show(_up, "leap", pose, at, lean, tall)
	_low.visible = false
	_seen[0] = null
	_skin.visible = false
	_seen[2] = null
	var f: Dictionary = sheets.leap[pose]
	var back := at + (Vector2(0.0, float(f.head) * (0.62 if pose != HEAVE else 0.78)) * ps).rotated(lean)
	muzzle = back
	eject = back
	well = back
	var tex: Texture2D = null
	var k := ps
	if blade != "":
		tex = picture(PROPS.replace("props", "weapons") + blade + ".png")
		if tex == null:
			tex = picture("res://assets/sprites/hero/w_katana.png")
	elif id != "" and int(g.hands) == 2:
		tex = picture("res://assets/" + String(g.src) + ".png")
		k *= float(g.scale)
	if tex == null:
		return
	k = minf(k, 330.0 * ps / tex.get_height())     # it hangs from the shoulder to the hip
	var size := Vector2(tex.get_width(), tex.get_height()) * k
	_quad(_skin, tex, Transform3D(Basis(Vector3.BACK, -0.62 + lean * 2.0), Vector3(back.x, back.y, 0.0)) \
		* Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3(-size.x * 0.5, size.y * 0.5, 0.0)))
	_seen[2] = [tex, Rect2(Vector2.ZERO, tex.get_size()), _skin.transform]


## Places both pictures for the present state.
func solve() -> void:
	_skin.sorting_offset = Z_SKIN
	if sheets.has("leap") and fallen < 0.0:
		if climb:
			_solve_climb()
			return
		if slide:
			_solve_low("leap", SLIDE)
			return
		if air > 0.0:
			_solve_low("leap", SPRING if _off < 0.07 and air < 0.5 else SOAR if air < 0.5 else DROP, 0.08 - 0.2 * minf(1.0, _off * 1.6))
			return
		if _flew > 0.0 and stance == 0 and not busy and walk_w < 0.8:
			_solve_low("leap", SPRING)
			return
	if not climb:
		_solve()
		return
	var was := [id, blade]                         # both hands on the ladder
	id = ""
	blade = ""
	_solve()
	id = was[0]
	blade = was[1]


func _solve() -> void:
	var lies := _down_pose()
	_up.visible = lies < 0
	_low.visible = true
	_skin.visible = false
	_seen[2] = null
	if lies >= 0:
		_solve_down(lies)
		return
	if busy and sheets.has("sly"):
		_solve_sly(TAKES if fmod(clock, 0.62) < 0.4 and aid == "" else FINDS)
		return
	if stance > 0 and blade != "" and sheets.has("sly") and (cut < CUT_OVER or walk_w <= 0.35):
		_solve_sly(_low_cut())
		return
	if stance > 0 and sheets.has("low"):
		_solve_low()
		return
	var sheet := _sheet_of(blade if blade != "" else id if id != "" else "rifle")
	var pose := _blade_pose() if blade != "" else _gun_pose() if id != "" else CARRY
	if pose != upper:
		if upper >= 0:
			_snap = maxf(_snap, 0.6)
		upper = pose
	var cutting := blade != "" and cut < 0.72
	var low := "stand"
	var f := STAND
	if air > 0.0:                                  # a leap: the legs of a long stride
		low = "legs"
		f = int(air * sheets.legs.size()) % sheets.legs.size()
	elif dash > 0.4:
		f = DASH
	elif walk_w > 0.35:
		low = "legs"
		f = int(phase * sheets.legs.size()) % sheets.legs.size()
	elif hurt > 0.45:
		f = STAGGER
	elif cutting and cut > 0.12:
		f = LUNGE
	elif cutting:
		f = CROUCH
	elif aim > 0.4 or reload >= 0.0 or blade != "":
		f = BRACED
	if _flat > 0.5:                                # he crawls: the legs only push a little
		low = "stand"
		f = STAND
	elif stance == 1 and low == "stand":
		f = CROUCH
	lower = low + str(f)
	var lf: Dictionary = sheets[low][f]
	var breath := sin(clock * 2.4) * (1.0 - walk_w)
	var bend := 1.0 - (0.34 if low == "legs" else 0.24) * _duck
	var belt := (float(lf.rect[3]) - float(lf.at[1])) * ps * bend          # soles on the ground
	belt = lerpf(belt, 0.34 + 0.03 * sin(clock * 9.0) * walk_w, _flat)
	var bob := absf(sin(phase * TAU)) * 0.05 * walk_w if low == "legs" else 0.0
	var at := Vector2(-_kick * 0.035, belt + bob)
	var lean := -0.05 * walk_w - 0.2 * dash + hurt * 0.14 + _kick * 0.035 + breath * 0.006
	lean += _snap * _snap * (0.1 if blade == "" else 0.05)
	lean = lean * (1.0 - _flat) + (tilt if aim > 0.4 else 0.0) * 0.8 - 0.06 * _duck - (0.62 - 0.3 * aim) * _flat
	_show(_low, low, f, at, -1.42 * _flat + 0.07 * sin(clock * 9.0) * walk_w * _flat, bend, -_drag * 9.0 + sin(clock * 2.0) * 3.0 * (1.0 - walk_w))
	_show(_up, sheet, upper, at, lean, 1.0 + breath * 0.007)
	var over := patch_of(blade if blade != "" else id)
	_bare(over, upper)
	if over != "":
		_skin.visible = true
		_show(_skin, over, upper, at, lean, 1.0 + breath * 0.007)
	var turn := func(p: Vector2) -> Vector2: return at + (p * ps).rotated(lean)
	var tip: Array = sheets[sheet][AIM].tip
	muzzle = turn.call(Vector2(tip[0], -tip[1]))
	eject = turn.call(Vector2(tip[0] * 0.42, -tip[1] + 8.0))
	well = turn.call(Vector2(tip[0] * 0.36, -tip[1] - 40.0))


## The loose magazine: [picture cropped to its pixels, its middle in world units, units per pixel].
func magazine() -> Array:
	var path := "res://assets/sprites/guns/" + id + "_mag.png"
	var t := picture(path)
	if t == null:
		return [null, well, ps]
	if not _tex.has(path + "#"):
		var piece := AtlasTexture.new()
		piece.atlas = t
		piece.region = Rect2(t.get_image().get_used_rect())
		_tex[path + "#"] = piece
	return [_tex[path + "#"], well, float(g.scale) * ps * 1.1]
