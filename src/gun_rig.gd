## The gun in the hero's hands, built from cut-out parts (tools/make_props.py, assets/data/guns.json):
## body, magazine, pump or slide, spinning muzzle ring. Long guns are held with both hands.
## Works in the hero rig's space (picture pixels, y down). The game sets the inputs below each frame;
## solve() runs from SoftRig.hook, places the gun and both hands, and reports reload events.
extends Node3D

const DIR := "res://assets/sprites/guns/"
const PROPS := "res://assets/sprites/props/"
const FAR_ARM := 66.6              # px from the far shoulder to the fist in the arm picture
const FAR_SHOULDER := Vector2(254, 246)
const BLADE_LONG := 2.5            # the katana from pommel to tip, world units: a little shorter than the hero
const PALM := Vector2(146, 326)    # the near fist in the rest pose
# drawing order: the hero is made of flat see-through pictures, so depth is given by hand
const Z_BODY := 10.0
const Z_GUN := 12.0
const Z_FAR := 15.0
const Z_NEAR := 17.0
const POUCH := Vector2(232, 344)   # where fresh magazines come from

static var _spec := {}
static var _tex := {}

# inputs
var aim := 0.0                # 0 carried low .. 1 levelled
var kick := 0.0               # 1 right after a shot
var swing := 0.0              # walking arm swing
var reload := -1.0            # 0..1 while reloading, below 0 otherwise
var shells := 1               # rounds pushed in one by one during this reload
var empty := false            # pistol: slide locked back
var line_y := 240.0           # rig y the barrel is levelled at
# outputs, world units from the hero's feet, facing right
var muzzle := Vector2.ZERO
var eject := Vector2.ZERO
var well := Vector2.ZERO
var angle := 0.0
var events: Array = []        # "out", "in", "shell", "rack" since the last read

var id := ""
var g := {}
var rig: Node3D
var far_arm: Node3D
var pump_t := 1.0
var _near: MeshInstance3D
var _parts := {}
var _held: Sprite3D
var _ring: Node3D
var _turn := 0.0
var _ring_v := 0.0
var _raise := 0.0
var _was := -1.0
var _pos := Vector2.ZERO


## Gun shapes and joints (assets/data/guns.json).
static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/guns.json"))
	return _spec


static func picture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


var blade := ""               # the sword in the hands, by art id
var blade_up := false         # this cut goes from below
var cut := 1.0                # 0..1 through the cut
var _steel: Node3D


func setup(hero_rig: Node3D, arm: Node3D) -> void:
	rig = hero_rig
	far_arm = arm
	rig.body.sorting_offset = Z_BODY
	_near = rig.overlay("arm_b", Z_NEAR)
	for c in arm.get_children():                  # the arm picture; what it holds goes just under it
		c.sorting_offset = Z_FAR
	rig.hook = solve


## Takes gun `gid` (a key of guns.json) into the hands; "" puts it away.
func hold(gid: String) -> void:
	if gid == id:
		return
	id = gid
	if gid != "":
		hold_blade("")
	visible = gid != "" or blade != ""
	_near.visible = visible
	for c in get_children():
		if c != _steel:
			c.queue_free()
	_parts.clear()
	_ring = null
	_raise = 1.0
	pump_t = 1.0
	_was = -1.0
	if gid == "":
		return
	g = spec()[gid]
	for part in ["mag", "body", "pump", "slide", "turn", "spin"]:
		var t := picture(DIR + "%s_%s.png" % [gid, part])
		if t == null:
			continue
		var sp := _flat(t, float(g.scale) * rig.ps)
		if part == "spin":                       # a flattened disc: squeeze outside, turn inside
			var s: Array = g.spin
			var squash := Node3D.new()
			squash.position = _local(Vector2(s[0], s[1]))
			sp.sorting_offset = Z_GUN + 1.6
			squash.scale = Vector3(float(s[2]) / float(s[3]), 1, 1)
			_ring = Node3D.new()
			sp.pixel_size = 2.0 * float(s[3]) / t.get_width() * float(g.scale) * rig.ps
			sp.centered = true
			squash.add_child(_ring)
			_ring.add_child(sp)
			add_child(squash)
			continue
		var gp := Vector2(g.grip[0], g.grip[1])
		sp.position = Vector3(-gp.x * sp.pixel_size, (gp.y - t.get_height()) * sp.pixel_size, 0.0)
		sp.sorting_offset = Z_GUN + float({"mag": -0.8 if g.has("art") else 0.4, "body": 0.0, "pump": 0.8, "slide": 0.8, "turn": 0.2}[part])
		sp.set_meta("home", sp.position)
		add_child(sp)
		_parts[part] = sp
	_held = _flat(picture(PROPS + String(g.round) + ".png"), 0.55 * rig.ps)
	_held.centered = true
	_held.sorting_offset = Z_FAR - 0.6
	_held.visible = false
	add_child(_held)


## Takes a great sword into both hands ("" puts it away); a gun in the hands goes first.
func hold_blade(art: String) -> void:
	if art == blade:
		return
	blade = art
	if _steel != null:
		_steel.queue_free()
		_steel = null
	if art == "":
		return
	visible = true
	_near.visible = true
	var t := picture(DIR + "blade_%s.png" % art)
	_steel = Node3D.new()
	var sp := _flat(t, BLADE_LONG / t.get_width())
	sp.position = Vector3(-0.15 * BLADE_LONG, -0.5 * t.get_height() * sp.pixel_size, 0.0)
	sp.sorting_offset = Z_GUN
	_steel.add_child(sp)
	add_child(_steel)
	_raise = 1.0


## The sword's pose: rests pointing up ahead, then a full cut from behind the head to the floor, or back up.
func _solve_blade() -> void:
	var chest: Transform2D = rig.glob[rig.data.ids.chest]
	var rest_a := -0.95 + swing * 0.06
	var rest_p := Vector2(262, 306)
	var from_a := 0.85 if blade_up else -2.45
	var to_a := -2.3 if blade_up else 0.62
	var from_p := Vector2(262, 326) if blade_up else Vector2(236, 214)
	var to_p := Vector2(262, 224) if blade_up else Vector2(290, 312)
	var p := cut
	var draw := _ramp(p, 0.0, 0.16)
	var hit := _ramp(p, 0.16, 0.42)
	var home := _ramp(p, 0.58, 1.0)
	angle = lerpf(lerpf(lerpf(rest_a, from_a, draw), to_a, hit), rest_a, home)
	_pos = chest * rest_p.lerp(from_p, draw).lerp(to_p, hit).lerp(rest_p, home) + Vector2(0.0, _raise * 40.0)
	angle += _raise * 0.8
	_steel.scale.y = -1.0 if blade_up and p > 0.08 and p < 0.7 else 1.0
	var ahead := Vector2.from_angle(angle)
	rig.reach("arm_b", PALM, _pos - ahead * 16.0, 1.0)
	_far(chest * FAR_SHOULDER, _pos + ahead * 26.0)
	position = Vector3((_pos.x - rig.data.feet) * rig.ps, (rig.data.h - _pos.y) * rig.ps, 0.0)
	rotation.z = -angle


func _flat(t: Texture2D, px: float) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = t
	sp.centered = false
	sp.pixel_size = px
	sp.shaded = false
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return sp


## Gun picture point -> this node's space.
func _local(p: Vector2) -> Vector3:
	var s: float = float(g.scale) * rig.ps
	return Vector3((p.x - float(g.grip[0])) * s, (float(g.grip[1]) - p.y) * s, 0.0)


## Gun picture point -> hero rig px, as the gun is held now.
func at(p: Vector2) -> Vector2:
	return _pos + ((p - Vector2(g.grip[0], g.grip[1])) * float(g.scale)).rotated(angle)


## The loose magazine: [picture cropped to its pixels, its middle in world units, units per pixel].
func magazine() -> Array:
	var path := DIR + id + "_mag.png"
	var t := picture(path)
	if t == null:
		return [null, well, rig.ps]
	if not _tex.has(path + "#"):
		var piece := AtlasTexture.new()
		piece.atlas = t
		piece.region = Rect2(t.get_image().get_used_rect())
		_tex[path + "#"] = piece
	var cut: AtlasTexture = _tex[path + "#"]
	return [cut, _units(at(cut.region.get_center())), float(g.scale) * rig.ps]


func _units(p: Vector2) -> Vector2:
	return Vector2((p.x - rig.data.feet) * rig.ps, (rig.data.h - p.y) * rig.ps)


## Skips the rest of the draw: the gun must be level for a shot.
func level_now() -> void:
	_raise = 0.0
	aim = 1.0


## A shot went off: recoil, slide or pump, faster barrels.
func fired() -> void:
	kick = 1.0
	pump_t = 0.0
	_ring_v = 34.0


func tick(dt: float) -> void:
	kick = maxf(0.0, kick - dt * 9.0)
	_raise = maxf(0.0, _raise - dt * 5.0)
	pump_t = minf(1.0, pump_t + dt / (0.42 if _parts.has("pump") else 0.11))
	_ring_v = maxf(1.2 if aim > 0.5 else 0.0, _ring_v - dt * 26.0)
	if _parts.has("turn"):                       # two pictures of the barrels in turn
		_turn = fposmod(_turn + _ring_v * dt * 0.8, 2.0)
		_parts.turn.visible = _turn > 1.0
	if _ring != null:
		_ring.rotation.z -= _ring_v * dt


static func _ramp(p: float, a: float, b: float) -> float:
	return smoothstep(0.0, 1.0, clampf((p - a) / (b - a), 0.0, 1.0))


func _crossed(p: float, mark: float) -> bool:
	return _was < mark and p >= mark


## Places gun and hands for this frame; the body pose is already known.
func solve() -> void:
	if blade != "":
		_solve_blade()
		return
	if id == "":
		return
	var two: bool = int(g.hands) == 2
	var chest: Transform2D = rig.glob[rig.data.ids.chest]
	var rise: float = (float(g.muzzle[1]) - float(g.grip[1])) * float(g.scale)
	var level := Vector2(198 if two else 316, line_y - rise + float(g.get("low", 0.0)))
	var low := Vector2(192, 308) if two else Vector2(276, 308)
	var p := reload
	var busy := _ramp(p, 0.0, 0.12) * (1.0 - _ramp(p, 0.88, 1.0)) if p >= 0.0 else 0.0
	var up := maxf(aim, busy)
	_pos = chest * low.lerp(level, up)
	_pos.y = lerpf(_pos.y, level.y, aim * 0.8)
	_pos += Vector2(-kick * 9.0 + swing * 5.0 * (1.0 - up), _raise * 40.0 + absf(swing) * 3.0 * (1.0 - up))
	angle = lerpf(0.5 if two else 1.05, 0.0, up) + swing * 0.07 * (1.0 - up) - kick * (0.09 if two else 0.22) + _raise * 0.8 - busy * (0.32 if two else 0.5)
	var hand := at(Vector2(g.fore[0], g.fore[1]))
	var holds := 1.0                             # is the second hand on its way to or at the gun
	_held.visible = false
	var mag_on := true
	var slide := 0.0
	var pull := sin(clampf(pump_t, 0.0, 1.0) * PI) if pump_t < 1.0 else 0.0
	if p >= 0.0:
		var pouch: Vector2 = chest * POUCH
		var home := hand
		if g.reload == "mag":
			var m: Array = g.get("mag", [[30, 100], [40, 100]])
			var bottom := Vector2.ZERO
			for q in m:
				bottom += Vector2(q[0], q[1]) / m.size()
			var seat := at(bottom + Vector2(4, 14))
			mag_on = p < 0.16 or p >= 0.44
			hand = home.lerp(seat, _ramp(p, 0.03, 0.15)).lerp(pouch, _ramp(p, 0.2, 0.4)).lerp(seat + Vector2(8, 22), _ramp(p, 0.44, 0.58))
			hand = hand.lerp(seat, _ramp(p, 0.6, 0.66))
			var bolt := at(Vector2(g.eject[0], g.eject[1]) + Vector2(4, 0))
			hand = hand.lerp(bolt, _ramp(p, 0.7, 0.78))
			slide = _ramp(p, 0.78, 0.83) * (1.0 - _ramp(p, 0.84, 0.88))
			hand += Vector2(-14, 0).rotated(angle) * slide
			hand = hand.lerp(home, _ramp(p, 0.9, 1.0))
			if _crossed(p, 0.16):
				events.append("out")
			if _crossed(p, 0.66):
				events.append("in")
				kick = 0.35
			if _crossed(p, 0.83):
				events.append("rack")
			if _parts.has("mag"):
				var ms: Sprite3D = _parts.mag
				var off := Vector2.ZERO          # the fresh magazine travels with the hand
				if p >= 0.44 and p < 0.66:
					off = (hand - seat).rotated(-angle)
				ms.position = (ms.get_meta("home") as Vector3) + Vector3(off.x, -off.y, 0.0) * rig.ps
		else:
			var port := at(Vector2(g.port[0], g.port[1]))
			var each := 0.7 / shells
			hand = home.lerp(pouch, _ramp(p, 0.02, 0.14))
			for i in range(shells):
				var a0 := 0.14 + i * each
				if p >= a0 and p < a0 + each:
					hand = pouch.lerp(port, _ramp(p, a0, a0 + each * 0.55)).lerp(pouch, _ramp(p, a0 + each * 0.62, a0 + each) if i < shells - 1 else 0.0)
					_held.visible = p < a0 + each * 0.6
				if _crossed(p, a0 + each * 0.6):
					events.append("shell")
					kick = 0.2
			if p >= 0.84:
				hand = port.lerp(home, _ramp(p, 0.84, 0.92))
				pull = maxf(pull, sin(clampf((p - 0.92) / 0.08, 0.0, 1.0) * PI))
			if _crossed(p, 0.93):
				events.append("rack")
		if not two:
			holds = _ramp(p, 0.0, 0.14) * (1.0 - _ramp(p, 0.88, 1.0))
	elif not two:
		holds = 0.0
	_was = p
	if _parts.has("mag"):
		_parts.mag.visible = mag_on
		if p < 0.0:
			_parts.mag.position = _parts.mag.get_meta("home")
	if _parts.has("pump"):
		_parts.pump.position = (_parts.pump.get_meta("home") as Vector3) + Vector3(-17.0 * pull * float(g.scale) * rig.ps, 0, 0)
		hand += Vector2(-17.0 * pull * float(g.scale), 0.0).rotated(angle)
	if _parts.has("slide"):
		var back := maxf(pull, maxf(slide, 1.0 if empty and p < 0.83 else 0.0))
		_parts.slide.position = (_parts.slide.get_meta("home") as Vector3) + Vector3(-20.0 * back * float(g.scale) * rig.ps, 0, 0)
	if _held.visible:
		var q: Vector2 = (hand - _pos).rotated(-angle)
		_held.position = Vector3(q.x * rig.ps, -q.y * rig.ps, 0.0)
	var sh: Vector2 = chest * FAR_SHOULDER
	if two:
		rig.reach("arm_b", PALM, _pos + Vector2(2, 4), 1.0)
		_far(sh, hand)
	else:
		rig.reach("arm_b", PALM, hand, holds)
		_far(sh, _pos)
	position = Vector3((_pos.x - rig.data.feet) * rig.ps, (rig.data.h - _pos.y) * rig.ps, 0.0)
	rotation.z = -angle
	muzzle = _units(at(Vector2(g.muzzle[0], g.muzzle[1])))
	eject = _units(at(Vector2(g.eject[0], g.eject[1])))
	well = _units(at(Vector2(g.grip[0] + (50 if two else 0), g.grip[1])))


func _far(from: Vector2, to: Vector2) -> void:
	var d := to - from
	far_arm.position = Vector3((from.x - rig.data.feet) * rig.ps, (rig.data.h - from.y) * rig.ps, 0.0)
	far_arm.rotation.z = atan2(d.x, d.y)
	far_arm.scale.y = clampf(d.length() / FAR_ARM, 0.72, 1.3)
