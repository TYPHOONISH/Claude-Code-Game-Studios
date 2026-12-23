## Everything short-lived in a fight, drawn in one canvas over the characters: tracers, brass,
## dropped magazines, blood, sparks, smoke, explosions, pickups. Coordinates are world units, y up;
## inside the canvas one unit is 100 px. Two helpers draw additive light and marks on the floor.
extends Node2D

const PROPS := "res://assets/sprites/props/"
const U := 100.0
const MAX_BITS := 280
const Living := preload("res://src/living_picture.gd")
const HeroCast := preload("res://src/hero_cast.gd")

var main: Node3D
var light := Node2D.new()     # additive, above
var ground := Node2D.new()    # below the characters; the game puts it on its own layer
var bits: Array = []
var marks: Array = []
var clock := 0.0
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


func _bit(k: String, x: float, y: float, v: Vector2, life: float, more := {}) -> void:
	if bits.size() >= MAX_BITS:
		bits.pop_front()
	var b := {"k": k, "p": Vector2(x, y), "v": v, "t": 0.0, "life": life, "g": 14.0, "r": _rng.randf() * TAU, "vr": 0.0, "s": 1.0, "c": Color.WHITE, "tex": null}
	b.merge(more, true)
	bits.append(b)


func rnd(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func blood(x: float, y: float, n: int, dir := 0.0) -> void:
	for i in range(n):
		_bit("blood", x, y + rnd(-0.2, 0.2), Vector2(rnd(-2.6, 2.6) + dir * rnd(1.0, 5.0), rnd(0.8, 4.8)), 1.4, {"s": rnd(0.6, 1.5), "c": Color(rnd(0.6, 0.85), 0.05, 0.13)})
	_bit("mist", x, y, Vector2(dir * 1.2, 0.4), 0.3, {"g": 0.0, "s": 0.55, "c": Color(0.7, 0.04, 0.12, 0.55)})


const GIBS := ["bone", "eye", "blob", "ribs", "jaw", "brain"]

func gore(x: float, n: int) -> void:
	for i in range(n):
		var tex := HeroCast.picture(PROPS + "gib_%s.png" % GIBS[_rng.randi() % GIBS.size()])
		_bit("sprite", x + rnd(-0.3, 0.3), 1.3, Vector2(rnd(-3.4, 3.4), rnd(3.0, 6.4)), 4.0, {"tex": tex, "s": rnd(0.42, 0.56), "vr": rnd(-14, 14), "bounce": true, "fade": true})


## One drop of blood that falls and leaves a stain.
func drop(x: float, y: float) -> void:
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


func flash(x: float, y: float, dir: float, gun: String) -> void:
	var c := Color(1.0, 0.72, 0.25) if gun != "plasma" else Color(0.95, 0.3, 1.0)
	_bit("flash", x, y, Vector2(dir, 0), 0.07, {"g": 0.0, "s": {"shotgun": 1.7, "minigun": 1.1, "pistol": 0.8}.get(gun, 1.15) * rnd(0.85, 1.15), "c": c})
	for i in range(8 if gun == "shotgun" else 2):
		_bit("spark", x, y, Vector2(dir * rnd(4, 11), rnd(-2, 2.4)), rnd(0.1, 0.22), {"g": 6.0, "c": c})
	_bit("smoke", x, y, Vector2(dir * 0.7, 0.7), 0.5, {"g": 0.0, "s": 0.16 if gun != "shotgun" else 0.34, "c": Color(0.8, 0.78, 0.85, 0.3)})


func hit(x: float, y: float, dir: float, c: Color) -> void:
	_bit("pop", x, y, Vector2.ZERO, 0.1, {"g": 0.0, "s": 0.4, "c": c})
	for i in range(3):
		_bit("spark", x, y, Vector2(-dir * rnd(1, 5), rnd(-1, 4)), 0.18, {"c": c})


func boom(x: float, radius: float) -> void:
	_bit("pop", x, 0.8, Vector2.ZERO, 0.16, {"g": 0.0, "s": radius * 1.5, "c": Color(1.0, 0.95, 0.75)})
	_bit("ring", x, 0.7, Vector2.ZERO, 0.38, {"g": 0.0, "s": radius * 1.25, "c": Color(1.0, 0.75, 0.35)})
	for i in range(13):
		_bit("fire", x + rnd(-0.5, 0.5), 0.5 + rnd(-0.2, 0.5), Vector2(rnd(-3.2, 3.2), rnd(0.2, 3.6)), rnd(0.3, 0.6), {"g": -1.0, "s": rnd(0.45, 0.95) * radius * 0.45})
	for i in range(9):
		_bit("smoke", x + rnd(-0.8, 0.8), 0.6, Vector2(rnd(-1.4, 1.4), rnd(0.8, 2.4)), rnd(0.8, 1.5), {"g": 0.0, "s": rnd(0.5, 1.0) * radius * 0.4, "c": Color(0.13, 0.1, 0.14, 0.6)})
	for i in range(18):
		_bit("spark", x, 0.6, Vector2(rnd(-9, 9), rnd(1, 9)), rnd(0.3, 0.7), {"c": Color(1.0, 0.7, 0.25)})
	marks.append({"k": "scorch", "p": Vector2(x, 0.0), "s": radius * 0.55, "t": 0.0, "life": 9.0})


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


func sparkle(x: float, y: float, c: Color) -> void:
	for i in range(14):
		var a := TAU * i / 14.0
		_bit("glint", x, y, Vector2(cos(a), sin(a)) * rnd(1.4, 3.2), rnd(0.3, 0.6), {"g": 0.0, "s": rnd(0.6, 1.2), "c": c})


func _process(dt: float) -> void:
	if main == null or main.mode == "pause":
		return
	clock += dt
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
		if b.p.y < 0.05 and b.g > 0.0 and b.v.y < 0.0:
			if b.k == "blood":
				if marks.size() > 70:
					marks.pop_front()
				marks.append({"k": "splat", "p": Vector2(b.p.x, rnd(-0.16, 0.05)), "s": b.s * rnd(0.8, 1.5), "t": 0.0, "life": 7.0, "c": b.c})
				continue
			b.p.y = 0.05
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


func _dot(on: Node2D, p: Vector2, r: float, c: Color, flat := 1.0) -> void:
	on.draw_texture_rect(Living.soft_dot(), Rect2(p - Vector2(r, r * flat), Vector2(r * 2.0, r * 2.0 * flat)), false, c)


func _spr(tex: Texture2D, p: Vector2, rot: float, s: Vector2, c := Color.WHITE) -> void:
	draw_set_transform(p, rot, s)
	draw_texture(tex, -tex.get_size() * 0.5, c)
	draw_set_transform(Vector2.ZERO)


func _draw_ground() -> void:
	for m in marks:
		var p := at(m.p.x, m.p.y)
		var a: float = clampf((m.life - m.t) / 1.5, 0.0, 1.0)
		if m.k == "scorch":
			ground.draw_texture_rect(Living.puff(), Rect2(p - Vector2(m.s * U, m.s * U * 0.22), Vector2(m.s * U * 2.0, m.s * U * 0.44)), false, Color(0.02, 0.01, 0.03, 0.75 * a))
		else:
			var grow: float = minf(1.0, m.t * 9.0)
			ground.draw_set_transform(p, 0.0, Vector2(1.0, 0.34))
			Living.spot(ground, Vector2.ZERO, 9.0 * m.s * grow, Color(m.c, 0.85 * a))
			Living.spot(ground, Vector2(9.0 * m.s, 5.0), 4.0 * m.s * grow, Color(m.c, 0.85 * a))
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
	for n in main.nades:
		_spr(HeroCast.picture(PROPS + "grenade.png"), at(n.x, n.y + 0.08), n.t * 13.0, Vector2.ONE * 0.62)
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
			"smoke":
				draw_texture_rect(Living.puff(), Rect2(p - Vector2.ONE * b.s * U * (0.6 + u), Vector2.ONE * b.s * U * (1.2 + 2.0 * u)), false, Color(b.c, b.c.a * (1.0 - u)))
			"sprite", "reward":
				var fade := Color(1, 1, 1, clampf((b.life - b.t) * 3.0, 0.0, 1.0) if b.k == "sprite" else 1.0)
				var sx: float = cos(clock * 9.0 + b.r) if b.k == "reward" and b.coin else 1.0
				_spr(b.tex, p, b.r if b.k == "sprite" else 0.0, Vector2(sx * b.s * b.get("flip", 1.0), b.s), fade)
			"rock":
				draw_set_transform(p, b.r, Vector2.ONE * b.s)
				var a := clampf((b.life - b.t) * 3.0, 0.0, 1.0)
				draw_colored_polygon(PackedVector2Array([Vector2(-10, 5), Vector2(-7, -7), Vector2(4, -9), Vector2(10, 1), Vector2(5, 8)]), Color(0.08, 0.05, 0.1, a))
				draw_colored_polygon(PackedVector2Array([Vector2(-7, 3), Vector2(-5, -5), Vector2(3, -6), Vector2(7, 0), Vector2(3, 5)]), Color(0.5, 0.45, 0.55, a))
				draw_set_transform(Vector2.ZERO)


func _draw_light() -> void:
	if main == null:
		return
	for l in main.loot:
		var c := Color(1.0, 0.35, 0.4) if l.kind == "medkit" else Color(1.0, 0.8, 0.3)
		_dot(light, at(l.x, 0.4), 70.0 + 10.0 * sin(clock * 4.0), Color(c, 0.35))
		var glow := Color(c, 0.16 + 0.06 * sin(clock * 4.0))
		light.draw_polygon(PackedVector2Array([at(l.x - 0.3, 0.1), at(l.x + 0.3, 0.1), at(l.x + 0.16, 2.4), at(l.x - 0.16, 2.4)]), PackedColorArray([glow, glow, Color(c, 0.0), Color(c, 0.0)]))
	for n in main.nades:
		if fmod(n.t, 0.2) < 0.1:
			_dot(light, at(n.x, n.y + 0.3), 26.0, Color(1.0, 0.2, 0.1, 0.9))
	for b in main.bullets:
		var p := at(b.x, b.y)
		var dir := signf(b.v)
		if (b.x - b.x0) * dir < 0.05:                # still inside the barrel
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
	if main.web_t > 0.0:
		_web(at(main.hero_x, 1.1), 95.0, minf(1.0, main.web_t * 3.0), 0.0)
	for s in main.spits:
		var p := at(s.x, 1.5 + 0.06 * sin(clock * 12.0))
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
			"flash":
				var d: float = b.v.x
				_dot(light, p, 62.0 * b.s, Color(b.c, 0.8 * (1.0 - u)))
				for r in [[0.0, 95.0, 13.0], [0.5, 50.0, 10.0], [-0.5, 50.0, 10.0], [1.15, 30.0, 8.0], [-1.15, 30.0, 8.0]]:
					var ax: Vector2 = Vector2.from_angle(r[0]) * Vector2(d, 1.0)
					var side: Vector2 = ax.orthogonal() * r[2] * b.s
					light.draw_colored_polygon(PackedVector2Array([p + side, p + ax * r[1] * b.s, p - side]), Color(b.c, 1.0 - u * 0.6))
				_dot(light, p, 24.0 * b.s, Color(1, 1, 1, 1.0 - u * 0.5))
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
