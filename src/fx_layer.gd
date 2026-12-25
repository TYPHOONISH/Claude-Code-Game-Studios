## Everything short-lived in a fight, drawn in one canvas over the characters: tracers, brass,
## dropped magazines, blood, sparks, smoke, explosions, pickups. Coordinates are world units, y up;
## inside the canvas one unit is 100 px. Two helpers draw additive light and marks on the floor.
extends Node2D

const Words := preload("res://src/words.gd")

const PROPS := "res://assets/sprites/props/"
const STAGE := "res://assets/sprites/stage/"
const U := 100.0
const MAX_BITS := 320
const Living := preload("res://src/living_picture.gd")
const HeroCast := preload("res://src/hero_cast.gd")
const Shots := preload("res://src/shots.gd")
const GearLook := preload("res://src/gear_look.gd")

var main: Node3D
var light := Node2D.new()     # additive, above
var gear := GearLook.new()     # draws the big abilities
var base := 0.0               # the height of the floor for what is born now, see on_floor
var ground := Node2D.new()    # below the characters; the game puts it on its own layer
var bits: Array = []
var most := 260                # particles at once; src/quality.gd lowers it on slow phones
var marks: Array = []
var clock := 0.0
var _mist: Texture2D = load("res://assets/fx/mist.webp")
var adult := false             # blood and gore are shown only in the 18+ mode
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 11
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = add
	light.draw.connect(_draw_light)
	add_child(light)
	ground.draw.connect(_draw_ground)


func clear() -> void:
	bits.clear()
	marks.clear()


static func at(x: float, y: float) -> Vector2:
	return Vector2(x * U, -y * U)


## Lines the canvas up with the game camera.
func follow(cam_x: float, cam_y: float, high: float) -> void:
	var vs := get_viewport_rect().size
	var k := vs.y / high / U
	scale = Vector2(k, k)
	position = vs * 0.5 - Vector2(cam_x, -cam_y) * U * k
	ground.scale = scale
	ground.position = position


## Everything born inside `what` stands on a floor of the height y: a deck, a cellar.
func on_floor(y: float, what: Callable) -> void:
	base = y
	what.call()
	base = 0.0


func _bit(k: String, x: float, y: float, v: Vector2, life: float, more := {}) -> void:
	if bits.size() >= mini(MAX_BITS, most):
		bits.pop_front()
	var b := {"k": k, "f": base, "p": Vector2(x, y + base), "v": v, "t": 0.0, "life": life, "g": 14.0, "r": _rng.randf() * TAU, "vr": 0.0, "s": 1.0, "c": Color.WHITE, "tex": null}
	b.merge(more, true)
	bits.append(b)


func rnd(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func blood(x: float, y: float, n: int, dir := 0.0) -> void:
	if not adult:                                # for the younger ones: a puff of violet dust instead
		for i in range(mini(n, 5)):
			_bit("smoke", x, y + rnd(-0.2, 0.2), Vector2(rnd(-1.2, 1.2) + dir * rnd(0.4, 2.0), rnd(0.2, 1.8)), rnd(0.3, 0.55), {"g": 0.0, "s": rnd(0.12, 0.26), "c": Color(0.62, 0.42, 0.95, 0.45)})
			_bit("spark", x, y, Vector2(rnd(-3, 3) + dir * 2.0, rnd(0, 4)), 0.2, {"c": Color(0.8, 0.6, 1.0)})
		return
	for i in range(n):
		_bit("blood", x, y + rnd(-0.2, 0.2), Vector2(rnd(-2.6, 2.6) + dir * rnd(1.0, 5.0), rnd(0.8, 4.8)), 1.4, {"s": rnd(0.6, 1.5), "c": Color(rnd(0.6, 0.85), 0.05, 0.13)})
	_bit("mist", x, y, Vector2(dir * 1.2, 0.4), 0.3, {"g": 0.0, "s": 0.55, "c": Color(0.7, 0.04, 0.12, 0.55)})


const GIBS := ["bone", "eye", "blob", "ribs", "jaw", "brain"]

func gore(x: float, n: int) -> void:
	if not adult:
		blood(x, 0.9, 5)
		return
	marks.append({"k": "pool", "p": Vector2(x, base - 0.04), "s": rnd(0.55, 0.85), "t": 0.0, "life": 8.0, "c": Color(0.42, 0.02, 0.08)})
	for i in range(n):
		var tex := HeroCast.picture(PROPS + "gib_%s.png" % GIBS[_rng.randi() % GIBS.size()])
		_bit("sprite", x + rnd(-0.3, 0.3), 1.3, Vector2(rnd(-3.4, 3.4), rnd(3.0, 6.4)), 4.0, {"tex": tex, "s": rnd(0.42, 0.56), "vr": rnd(-14, 14), "bounce": true, "fade": true})


## What a costume sheds: embers, snow, drops, leaves or sparks around the head (tuning.skins.*.aura).
func aura(x: float, y: float, a: Dictionary, back: float) -> void:
	var cols: Array = a.colors
	_bit("mote", x + rnd(-0.42, 0.42), y + rnd(-0.75, 0.35), Vector2(rnd(-0.4, 0.4) + back * 0.9, float(a.up) * rnd(0.5, 1.2)), rnd(0.5, 1.1), {"g": float(a.g), "s": float(a.size) * rnd(0.6, 1.3), "c": Color(String(cols[_rng.randi() % cols.size()])), "vr": rnd(-4.0, 4.0), "shape": a.shape})


## One drop of blood that falls and leaves a stain.
func drop(x: float, y: float) -> void:
	if not adult:
		return
	_bit("blood", x, y, Vector2(rnd(-0.5, 0.5), rnd(-0.4, 0.8)), 1.4, {"s": rnd(0.5, 1.0), "c": Color(rnd(0.6, 0.8), 0.05, 0.12)})


## A flying picture that bounces and lies on the floor for a while: brass, magazine.
func toss(tex_path: String, x: float, y: float, v: Vector2, s: float, life := 2.6, rot := 0.0) -> void:
	var tex := HeroCast.picture(tex_path)
	if tex != null:
		_bit("sprite", x, y, v, life, {"tex": tex, "s": s, "vr": rnd(-16, 16), "bounce": true, "r": rot, "snd": "hull" if tex_path.contains("shell") else "brass"})


## The empty magazine falls out of the gun; `unit` is world units per picture pixel.
func drop_mag(tex: Texture2D, x: float, y: float, dir: float, unit: float) -> void:
	if tex != null:
		_bit("sprite", x, y, Vector2(-dir * rnd(0.1, 0.7), -0.6), 5.0, {"tex": tex, "s": unit * U, "flip": dir, "vr": -dir * rnd(2, 5), "bounce": true, "r": 0.0, "snd": "mag_drop"})


func brass(x: float, y: float, dir: float, kind: String) -> void:
	if kind != "":
		toss(PROPS + kind + ".png", x, y, Vector2(-dir * rnd(1.6, 3.2), rnd(0.6, 1.8)), 0.42, 2.2)


func flash(x: float, y: float, dir: float, gun: String, look := "") -> void:
	var style := Shots.style(look)
	var c := Color(style.get("glow", "#ffb840"))
	if gun == "flamer":                          # a pilot light, no bang
		_bit("pop", x, y, Vector2.ZERO, 0.08, {"g": 0.0, "s": 0.3, "c": c})
		return
	if not style.is_empty():
		cloud(x + dir * 0.2, y, style, 1 if gun in ["minigun", "rifle"] else 3, 0.45, dir * 1.5)
		if gun not in ["minigun", "rifle"] or _rng.randf() < 0.3:
			shower(x, y, style, 2, dir)
	_bit("flash", x, y, Vector2(dir, 0), 0.07, {"g": 0.0, "s": {"shotgun": 1.7, "minigun": 1.1, "pistol": 0.8}.get(gun, 1.15) * rnd(0.85, 1.15), "c": c})
	_bit("beam", x, y, Vector2(dir, 0), 0.06, {"g": 0.0, "s": {"shotgun": 1.5, "minigun": 1.2, "pistol": 0.7}.get(gun, 1.0), "c": c})
	for i in range(10 if gun == "shotgun" else 4):
		_bit("spark", x, y, Vector2(dir * rnd(4, 11), rnd(-2, 2.4)), rnd(0.1, 0.22), {"g": 6.0, "c": c})
	_bit("smoke", x, y, Vector2(dir * 0.7, 0.7), 0.5, {"g": 0.0, "s": 0.16 if gun != "shotgun" else 0.34, "c": Color(0.8, 0.78, 0.85, 0.3)})


func hit(x: float, y: float, dir: float, c: Color) -> void:
	_bit("pop", x, y, Vector2.ZERO, 0.1, {"g": 0.0, "s": 0.4, "c": c})
	for i in range(3):
		_bit("spark", x, y, Vector2(-dir * rnd(1, 5), rnd(-1, 4)), 0.18, {"c": c})


## A round of the skin `look` lands.
func strike(x: float, y: float, dir: float, look: String) -> void:
	var style := Shots.style(look)
	if look == "flamer":
		if _rng.randf() < 0.3:
			lick(x, y)
		return
	hit(x, y, dir, Color(style.get("glow", "#ffcc66")))
	if style.is_empty():
		return
	shower(x, y, style, 3, -dir)
	cloud(x, y, style, 1, 0.55)


## Little painted pictures of a style thrown about: snowflakes, hearts, bubbles...
func shower(x: float, y: float, style: Dictionary, n: int, dir := 0.0) -> void:
	var list: Array = style.get("bits", [])
	for i in range(n if not list.is_empty() else 0):
		var hover := _rng.randf() < 0.35
		_bit("pic", x + rnd(-0.25, 0.25), y + rnd(-0.3, 0.3), Vector2(rnd(-3.4, 3.4) + dir * rnd(1.0, 5.0), rnd(0.2, 5.2) * (0.4 if hover else 1.0)), rnd(0.45, 0.95),
			{"g": 0.6 if hover else 11.0, "s": rnd(0.24, 0.46), "vr": rnd(-7, 7), "tex": Shots.bit(int(list[_rng.randi() % list.size()]))})


## Puffs of glowing fog in the two colours of a style.
func cloud(x: float, y: float, style: Dictionary, n: int, size: float, push := 0.0) -> void:
	var m: Array = style.get("mist", [])
	for i in range(n if m.size() == 2 else 0):
		_fog(x + rnd(-0.3, 0.3) * size, y + rnd(-0.3, 0.3) * size, Color(String(m[i % 2])), size * rnd(0.7, 1.2), rnd(0.4, 0.75), push)


func _fog(x: float, y: float, c: Color, size: float, life: float, push := 0.0) -> void:
	_bit("fog", x, y, Vector2(rnd(-0.4, 0.4) + push, rnd(0.0, 0.7)), life, {"g": 0.0, "s": size, "vr": rnd(-1.5, 1.5), "c": c, "n": _rng.randi() % 4})


## A tongue of flame that climbs off something burning.
func lick(x: float, y: float) -> void:
	_bit("flame", x, y, Vector2(rnd(-0.3, 0.3), rnd(1.0, 2.2)), rnd(0.3, 0.55), {"g": 0.0, "s": rnd(0.25, 0.5), "vr": rnd(-3, 3), "n": _rng.randi() % 4})


## Hot steam rolls out to both sides.
func steam(x: float, radius: float) -> void:
	_bit("ring", x, 0.9, Vector2.ZERO, 0.4, {"g": 0.0, "s": radius, "c": Color(1.0, 0.95, 0.85)})
	for i in range(16):
		_bit("smoke", x + rnd(-0.4, 0.4), rnd(0.3, 1.6), Vector2(rnd(-1.0, 1.0) * radius * 1.6, rnd(0.3, 1.8)), rnd(0.6, 1.1), {"g": 0.0, "s": rnd(0.35, 0.6), "c": Color(0.95, 0.97, 1.0, 0.5)})


## The frost grenade opens: a cold ring, snow, rime on the floor.
func frost(x: float, radius: float) -> void:
	var st := Shots.style("cryo")
	_bit("pop", x, 0.8, Vector2.ZERO, 0.18, {"g": 0.0, "s": radius * 1.3, "c": Color(0.6, 0.9, 1.0)})
	_bit("ring", x, 0.7, Vector2.ZERO, 0.45, {"g": 0.0, "s": radius * 1.2, "c": Color(0.5, 0.85, 1.0)})
	for i in range(9):
		cloud(x + rnd(-0.8, 0.8) * radius, rnd(0.3, 1.5), st, 1, 1.3)
	shower(x, 0.8, st, 14)
	marks.append({"k": "rime", "p": Vector2(x, base), "s": radius, "t": 0.0, "life": 7.0})


## A lightning bolt between two points; it flickers and goes.
func bolt(from: Vector2, to: Vector2, look: String) -> void:
	_bit("bolt", from.x, from.y, Vector2.ZERO, 0.16, {"g": 0.0, "to": to, "c": Color(Shots.style(look).get("glow", "#8ac8ff"))})
	for i in range(3):
		_bit("spark", to.x, to.y, Vector2(rnd(-5, 5), rnd(-1, 6)), rnd(0.12, 0.28), {"c": Color(0.75, 0.9, 1.0)})


## What a dressed sword leaves along its cut.
func sweep(x: float, y: float, face: float, radius: float, style: Dictionary) -> void:
	for i in range(7):
		var a := lerpf(1.9, -0.3, i / 6.0)
		var p := Vector2(x + cos(a) * face * radius * 0.92, maxf(0.3, y + sin(a) * radius * 0.92))
		cloud(p.x, p.y, style, 1, 0.7)
		if i % 2 == 0:
			shower(p.x, p.y, style, 1, face)


func boom(x: float, radius: float) -> void:
	_bit("pop", x, 0.8, Vector2.ZERO, 0.16, {"g": 0.0, "s": radius * 1.5, "c": Color(1.0, 0.95, 0.75)})
	_bit("ring", x, 0.7, Vector2.ZERO, 0.38, {"g": 0.0, "s": radius * 1.25, "c": Color(1.0, 0.75, 0.35)})
	for i in range(13):
		_bit("fire", x + rnd(-0.5, 0.5), 0.5 + rnd(-0.2, 0.5), Vector2(rnd(-3.2, 3.2), rnd(0.2, 3.6)), rnd(0.3, 0.6), {"g": -1.0, "s": rnd(0.45, 0.95) * radius * 0.45})
	for i in range(9):
		_bit("smoke", x + rnd(-0.8, 0.8), 0.6, Vector2(rnd(-1.4, 1.4), rnd(0.8, 2.4)), rnd(0.8, 1.5), {"g": 0.0, "s": rnd(0.5, 1.0) * radius * 0.4, "c": Color(0.13, 0.1, 0.14, 0.6)})
	for i in range(18):
		_bit("spark", x, 0.6, Vector2(rnd(-9, 9), rnd(1, 9)), rnd(0.3, 0.7), {"c": Color(1.0, 0.7, 0.25)})
	marks.append({"k": "scorch", "p": Vector2(x, base), "s": radius * 0.55, "t": 0.0, "life": 9.0})


func slam(x: float, radius: float) -> void:
	_bit("ring", x, 0.1, Vector2.ZERO, 0.4, {"g": 0.0, "s": radius, "flat": 0.25, "c": Color(1.0, 0.5, 0.4)})
	for i in range(14):
		dust(x + rnd(-radius, radius) * 0.7, 0.0, 1.6)
	for i in range(8):
		_bit("rock", x + rnd(-1, 1), 0.1, Vector2(rnd(-3, 3), rnd(3, 6.5)), 1.4, {"vr": rnd(-12, 12), "bounce": true, "s": rnd(0.6, 1.4)})


func dust(x: float, dir: float, s := 1.0) -> void:
	_bit("smoke", x, 0.08, Vector2(-dir * rnd(0.3, 1.2), rnd(0.2, 0.8)), rnd(0.3, 0.55), {"g": 0.0, "s": 0.2 * s, "c": Color(0.75, 0.7, 0.8, 0.34)})


## A streak left behind by a dash.
func rush(x: float, dir: float) -> void:
	_bit("streak", x, rnd(0.4, 2.4), Vector2(-dir, 0), 0.2, {"g": 0.0, "s": rnd(0.6, 1.4), "c": Color(0.6, 0.95, 1.0, 0.6)})


## Coins or crystals that jump out of a body and then fly to the hero.
func reward(kind: String, x: float, n: int) -> void:
	for i in range(n):
		_bit("reward", x, 1.1, Vector2(rnd(-2.4, 2.4), rnd(3.4, 5.6)), 1.5 + i * 0.05, {"tex": HeroCast.picture(PROPS + kind + ".png"), "s": 0.62 if kind == "coin" else 0.8, "coin": kind == "coin"})


## A round rings on a shield: hard blue-white sparks thrown back at the shooter.
func clang(x: float, y: float, dir: float) -> void:
	_bit("pop", x, y, Vector2.ZERO, 0.09, {"g": 0.0, "s": 0.34, "c": Color(0.75, 0.9, 1.0)})
	for i in range(5):
		_bit("spark", x, y, Vector2(dir * rnd(2, 7), rnd(-3, 5)), rnd(0.12, 0.26), {"c": Color(0.8, 0.92, 1.0)})


## Rings of a scream that spread from the mouth.
func wail(x: float, y: float, dir: float) -> void:
	for i in range(4):
		_bit("ring", x + dir * 0.2 * i, y, Vector2(dir * 5.0, 0), 0.35 + 0.12 * i, {"g": 0.0, "s": 1.3 + 0.55 * i, "c": Color(1.0, 0.35, 0.7)})


## Chips of the barricade.
func splinters(x: float, y: float) -> void:
	for i in range(7):
		_bit("rock", x, y + rnd(-0.6, 0.6), Vector2(rnd(-1, 3.4), rnd(1.5, 5)), rnd(0.5, 0.9), {"vr": rnd(-12, 12), "bounce": true, "s": rnd(0.4, 1.0), "c": Color(0.62, 0.42, 0.22)})
	dust(x, -1.0, 1.4)


func sparkle(x: float, y: float, c: Color) -> void:
	for i in range(14):
		var a := TAU * i / 14.0
		_bit("glint", x, y, Vector2(cos(a), sin(a)) * rnd(1.4, 3.2), rnd(0.3, 0.6), {"g": 0.0, "s": rnd(0.6, 1.2), "c": c})


func _process(dt: float) -> void:
	if main == null or main.mode == "pause":
		return
	clock += dt
	_trails(dt)
	var keep: Array = []
	for b in bits:
		b.t += dt
		if b.t >= b.life:
			continue
		if b.k == "flash":
			keep.append(b)
			continue
		if b.k == "reward" and b.t > 0.55:           # magnet
			var goal := Vector2(main.hero_x, 1.3)
			b.p = b.p.lerp(goal, minf(1.0, dt * (4.0 + b.t * 14.0)))
			if b.p.distance_to(goal) < 0.35:
				main.sfx.play("coin" if b.coin else "gem")
				_bit("pop", b.p.x, b.p.y, Vector2.ZERO, 0.12, {"g": 0.0, "s": 0.3, "c": Color(1.0, 0.85, 0.4) if b.coin else Color(0.5, 0.85, 1.0)})
				continue
			keep.append(b)
			continue
		b.v.y -= b.g * dt
		b.p += b.v * dt
		b.r += b.vr * dt
		if b.p.y < b.f + 0.05 and b.g > 0.0 and b.v.y < 0.0:
			if b.k == "blood":
				if marks.size() > 70:
					marks.pop_front()
				marks.append({"k": "splat", "p": Vector2(b.p.x, b.f + rnd(-0.16, 0.05)), "s": b.s * rnd(0.8, 1.5), "t": 0.0, "life": 7.0, "c": b.c})
				continue
			b.p.y = b.f + 0.05
			if b.has("snd"):
				main.sfx.play(b.snd)
				b.erase("snd")
			if b.has("bounce") and b.v.y < -1.6:
				b.v = Vector2(b.v.x * 0.55, -b.v.y * 0.36)
				b.vr *= 0.5
			else:
				b.v = Vector2.ZERO
				b.vr = 0.0
				if b.k == "sprite":
					b.r = lerp_angle(b.r, roundf(b.r / PI) * PI, minf(1.0, dt * 14.0))
		keep.append(b)
	bits = keep
	var mk: Array = []
	for m in marks:
		m.t += dt
		if m.t < m.life:
			mk.append(m)
	marks = mk
	queue_redraw()
	light.queue_redraw()
	ground.queue_redraw()


## Fog and little pictures that dressed rounds leave behind, flames on whoever burns, cold breath of the frozen.
func _trails(dt: float) -> void:
	for b in main.bullets:
		var s := Shots.style(b.look)
		if s.is_empty() or b.gun == "flamer" or (b.x - b.x0) * b.v < 0.0:
			continue
		b.trail = float(b.get("trail", 0.0)) - dt
		if b.trail > 0.0:
			continue
		b.trail = 0.05 if b.gun in ["pistol", "plasma"] else 0.1
		var m: Array = s.mist
		_fog(b.x - signf(b.v) * 0.3, b.y, Color(String(m[_rng.randi() % 2])), 0.4 + float(s.get("wide", 0.2)) * 0.6, 0.4)
		if _rng.randf() < 0.22:
			shower(b.x, b.y, s, 1, -signf(b.v) * 0.3)
	for p in main.spits:
		if p.look == "shard" and _rng.randf() < dt * 22.0:
			cloud(p.x, p.y, Shots.style("shard"), 1, 0.5)
	for e in main.enemies:
		var tall: float = main.elements.tall(e)
		if e.burn > 0.0 and _rng.randf() < dt * 16.0:
			lick(e.x + rnd(-0.4, 0.4), rnd(0.15, 0.8) * tall)
		if e.ice > 0.0 and _rng.randf() < dt * 6.0:
			cloud(e.x, rnd(0.2, 0.9) * tall, Shots.style("cryo"), 1, 0.6)
		if e.zap > 0.0 and _rng.randf() < dt * 14.0:
			var a := Vector2(e.x + rnd(-0.5, 0.5), rnd(0.2, 0.9) * tall)
			bolt(a, a + Vector2(rnd(-0.7, 0.7), rnd(-0.7, 0.7)), "tesla")
		if e.kind == "third" and _rng.randf() < dt * 9.0:
			cloud(e.x + rnd(-0.7, 0.7), rnd(0.1, 2.6), Shots.style("shard"), 1, 0.7)


func _dot(on: Node2D, p: Vector2, r: float, c: Color, flat := 1.0) -> void:
	on.draw_texture_rect(Living.soft_dot(), Rect2(p - Vector2(r, r * flat), Vector2(r * 2.0, r * 2.0 * flat)), false, c)


func _spr(tex: Texture2D, p: Vector2, rot: float, s: Vector2, c := Color.WHITE) -> void:
	draw_set_transform(p, rot, s)
	draw_texture(tex, -tex.get_size() * 0.5, c)
	draw_set_transform(Vector2.ZERO)


## The camp to defend and the plane to reach stand behind everybody.
func _draw_stage() -> void:
	if not main.camp.is_empty():
		var t := HeroCast.picture(STAGE + "camp.png")
		var h := 4.3 * U
		var w := h * t.get_width() / t.get_height()
		var hit: float = main.camp.flash
		var jolt := Vector2(-6.0 * hit * absf(sin(clock * 50.0)), 0)
		var worn: float = main.camp.hp / main.camp.hpmax
		ground.draw_texture_rect(t, Rect2(at(main.camp.x + 0.5, 0.0) + Vector2(-w, -h * 0.985) + jolt, Vector2(w, h)), false, Color.WHITE.lerp(Color(1.0, 0.45, 0.4), hit * 0.6).darkened(0.35 * (1.0 - worn)))
	for r in main.stage.relics:                  # a thing to collect: a ring that fills while one stands in it
		var c: Dictionary = main.tuning.collect
		var p := at(r.x, 0.0)
		var u: float = r.t / float(c.time)
		ground.draw_set_transform(p, 0.0, Vector2(1.0, 0.26))
		ground.draw_circle(Vector2.ZERO, float(c.reach) * U, Color(0.2, 0.9, 1.0, 0.16 + 0.06 * sin(clock * 4.0)))
		ground.draw_arc(Vector2.ZERO, float(c.reach) * U, 0.0, TAU, 48, Color(0.5, 1.0, 1.0, 0.8), 6.0)
		if u > 0.0:
			ground.draw_arc(Vector2.ZERO, float(c.reach) * U * 0.86, -PI * 0.5, -PI * 0.5 + TAU * u, 48, Color(1.0, 0.85, 0.3), 12.0)
		ground.draw_set_transform(Vector2.ZERO)
	for e in main.enemies:                       # champions and the marked one stand in a pool of their light
		var g: Color = main.stage.glow(e)
		if g.a > 0.0:
			var size: float = 1.5 if e.get("marked", false) else 1.0
			ground.draw_texture_rect(Living.puff(), Rect2(at(e.x, 1.3) - Vector2(1.5, 2.1) * U * size, Vector2(3.0, 4.2) * U * size), false, Color(g, 0.55 + 0.15 * sin(clock * 5.0 + e.seed)))
			ground.draw_set_transform(at(e.x, 0.0), 0.0, Vector2(1.0, 0.25))
			ground.draw_arc(Vector2.ZERO, 0.75 * U * size, 0.0, TAU, 40, Color(g, 0.9), 7.0)
			ground.draw_set_transform(Vector2.ZERO)
	if main.goal == "reach" and main.rule() != "ride":
		var t := HeroCast.picture(STAGE + "plane.png")
		var x: float = main.finish_x()
		var fly: Vector2 = main.plane_at()
		var h := 5.0 * U
		var w := h * t.get_width() / t.get_height()
		var sh := at(x + fly.x, 0.0)
		ground.draw_texture_rect(Living.puff(), Rect2(sh + Vector2(0, -34), Vector2(w, 68)), false, Color(0, 0, 0, 0.6 / (1.0 + fly.y * 2.0)))
		ground.draw_set_transform(at(x + fly.x, fly.y - 0.05) + Vector2(0, 3.0 * sin(clock * 31.0)) , -minf(0.16, fly.y * 0.07))
		ground.draw_texture_rect(t, Rect2(Vector2(-0.6 * U, -h), Vector2(w, h)), false)
		ground.draw_set_transform(Vector2.ZERO)
		for i in range(3):                       # lamps and arrows show the way to the ramp, one after another
			var on := clampf(sin(clock * 5.0 - i * -1.1) * 1.6, 0.0, 1.0)
			_sign("arrow" if i < 2 else "flare", x - 2.2 - i * 2.6, 1.25 if i < 2 else 0.95, on)
		for m in range(10, int(x) - 8, 10):      # a post every ten metres
			if absf(m - main.cam.position.x) < 9.0:
				var r := _sign("post", m, 1.9, 0.0)
				ground.draw_string_outline(main.ui.font, r.position + Vector2(0, r.size.y * 0.42), Words.t("%d м") % int(x - m), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, 8, Color(0.03, 0.08, 0.06))
				ground.draw_string(main.ui.font, r.position + Vector2(0, r.size.y * 0.42), Words.t("%d м") % int(x - m), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, Color(0.92, 1.0, 0.86))


## A painted sign standing at x, h units tall; `lit` 0..1 makes its lamps shine. Returns where it was drawn.
func _sign(kind: String, x: float, h: float, lit: float) -> Rect2:
	var t := HeroCast.picture(STAGE + kind + ".png")
	var w := h * U * t.get_width() / t.get_height()
	var foot := at(x, -0.06)
	var r := Rect2(foot + Vector2(-w * 0.5, -h * U), Vector2(w, h * U))
	ground.draw_texture_rect(Living.puff(), Rect2(foot + Vector2(-w * 0.5, -12), Vector2(w, 26)), false, Color(0, 0, 0, 0.55))
	ground.draw_texture_rect(t, r, false, Color(0.62, 0.62, 0.7).lerp(Color(1.12, 1.12, 1.12), lit) if kind != "post" else Color.WHITE)
	if lit > 0.02:
		var c := r.position + r.size * Vector2(0.5, 0.36)
		ground.draw_texture_rect(Living.soft_dot(), Rect2(c - Vector2(w, w) * 0.8, Vector2(w, w) * 1.6), false, Color(0.4, 1.0, 0.45, 0.34 * lit))
	return r


func _draw_ground() -> void:
	_draw_stage()
	for m in marks:
		var p := at(m.p.x, m.p.y)
		var a: float = clampf((m.life - m.t) / 1.5, 0.0, 1.0)
		if m.k == "rime":
			ground.draw_texture_rect(Living.puff(), Rect2(p - Vector2(m.s * U, m.s * U * 0.2), Vector2(m.s * U * 2.0, m.s * U * 0.4)), false, Color(0.7, 0.92, 1.0, 0.6 * a))
			for i in range(9):
				var q := p + Vector2((i - 4) * m.s * 21.0, 7.0 * sin(i * 2.4))
				ground.draw_colored_polygon(PackedVector2Array([q + Vector2(-7, 3), q + Vector2(sin(i * 5.0) * 7.0, -13.0 - 7.0 * absf(sin(i * 1.7))), q + Vector2(8, 3)]), Color(0.78, 0.95, 1.0, 0.75 * a))
		elif m.k == "scorch":
			ground.draw_texture_rect(Living.puff(), Rect2(p - Vector2(m.s * U, m.s * U * 0.22), Vector2(m.s * U * 2.0, m.s * U * 0.44)), false, Color(0.02, 0.01, 0.03, 0.75 * a))
		elif m.k == "pool":                          # spreads slowly under the body
			var grow: float = 0.25 + 0.75 * minf(1.0, m.t * 0.7)
			ground.draw_set_transform(p, 0.0, Vector2(1.0, 0.2))
			for q in [[0.0, 0.0, 1.0], [0.62, 0.4, 0.55], [-0.7, 0.2, 0.5], [0.2, -0.7, 0.45]]:
				Living.spot(ground, Vector2(q[0], q[1]) * m.s * U * grow, m.s * U * grow * q[2], Color(m.c, 0.9 * a))
			Living.spot(ground, Vector2(-0.2, -0.25) * m.s * U * grow, m.s * U * grow * 0.3, Color(0.85, 0.25, 0.3, 0.5 * a))
			ground.draw_set_transform(Vector2.ZERO)
		else:
			var grow: float = minf(1.0, m.t * 9.0)
			ground.draw_set_transform(p, 0.0, Vector2(1.0, 0.34))
			Living.spot(ground, Vector2.ZERO, 9.0 * m.s * grow, Color(m.c, 0.85 * a))
			Living.spot(ground, Vector2(9.0 * m.s, 5.0), 4.0 * m.s * grow, Color(m.c, 0.85 * a))
			ground.draw_set_transform(Vector2.ZERO)
	if main.game_mode == "royale":
		main.royale.look.behind(ground, main.royale, clock)
	main.omens.draw_on(ground, self, U, clock)
	main.moves.draw_on(ground, self, U, clock)
	main.hunt.draw_on(ground, self, U, clock)
	gear.main = main
	gear.ground(ground, clock)
	for f in main.elements.falls:                # where a crystal will come down
		var u: float = 1.0 - f.t / f.full
		ground.draw_set_transform(at(f.x, 0.02), 0.0, Vector2(1.0, 0.2))
		Living.spot(ground, Vector2.ZERO, f.r * U, Color(0.75, 0.2, 1.0, 0.18 + 0.3 * u))
		ground.draw_arc(Vector2.ZERO, f.r * U * (1.6 - 0.6 * u), 0.0, TAU, 40, Color(0.9, 0.5, 1.0, 0.9), 6.0)
		ground.draw_set_transform(Vector2.ZERO)
	for q in main.elements.barrels:
		var t := HeroCast.picture(PROPS + "barrel.png")
		var h := 1.35 * U
		var w := h * t.get_width() / t.get_height()
		var swell: float = 1.0 + (0.08 * absf(sin(clock * 40.0)) if q.fuse >= 0.0 else 0.0)
		ground.draw_texture_rect(Living.puff(), Rect2(at(q.x, 0.0) + Vector2(-w * 0.75, -14), Vector2(w * 1.5, 30)), false, Color(0, 0, 0, 0.6))
		ground.draw_set_transform(at(q.x, -0.02) + Vector2(3.0 * q.hit * sin(clock * 60.0), 0), 0.0, Vector2(swell, swell))
		ground.draw_texture_rect(t, Rect2(Vector2(-w * 0.5, -h), Vector2(w, h)), false, Color.WHITE.lerp(Color(1.6, 1.2, 1.0), maxf(q.hit * 0.6, 0.7 if q.fuse >= 0.0 and fmod(clock, 0.12) < 0.06 else 0.0)))
		ground.draw_set_transform(Vector2.ZERO)
	for e in main.enemies:
		if e.tele != null:
			var p := at(e.tele.x, 0.02)
			var beat := 0.5 + 0.5 * sin(clock * 22.0)
			ground.draw_set_transform(p, 0.0, Vector2(1.0, 0.2))
			Living.spot(ground, Vector2.ZERO, e.tele.r * U, Color(1.0, 0.08, 0.15, 0.22 + 0.2 * beat))
			ground.draw_arc(Vector2.ZERO, e.tele.r * U, 0.0, TAU, 48, Color(1.0, 0.25, 0.25, 0.9), 7.0)
			ground.draw_arc(Vector2.ZERO, e.tele.r * U * fposmod(clock * 1.8, 1.0), 0.0, TAU, 40, Color(1.0, 0.5, 0.4, 0.5), 5.0)
			ground.draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	for b in main.bullets:                           # the body of the flame: solid, so it stays orange before any light
		if b.gun == "flamer":
			_flame(b)
	if main == null:
		return
	for l in main.loot:
		var tex := HeroCast.picture(PROPS + String(l.kind) + ".png")
		var pop := minf(1.0, l.t * 5.0)
		var grow := pop * (1.0 + 0.25 * sin(pop * PI))
		var left: float = float(main.tuning.loot.life) - l.t
		if left > 2.5 or fmod(left, 0.3) > 0.12:
			var sq := 1.0 + 0.06 * sin(l.t * 5.0)
			_spr(tex, at(l.x, 0.42 + 0.08 * sin(l.t * 3.0)), 0.06 * sin(l.t * 2.0), Vector2(grow * sq, grow / sq) * 0.95)
	main.omens.draw_over(self, self, U, clock)
	main.hunt.draw_over(self, self, U, clock)
	main.moves.draw_over(self, self, U, clock)
	gear.main = main
	gear.over(self, clock)
	for s in main.spits:                             # painted things on their way: a pizza box, a snowball, a hook
		gear.spit(self, s, at(s.x, s.y + 0.06 * sin(clock * 12.0)), clock)
	for n in main.nades:
		var t := HeroCast.picture(PROPS + ("cryo.png" if n.get("kind", "") == "cryo" else "grenade.png"))
		_spr(t, at(n.x, n.y + 0.08), n.t * 13.0, Vector2.ONE * 0.62)
	for b in bits:
		var p := at(b.p.x, b.p.y)
		var u: float = b.t / b.life
		match b.k:
			"blood":
				var d := Vector2(b.v.x, -b.v.y)
				var tail := d.limit_length(7.0) * 2.2
				draw_line(p, p - tail, b.c, 6.5 * b.s)
				Living.spot(self, p, 4.6 * b.s, b.c)
				Living.spot(self, p + Vector2(-1.2, -1.4) * b.s, 1.3 * b.s, Color(1.0, 0.6, 0.6, 0.8))
			"mist":
				_dot(self, p, b.s * U * (0.5 + u), Color(b.c, b.c.a * (1.0 - u)))
			"mote":
				var c := Color(b.c, minf(1.0, 2.4 * (1.0 - u)))
				var r: float = 9.0 * b.s
				if b.shape == "dot":
					Living.spot(self, p, r * (1.0 - 0.6 * u), c)
				else:                                    # a leaf or a splinter of ice, turning
					var ax := Vector2.from_angle(b.r + b.t * b.vr * 2.0)
					var w := ax.orthogonal() * r * (0.55 if b.shape == "leaf" else 0.32)
					draw_colored_polygon(PackedVector2Array([p - ax * r * 1.3, p + w, p + ax * r * 1.3, p - w]), c)
			"smoke":
				draw_texture_rect(Living.puff(), Rect2(p - Vector2.ONE * b.s * U * (0.6 + u), Vector2.ONE * b.s * U * (1.2 + 2.0 * u)), false, Color(b.c, b.c.a * (1.0 - u)))
			"pic":
				var a := minf(1.0, (1.0 - u) * 3.0)
				draw_set_transform(p, b.r, Vector2.ONE * minf(1.0, b.t * 14.0 + 0.3))
				draw_texture_rect(b.tex, Rect2(Vector2.ONE * b.s * -0.5 * U, Vector2.ONE * b.s * U), false, Color(1, 1, 1, a))
				draw_set_transform(Vector2.ZERO)
			"sprite", "reward":
				var fade := Color(1, 1, 1, clampf((b.life - b.t) * 3.0, 0.0, 1.0) if b.k == "sprite" else 1.0)
				var sx: float = cos(clock * 9.0 + b.r) if b.k == "reward" and b.coin else 1.0
				_spr(b.tex, p, b.r if b.k == "sprite" else 0.0, Vector2(sx * b.s * b.get("flip", 1.0), b.s), fade)
			"rock":
				draw_set_transform(p, b.r, Vector2.ONE * b.s)
				var a := clampf((b.life - b.t) * 3.0, 0.0, 1.0)
				draw_colored_polygon(PackedVector2Array([Vector2(-10, 5), Vector2(-7, -7), Vector2(4, -9), Vector2(10, 1), Vector2(5, 8)]), Color(0.08, 0.05, 0.1, a))
				draw_colored_polygon(PackedVector2Array([Vector2(-7, 3), Vector2(-5, -5), Vector2(3, -6), Vector2(7, 0), Vector2(3, 5)]), Color(b.c if b.c != Color.WHITE else Color(0.5, 0.45, 0.55), a))
				draw_set_transform(Vector2.ZERO)
	if main.game_mode == "royale":
		main.royale.look.before(self, main.royale, clock)


func _draw_light() -> void:
	if main == null:
		return
	main.hunt.draw_light(light, self, U, clock)
	for l in main.loot:
		var c := Color(1.0, 0.35, 0.4) if l.kind == "medkit" else Color(1.0, 0.8, 0.3)
		_dot(light, at(l.x, 0.4), 70.0 + 10.0 * sin(clock * 4.0), Color(c, 0.35))
		var glow := Color(c, 0.16 + 0.06 * sin(clock * 4.0))
		light.draw_polygon(PackedVector2Array([at(l.x - 0.3, 0.1), at(l.x + 0.3, 0.1), at(l.x + 0.16, 2.4), at(l.x - 0.16, 2.4)]), PackedColorArray([glow, glow, Color(c, 0.0), Color(c, 0.0)]))
	for r in main.stage.relics:
		var p := at(r.x, 1.1 + 0.12 * sin(clock * 3.0))
		var c := Color(0.35, 0.95, 1.0)
		light.draw_polygon(PackedVector2Array([at(r.x - 0.5, 0.0), at(r.x + 0.5, 0.0), at(r.x + 0.3, 6.0), at(r.x - 0.3, 6.0)]), PackedColorArray([Color(c, 0.4), Color(c, 0.4), Color(c, 0.0), Color(c, 0.0)]))
		_dot(light, p, 120.0, Color(c, 0.6))
		var t := HeroCast.picture(PROPS + "gem.png")
		light.draw_texture_rect(t, Rect2(p - Vector2(44, 44), Vector2(88, 88)), false)
	for n in main.nades:
		if fmod(n.t, 0.2) < 0.1:
			_dot(light, at(n.x, n.y + 0.3), 26.0, Color(1.0, 0.2, 0.1, 0.9) if n.get("kind", "") != "cryo" else Color(0.3, 0.8, 1.0, 0.9))
	for b in main.bullets:
		var p := at(b.x, b.y)
		var dir := signf(b.v)
		if (b.x - b.x0) * dir < 0.05:                # still inside the barrel
			continue
		if b.gun == "flamer":                        # the flame widens on its way
			var far := clampf(absf(b.x - b.x0) / 4.4, 0.0, 1.0)
			var r := U * (0.16 + 0.62 * far)
			var hot := Color(1.0, 0.85, 0.45).lerp(Color(1.0, 0.22, 0.05), far)
			var up := Vector2(0, 14.0 * far * sin(clock * 20.0 + b.off * 7.0 + b.age * 9.0) - 16.0 * far)
			for i in range(2):                       # two tongues turning against each other, white hot at the nozzle
				_fog_at(p + up - Vector2(dir * i * r * 0.5, 0), r * 1.15, Color(hot, 1.0 - far * far * 0.7), (int(b.off * 97.0) + i) & 3, (b.age * 7.0 + b.off * 9.0) * (1.0 - i * 2.0))
			_dot(light, p + up * 0.5, r * 0.95, Color(1.0, 0.42, 0.08, 0.7 * (1.0 - far * 0.6)))
			_dot(light, p, r * 0.5, Color(1.0, 0.95, 0.7, 0.95 * (1.0 - far)))
			continue
		var style := Shots.style(b.look)
		if style.has("shape") and b.look != "plasma":   # the body itself is in src/shots.gd
			var c := Color(style.glow)
			for i in range(3):
				_dot(light, p - Vector2(dir * i * 24.0, 0), (46.0 if style.get("halo", false) else 32.0) * (1.0 - i * 0.24), Color(c, 0.42 - i * 0.12))
			if style.get("halo", false):
				for i in range(2):
					light.draw_arc(p, 34.0 + i * 9.0, clock * (14.0 - i * 25.0), clock * (14.0 - i * 25.0) + 2.6, 16, Color(c.lerp(Color(1.0, 0.4, 0.9), i), 0.85), 3.0)
			continue
		if b.gun == "plasma":
			var r := 26.0 + 5.0 * sin(clock * 40.0 + b.y * 9.0)
			for i in range(5):
				_dot(light, p - Vector2(dir * i * 17.0, 4.0 * sin(clock * 30.0 - i)), r * (1.0 - i * 0.16), Color(0.85, 0.2, 1.0, 0.7 - i * 0.12))
			_dot(light, p, 13.0, Color(1, 1, 1, 1))
			light.draw_arc(p, 15.0, clock * 20.0, clock * 20.0 + 3.6, 14, Color(1.0, 0.7, 1.0, 0.9), 2.5)
			continue
		var long: float = 0.9 if b.gun == "shotgun" else 1.25
		var w: float = 5.0 if b.gun != "minigun" else 4.0
		var back := p - Vector2(dir * U * long * minf(1.0, absf(b.x - b.x0) / long), 0)
		light.draw_polygon(PackedVector2Array([p + Vector2(0, -w), back, p + Vector2(0, w)]), PackedColorArray([Color(1.0, 0.7, 0.25, 0.85), Color(1.0, 0.4, 0.1, 0.0), Color(1.0, 0.7, 0.25, 0.85)]))
		_dot(light, p, 17.0, Color(1.0, 0.65, 0.2, 0.75))
		light.draw_colored_polygon(PackedVector2Array([p + Vector2(-dir * 10, -3.4), p + Vector2(dir * 4, -3.4), p + Vector2(dir * 12, 0), p + Vector2(dir * 4, 3.4), p + Vector2(-dir * 10, 3.4)]), Color(1.0, 0.96, 0.8))
	gear.light(light, clock)
	if main.web_t > 0.0 and main.web_look in ["", "web", "root"]:
		_web(at(main.hero_x, 1.1), 95.0, minf(1.0, main.web_t * 3.0), 0.0)
	elif main.web_t > 0.0:                           # frost, ink or honey instead of a web
		var c := Color(main.tuning.throws.get(main.web_look, {}).get("glow", "#9ad8ff" if main.web_look == "ice" else "#ffe08a"))
		_dot(light, at(main.hero_x, 1.0), 120.0, Color(c, 0.45 * minf(1.0, main.web_t * 3.0)))
	for s in main.spits:
		var p := at(s.x, s.y + 0.06 * sin(clock * 12.0))
		if s.look == "round":
			var back := p - Vector2(signf(s.v) * 80.0, 0)
			light.draw_polygon(PackedVector2Array([p + Vector2(0, -4), back, p + Vector2(0, 4)]), PackedColorArray([Color(1.0, 0.35, 0.2, 0.95), Color(1.0, 0.2, 0.1, 0.0), Color(1.0, 0.35, 0.2, 0.95)]))
			_dot(light, p, 20.0, Color(1.0, 0.35, 0.2, 0.8))
			_dot(light, p, 8.0, Color(1.0, 0.95, 0.85))
			continue
		if main.tuning.throws.has(s.look):
			var g: Dictionary = main.tuning.throws[s.look]
			var c := Color(g.glow)
			if g.has("pic"):
				_dot(light, p, 46.0, Color(c, 0.3))
				continue
			for i in range(6):                       # a ball of fire, frost, sparks or light with its tail
				_dot(light, p + Vector2(-signf(s.v) * i * 15.0, 5.0 * sin(clock * 22.0 - i * 1.1)), 34.0 - i * 4.4, Color(c, 0.75 - i * 0.11))
			_dot(light, p, 14.0, Color(1, 1, 1, 0.95))
			if s.look == "spark":
				for i in range(3):
					light.draw_line(p, p + Vector2.from_angle(clock * 31.0 + i * 2.1) * rnd(16, 34), Color(0.9, 0.95, 1.0), 2.5)
			continue
		if s.look == "shard":
			_dot(light, p, 44.0, Color(0.8, 0.35, 1.0, 0.5))
			continue
		if s.web > 0.0:
			light.draw_line(p, p - Vector2(signf(s.v) * 90.0, 6.0 * sin(clock * 20.0)), Color(0.9, 0.92, 1.0, 0.5), 3.0)
			_web(p, 30.0, 1.0, clock * 9.0)
			continue
		for i in range(6):
			_dot(light, p + Vector2(-signf(s.v) * i * 13.0, 7.0 * sin(clock * 16.0 - i * 0.9)), 27.0 - i * 3.6, Color(0.45, 1.0, 0.1, 0.6 - i * 0.08))
		_dot(light, p, 14.0, Color(0.95, 1, 0.7, 1))
	for b in bits:
		var p := at(b.p.x, b.p.y)
		var u: float = b.t / b.life
		match b.k:
			"fog":
				_fog_at(p, b.s * U * (0.55 + 0.75 * u), Color(b.c, 0.62 * minf(1.0, u * 8.0) * (1.0 - u)), b.n, b.r)
			"flame":
				_fog_at(p, b.s * U * (1.0 - 0.55 * u), Color(Color(1.0, 0.75, 0.25).lerp(Color(1.0, 0.15, 0.03), u), 1.0 - u * 0.7), b.n, b.r)
				_dot(light, p, b.s * U * 0.4 * (1.0 - u), Color(1.0, 0.85, 0.5, 0.6))
			"bolt":
				var q := at(b.to.x, b.to.y)
				var line := PackedVector2Array([p])
				var side := (q - p).orthogonal().normalized()
				var many := clampi(int(p.distance_to(q) / 26.0), 3, 16)
				for i in range(1, many):
					line.append(p.lerp(q, float(i) / many) + side * rnd(-17.0, 17.0))
				line.append(q)
				light.draw_polyline(line, Color(b.c, 0.4 * (1.0 - u)), 16.0)
				light.draw_polyline(line, Color(b.c, 1.0 - u), 6.0)
				light.draw_polyline(line, Color(1, 1, 1, 1.0 - u), 2.5)
				_dot(light, q, 44.0, Color(b.c, 0.7 * (1.0 - u)))
			"flash":
				var d: float = b.v.x
				_dot(light, p, 62.0 * b.s, Color(b.c, 0.8 * (1.0 - u)))
				for r in [[0.0, 95.0, 13.0], [0.5, 50.0, 10.0], [-0.5, 50.0, 10.0], [1.15, 30.0, 8.0], [-1.15, 30.0, 8.0]]:
					var ax: Vector2 = Vector2.from_angle(r[0]) * Vector2(d, 1.0)
					var side: Vector2 = ax.orthogonal() * r[2] * b.s
					light.draw_colored_polygon(PackedVector2Array([p + side, p + ax * r[1] * b.s, p - side]), Color(b.c, 1.0 - u * 0.6))
				_dot(light, p, 24.0 * b.s, Color(1, 1, 1, 1.0 - u * 0.5))
			"beam":                              # the air in front of the barrel lights up
				var d: float = b.v.x
				var far := p + Vector2(d * 330.0 * b.s, 0)
				var wide: float = 60.0 * b.s
				light.draw_polygon(PackedVector2Array([p + Vector2(0, -6), far + Vector2(0, -wide), far + Vector2(0, wide), p + Vector2(0, 6)]), PackedColorArray([Color(b.c, 0.4 * (1.0 - u)), Color(b.c, 0.0), Color(b.c, 0.0), Color(b.c, 0.4 * (1.0 - u))]))
				light.draw_texture_rect(Living.soft_dot(), Rect2(Vector2(p.x - 150.0 * b.s, -22.0), Vector2(300.0 * b.s, 44.0)), false, Color(b.c, 0.35 * (1.0 - u)))   # and the floor under it
			"pop":
				_dot(light, p, b.s * U * (0.6 + 0.6 * u), Color(b.c, 1.0 - u))
			"fire":
				_dot(light, p, b.s * U * (0.7 + 0.8 * u), Color(1.0, 0.62 - 0.45 * u, 0.12, 1.0 - u))
			"spark":
				light.draw_line(p, p - Vector2(b.v.x, -b.v.y) * 3.4, Color(b.c, 1.0 - u), 3.0)
			"streak":
				light.draw_line(p, p + Vector2(b.v.x * b.s * U, 0), Color(b.c, b.c.a * (1.0 - u)), 4.0)
			"ring":
				light.draw_set_transform(p, 0.0, Vector2(1.0, b.get("flat", 1.0)))
				light.draw_arc(Vector2.ZERO, b.s * U * (0.2 + 0.8 * sqrt(u)), 0.0, TAU, 48, Color(b.c, 1.0 - u), 16.0 * (1.0 - u) + 1.0)
				light.draw_set_transform(Vector2.ZERO)
			"glint":
				var r: float = 15.0 * b.s * (1.0 - u)
				light.draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), b.c, 2.0)
				light.draw_line(p + Vector2(0, -r), p + Vector2(0, r), b.c, 2.0)
			"reward":
				_dot(light, p, 32.0, Color(1.0, 0.75, 0.2, 0.4) if b.coin else Color(0.3, 0.7, 1.0, 0.6))


## One of the four wisps of assets/fx/mist.webp in light.
func _flame(b: Dictionary) -> void:
	var dir := signf(b.v)
	for i in range(5):                               # the gaps between two shots are filled
		var x: float = b.x - dir * i * 0.2
		if (x - b.x0) * dir < 0.05:
			return
		var far := clampf(absf(x - b.x0) / 4.4, 0.0, 1.0)
		var r := U * (0.10 + 0.46 * far)
		var p := at(x, b.y) + Vector2(0, 0.45 * r * sin(clock * 19.0 + x * 5.0 + b.off * 9.0) - 14.0 * far)
		var a := 1.0 - pow(far, 4.0)
		_dot(self, p, r * 1.5, Color(0.86, 0.16, 0.03, 0.85 * a), 0.8)
		_dot(self, p, r * 1.05, Color(1.0, 0.5, 0.06, a), 0.8)
		_dot(self, p, r * 0.6, Color(1.0, 0.93, 0.55, a * (1.0 - far * 0.7)), 0.8)
		if far > 0.25 and i == 0:                    # painted tongues ride on it
			draw_set_transform(p + Vector2(0, -r * 0.4), sin(clock * 14.0 + b.off * 20.0) * 0.6 + dir * 1.1)
			draw_texture_rect(Shots.bit(2), Rect2(-r * 1.1, -r * 1.1, r * 2.2, r * 2.2), false, Color(1, 1, 1, a))
			draw_set_transform(Vector2.ZERO)


func _fog_at(p: Vector2, r: float, c: Color, n: int, turn: float) -> void:
	light.draw_set_transform(p, turn)
	light.draw_texture_rect_region(_mist, Rect2(-r, -r, r * 2.0, r * 2.0), Rect2(n % 2 * 128 + 1, n / 2 * 128 + 1, 126, 126), c)
	light.draw_set_transform(Vector2.ZERO)


## A spider web: spokes and three sagging rings.
func _web(p: Vector2, r: float, a: float, turn: float) -> void:
	var c := Color(0.93, 0.95, 1.0, 0.8 * a)
	for i in range(8):
		var v := Vector2.from_angle(turn + i * TAU / 8.0)
		var n := Vector2.from_angle(turn + (i + 1) * TAU / 8.0)
		light.draw_line(p, p + v * r, c, 2.0)
		for k in [0.35, 0.65, 0.95]:
			var m: Vector2 = p + (v + n) * 0.42 * r * k
			light.draw_polyline(PackedVector2Array([p + v * r * k, m, p + n * r * k]), c, 1.8)


## A letter with an outline at a point of the picture, such as the Z of a sleeping one.
func letter(c: CanvasItem, text: String, p: Vector2, size: int, col: Color) -> void:
	c.draw_string_outline(main.ui.font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color(0.03, 0.05, 0.1, col.a))
	c.draw_string(main.ui.font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
