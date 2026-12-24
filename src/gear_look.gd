## Draws the big abilities of src/gear.gd on the canvases of src/fx_layer.gd: bombs, rockets, the turret, the drone,
## the dome and the stopped time. The robot is a figure of its own (src/enemy_cast.gd, kind "mech").
extends RefCounted

const HeroCast := preload("res://src/hero_cast.gd")
const Living := preload("res://src/living_picture.gd")
const DIR := "res://assets/sprites/gear/"
const THROWN := "res://assets/sprites/thrown/"
const BLUE := Color(0.35, 0.85, 1.0)

var main: Node3D


func _at(x: float, y: float) -> Vector2:
	return Vector2(x * 100.0, -y * 100.0)


## A picture `h` units tall with its middle at p, mirrored by `face`.
func _put(c: CanvasItem, path: String, p: Vector2, h: float, face := 1.0, turn := 0.0, squash := Vector2.ONE, col := Color.WHITE) -> void:
	var t := HeroCast.picture(path)
	var k := h * 100.0 / t.get_height()
	c.draw_set_transform(p, turn, Vector2(face * k, k) * squash)
	c.draw_texture(t, -t.get_size() * 0.5, col)
	c.draw_set_transform(Vector2.ZERO)


func _shade(c: CanvasItem, x: float, w: float, a: float) -> void:
	c.draw_texture_rect(Living.puff(), Rect2(_at(x, 0.0) - Vector2(w * 50.0, 14), Vector2(w * 100.0, 32)), false, Color(0, 0, 0, a))


func _ring(c: CanvasItem, x: float, r: float, col: Color, u: float) -> void:
	c.draw_set_transform(_at(x, 0.02), 0.0, Vector2(1.0, 0.2))
	Living.spot(c, Vector2.ZERO, r * 100.0, Color(col, 0.12 + 0.2 * u))
	c.draw_arc(Vector2.ZERO, r * 100.0 * (1.7 - 0.7 * u), 0.0, TAU, 44, Color(col, 0.9), 6.0)
	c.draw_set_transform(Vector2.ZERO)


## Marks on the floor: where things will come down, and the shadows.
func ground(c: CanvasItem, _clock: float) -> void:
	var g: Node = main.gear
	for b in g.bombs:
		if b.t < 0.7:
			_ring(c, b.x, 0.9, Color(1.0, 0.35, 0.2), 1.0 - b.t / 0.7)
	for r in g.rockets:
		_ring(c, r.to, 0.8, BLUE, clampf(r.t / r.full, 0.0, 1.0))
	for q in g.things:
		if q.fall > 0.0:
			_ring(c, q.x, 1.3, BLUE, 1.0 - q.fall / g.DROP)
		else:
			_shade(c, q.x, 1.9 if q.kind == "turret" else 1.1, 0.6 if q.kind == "turret" else 0.3)
	for m in [g.mech] + main.coop.crew().map(func(q: Dictionary) -> Dictionary: return q.get("mech_body", {})):
		if m.get("phase", "") == "fall":
			_ring(c, m.get("px", main.hero_x), 2.4, BLUE, 1.0 - clampf(m.pt / g.DROP, 0.0, 1.0))


## The solid things over the characters.
func over(c: CanvasItem, clock: float) -> void:
	var g: Node = main.gear
	for b in g.bombs:
		if b.t < 0.55:
			_put(c, DIR + "bomb.png", _at(b.x - b.t * 1.5, 0.3 + b.t * 16.0), 1.15, 1.0, -0.09)
	for r in g.rockets:
		var u: float = r.t / r.full
		var v := Vector2((r.to - r.x0) * 6.0 * u * (1.0 - u), 3.6 - cos(u * PI) * 2.6 * PI)     # its way right now
		_put(c, DIR + "bomb.png", _at(r.x, r.y), 0.62, 1.0, v.angle() - PI * 0.5)
	for q in g.things:
		var fade := 1.0 if q.t > 2.5 or fmod(q.t, 0.3) > 0.12 else 0.45
		if q.kind == "turret" and q.fall > 0.0:
			_put(c, DIR + "crate.png", _at(q.x, q.y + 0.65), 1.3)
		elif q.kind == "turret":
			var up := minf(1.0, (q.full - q.t) * 5.0)                # it unfolds
			var pop := 1.0 + 0.25 * sin(up * PI)
			_put(c, DIR + "turret.png", _at(q.x - q.face * q.kick * 0.07, 0.86 * up), 1.75, q.face, 0.0, Vector2(1.0 / pop, up * pop), Color(1, 1, 1, fade))
		else:
			_put(c, DIR + "drone.png", _at(q.x - q.face * q.kick * 0.05, q.y), 0.78, q.face, 0.06 * sin(clock * 2.6), Vector2.ONE, Color(1, 1, 1, fade))
			for i in [-1.0, 1.0]:                                     # the blades
				var p := _at(q.x + i * 0.44, q.y + 0.27)
				c.draw_line(p + Vector2(-24, 0) * cos(clock * 50.0 + i), p + Vector2(24, 0) * cos(clock * 50.0 + i), Color(0.8, 1.0, 1.0, 0.7), 3.0)
	if g.plane >= 0.0:                                                # the shadow of the bomber runs over the street
		var x: float = g.plane_x + (g.plane - 0.9) * 13.0
		c.draw_colored_polygon(PackedVector2Array([_at(x + 2.4, 6.0), _at(x + 0.6, 6.25), _at(x - 1.6, 7.3), _at(x - 0.9, 6.2), _at(x - 2.4, 6.35), _at(x - 2.2, 6.0), _at(x - 2.4, 5.65), _at(x - 0.9, 5.8), _at(x - 1.6, 4.7), _at(x + 0.6, 5.75)]), Color(0.03, 0.03, 0.07, 0.75))


## Everything that shines.
func light(c: CanvasItem, clock: float) -> void:
	var g: Node = main.gear
	var dot := func(p: Vector2, r: float, col: Color) -> void:
		c.draw_texture_rect(Living.soft_dot(), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)
	for r in g.rockets:
		dot.call(_at(r.x, r.y), 60.0, Color(1.0, 0.6, 0.2, 0.7))
	for q in g.things:
		dot.call(_at(q.x, 1.72 if q.kind == "turret" else float(q.y)), 34.0 + 8.0 * sin(clock * 6.0), Color(BLUE, 0.6))
	for m in [g.mech] + main.coop.crew().map(func(q: Dictionary) -> Dictionary: return q.get("mech_body", {})):
		if m.get("phase", "") == "fall":                              # the jets that slow it down
			for i in [-0.8, 0.9]:
				dot.call(_at(m.get("px", main.hero_x) + i, maxf(0.0, m.pt) / g.DROP * 13.0), 130.0, Color(0.4, 0.8, 1.0, 0.9))
	if not g.dome.is_empty():
		_dome(c, g.dome, clock)
	if g.frozen > 0.0:
		var a := minf(1.0, g.frozen * 1.5)
		for e in main.enemies:
			if e.hp > 0.0 and g.held(e):
				var tall: float = main.elements.tall(e)
				dot.call(_at(e.x, tall * 0.5), 110.0 * maxf(1.0, tall * 0.4), Color(0.55, 0.3, 1.0, 0.5 * a))
				c.draw_arc(_at(e.x, tall + 0.35), 15.0, 0.0, TAU, 20, Color(0.8, 0.7, 1.0, 0.9 * a), 3.0)
				c.draw_line(_at(e.x, tall + 0.35), _at(e.x, tall + 0.35) + Vector2(0, -10), Color(0.9, 0.85, 1.0, 0.9 * a), 3.0)


## A shield of blue cells over the one who stands in it.
func _dome(c: CanvasItem, d: Dictionary, clock: float) -> void:
	var grow := minf(1.0, (d.full - d.t) * 4.0) * minf(1.0, d.t * 3.0)
	var r := float(main.gear.d.list.dome.radius) * 100.0 * (0.6 + 0.4 * grow)
	var o := _at(d.x, 0.0)
	var a := grow * (0.75 + 0.25 * sin(clock * 5.0)) + 0.5 * float(d.hit)
	var rim := PackedVector2Array()
	for i in range(33):
		rim.append(o + Vector2.from_angle(-PI * i / 32.0) * r)
	c.draw_colored_polygon(rim, Color(0.1, 0.45, 0.6, 0.2 * a))
	c.draw_polyline(rim, Color(BLUE, 0.35 * a), 15.0)
	c.draw_polyline(rim, Color(0.75, 1.0, 1.0, minf(1.0, a)), 4.0)
	var s := 44.0
	for row in range(int(r / (s * 0.87)) + 1):
		for col in range(-5, 6):
			var p := o + Vector2(col * s * 1.0 + (s * 0.5 if row % 2 == 1 else 0.0), -row * s * 0.87 - 8.0)
			var far := (p - o).length() / r
			if far > 0.95:
				continue
			var cell := PackedVector2Array()
			for k in range(7):
				cell.append(p + Vector2.from_angle(PI / 6.0 + k * PI / 3.0) * s * 0.55)
			c.draw_polyline(cell, Color(BLUE, a * (0.06 + 0.4 * far * far + 0.25 * maxf(0.0, sin(clock * 3.0 + col * 1.3 + row * 0.9)) * far)), 2.0)


## A thing an enemy threw, or false when this look has no picture. The table: assets/data/tuning.json, throws.
func spit(c: CanvasItem, s: Dictionary, p: Vector2, clock: float) -> bool:
	var w: Dictionary = main.tuning.throws.get(s.look, {})
	if not w.has("pic"):
		return false
	var spin: float = clock * float(w.get("spin", 0.0)) * signf(s.v)
	_put(c, THROWN + String(w.pic) + ".png", p, float(w.size), signf(s.v), spin + 0.1 * sin(clock * 9.0))
	return true
