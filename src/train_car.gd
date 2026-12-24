## The inside of a moving train, a part of a place in 3D (src/world_3d.gd): carriage after carriage with open
## gangways between them, seats along the wall behind everybody and backs of seats between the player and the fight.
## This node draws what stands in front of the figures; the rest is built into the place.
## Described by `cars` in assets/data/world.json.
extends Node2D

var place: Node2D              # the src/world_3d.gd it belongs to
var d: Dictionary
var exit_x := INF              # where the last door leads out, world units; INF: nobody gets out here
var open := 0.0                # 0..1: how far that door has opened
var walker := 0.0              # where the hero is
var _leaves: Array = []        # [mesh, left edge of the opening or right one, side]
var _pic := {}


## How many gangways lie left of x.
static func passed(cars: Dictionary, x: float) -> int:
	return maxi(0, floori((x - float(cars.first)) / _step(cars)) + 1)


## The middle of the gangway nearest to x.
static func gap_near(cars: Dictionary, x: float) -> float:
	return float(cars.first) + roundf((x - float(cars.first)) / _step(cars)) * _step(cars)


## The middle of the carriage nearest to x.
static func middle_near(cars: Dictionary, x: float) -> float:
	return gap_near(cars, x - _step(cars) * 0.5) + _step(cars) * 0.5


static func _step(cars: Dictionary) -> float:
	return float(cars.len) + float(cars.gap)


## Builds the carriages into the place `w`.
func build(w: Node2D) -> void:
	place = w
	d = w.spec_.cars
	var step := _step(d)
	var at := float(d.first) - ceilf((float(d.first) - w.LEFT) / step) * step
	var n := 0
	while at < w.right:
		_car(at + float(d.gap) * 0.5, n)
		_gangway(at)
		at += step
		n += 1
	if exit_x < INF:
		_exit()


func _car(x0: float, n: int) -> void:
	var long := float(d.len)
	var mid := x0 + long * 0.5
	var h := float(d.h)
	var z := float(d.z)
	var more := {"half": long * 0.5}
	place._put(place._card(long, h), d.wall, Vector3(mid, 0.0, z), -70, true, false, more)
	place._put(_flat(long, 0.0, 6.0, z, float(d.tile)), d.floor, Vector3(mid, 0.0, 0.0), -40, true, false, more.merged({"kind": 1.0}))
	place._put(_flat(long, h, 6.0, z, float(d.tile)), d.floor, Vector3(mid, 0.0, 0.0), 0, false, false, more.merged({"kind": 1.0, "dark": 0.3, "bump": 0.4}))
	for l in d.lamps:
		place._lamp_at(l, Vector3(x0 + float(l.at[0]) * long, (1.0 - float(l.at[1])) * h, z + 0.4))
	for tex in d.rows:                           # one mesh for all benches of a kind: cheap on slow phones
		var list: Array = []
		for b in d.rows[tex]:
			if posmod(n, 2) == int(b[2]) or int(b[2]) < 0:
				var bx: float = x0 + float(b[0]) * long
				if absf(bx - exit_x) > 3.4:
					_bench(list, bx - mid, float(d.bench_h), place._size(tex).aspect(), int(b[1]) == 2)
		if not list.is_empty():
			place._put(place._faces(list), tex, Vector3(mid, 0.0, z), 1, true, false, more.merged({"dark": 1.35, "bump": 0.3}))
	for u in d.poles:
		var px: float = x0 + float(u) * long
		if absf(px - exit_x) > 2.0:
			place._put(place._card(0.13, h), "carriage_pole", Vector3(px, 0.0, z + 1.35), 3, true, true, {"half": 0.1, "dark": 1.2})
	var sets: Array = d.back
	for pr in sets[posmod(n, sets.size())]:
		var px: float = x0 + float(pr[1]) * long
		var tex: String = pr[0]
		var tall := float(pr[2])
		var wide: float = tall * place._size(tex).aspect()
		if absf(px - exit_x) < wide * 0.5 + 2.4:
			continue
		var pz := z + 1.25
		place._put(place._card(wide, tall), tex, Vector3(px, 0.0, pz), 2, true, true, {"half": wide * 0.5})
		place._ground(px, pz, wide * 1.1)


## Adds the faces of a bench that stands against the wall: the painted seat, pulled out into the room slice by slice,
## so that the backs, the cushions and the arms have real thickness. Slices inside are dark: their normals look down.
func _bench(list: Array, x: float, h: float, aspect: float, short: bool) -> void:
	var w := h * aspect
	var cuts := [[0.0, 0.345], [0.655, 1.0]] if short else [[0.0, 1.0]]
	var full := w * (0.69 if short else 1.0)
	for part in [[0.0, 0.47, 0.06, 0.3, 5], [0.45, 1.0, 0.3, 1.05, 9]]:      # the backs, then what one sits on: from v to v, from z to z
		for i in range(int(part[4])):
			var k := float(i) / (int(part[4]) - 1)
			var z := lerpf(part[2], part[3], k)
			var sink: float = 0.0 if part[0] == 0.0 else (k - 1.0) * -0.1      # the cushions slope a little towards the room
			var at := x - full * 0.5
			for c in cuts:
				var cw: float = (float(c[1]) - float(c[0])) * w
				var top: float = h * (1.0 - float(part[0])) + sink
				var low: float = h * (1.0 - float(part[1])) + sink
				list.append([[Vector3(at, top, z), Vector3(at + cw, top, z), Vector3(at + cw, low, z), Vector3(at, low, z)],
					Vector3.BACK if i == int(part[4]) - 1 else Vector3(0.0, -0.8, 0.6), Rect2(c[0], part[0], float(c[1]) - float(c[0]), float(part[1]) - float(part[0]))])
				at += cw


## The bridge between two carriages: a doorway of ribbed rubber, open to the tunnel, with a railing across it.
func _gangway(x: float) -> void:
	var long := float(d.gap)
	var h := float(d.h)
	var z := float(d.z)
	var tile := float(d.tile)
	place._put(_flat(long, -0.02, 6.0, z - 1.2, tile), d.plate, Vector3(x, 0.0, 0.0), -41, true, false, {"half": long * 0.5, "kind": 1.0, "dark": 1.2})
	var aspect: float = place._size("carriage_gang").aspect()
	place._put(place._card(h * aspect, h), "carriage_gang", Vector3(x, 0.0, z + 0.12), 0, true, false, {"half": h * aspect * 0.5, "dark": 1.25})
	var ribs: Array = []                         # the folds of the bellows, going back into the dark
	for i in range(7):
		var rz := -0.18 * (7 - i)
		var in_: float = 1.5 - (0.16 if i % 2 == 0 else 0.0)
		for side in [-1.0, 1.0]:
			ribs.append([[Vector3(side * 1.75, h, rz), Vector3(side * in_, h, rz), Vector3(side * in_, 0, rz), Vector3(side * 1.75, 0, rz)],
				Vector3.BACK if i % 2 == 0 else Vector3(0, -0.8, 0.6), Rect2(0, 0, 1, 1)])
	place._put(place._faces(ribs), "carriage_rubber", Vector3(x, 0.0, z), -60, true, false, {"half": 1.8, "dark": 1.1})
	var folds: Array = []                        # and the same folds overhead, across the whole width
	for i in range(9):
		var fx := lerpf(-long * 0.5, long * 0.5, i / 8.0)
		var y := h - (0.34 if i % 2 == 0 else 0.2)
		if i < 8:
			var y1 := h - (0.2 if i % 2 == 0 else 0.34)
			var fx1 := lerpf(-long * 0.5, long * 0.5, (i + 1) / 8.0)
			folds.append([[Vector3(fx, y, z), Vector3(fx1, y1, z), Vector3(fx1, y1, 6.0), Vector3(fx, y, 6.0)], Vector3(0, -1, 0) if i % 2 == 0 else Vector3(0, 0.6, 0.6), Rect2(0, 0, 1, 3)])
	place._put(place._faces(folds), "carriage_rubber", Vector3(x, 0.0, 0.0), 0, false, false, {"half": long * 0.5, "dark": 0.8})
	for side in [-1.0, 1.0]:                     # yellow and black where one car ends
		var sx: float = x + side * long * 0.5
		place._put(_stripe(z), "carriage_stripe", Vector3(sx, 0.01, 0.0), -38, true, false, {"half": 0.2, "kind": 0.6})
	place._lamp_at({"c": "#ff4030", "r": 3.0, "p": 0.7, "kind": "pulse", "size": 0.7}, Vector3(x - 0.38, h * 0.82, z + 0.4))
	place._lamp_at({"c": "#ffb060", "r": 5.0, "p": 0.4, "kind": "hum", "size": 0.1}, Vector3(x, h * 0.6, z + 1.2))


## A strip of the warning tape across the floor: its picture runs along the depth of the car.
func _stripe(z: float) -> ArrayMesh:
	var m := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var n := (6.0 - z) / 2.6
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.16, 0, z), Vector3(0.16, 0, z), Vector3(0.16, 0, 6.0), Vector3(-0.16, 0, 6.0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(n, 1), Vector2(n, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _flat(long: float, y: float, near: float, far: float, tile: float) -> ArrayMesh:
	var a := -long * 0.5
	return place._faces([[[Vector3(a, y, far), Vector3(-a, y, far), Vector3(-a, y, near), Vector3(a, y, near)],
		Vector3.DOWN if y > 1.0 else Vector3.UP, Rect2(0, far / tile, long / tile, (near - far) / tile)]])


## The door to the station, shut until `open` grows.
func _exit() -> void:
	var h := float(d.exit_h)
	var wide: float = h * place._size("carriage_exit").aspect()
	var z := float(d.z) + 0.05
	place._put(place._card(wide, h), "carriage_exit", Vector3(exit_x, 0.0, z), 0, true, false, {"half": wide * 0.5, "bump": 0.0, "dark": 0.9})
	var hole := wide * 0.34                      # half the width of the opening
	for side in [-1.0, 1.0]:
		var m: MeshInstance3D = place._put(place._card(hole, h * 0.75), "carriage_leaf", Vector3(exit_x + side * hole * 0.5, h * 0.09, z + 0.02), 1, true, false, {"half": hole, "flip": side < 0.0})
		_leaves.append([m, exit_x + side * hole, side, hole])
	place._lamp_at({"c": "#ffc46a", "r": 5.0, "p": 0.45, "kind": "hum", "size": 1.0}, Vector3(exit_x, h * 0.72, z + 0.5))
	place._lamp_at({"c": "#50ff60", "r": 2.4, "p": 0.4, "kind": "pulse", "size": 0.6}, Vector3(exit_x, h * 0.9, z + 0.3))


func _tex(name: String) -> Texture2D:
	if not _pic.has(name):
		_pic[name] = load("res://assets/world/%s.webp" % name)
	return _pic[name]


func _process(_dt: float) -> void:
	if place == null:
		return
	visible = place.is_visible_in_tree()
	for l in _leaves:                            # it slides into the wall: narrower and narrower at its outer edge
		var rest := maxf(0.02, 1.0 - open)
		l[0].scale.x = signf(l[0].scale.x) * rest
		l[0].position.x = l[1] - l[2] * l[3] * rest * 0.5
	queue_redraw()


func _draw() -> void:
	if place == null or d.is_empty():
		return
	var cx: float = place.eye.position.x
	var step := _step(d)
	var long := float(d.len)
	var lit := Color(String(d.shade))
	if place.burst.v > 0.05:                     # a shot lights the backs, too
		lit = lit.lerp(place.burst.c, minf(0.4, 0.16 * float(place.burst.v)))
	var first := floori((cx - 16.0 - float(d.first)) / step)
	var hung := _tex("carriage_strap")
	for n in range(first, first + 4):
		var x0 := float(d.first) + n * step + float(d.gap) * 0.5
		for i in range(int(d.straps)):               # leather straps swing with the train
			var x := x0 + long * (i + 0.5) / int(d.straps)
			if absf(x - cx) > 9.0:
				continue
			var z := 1.5
			var big := place._scale_at(z) as float
			var h := 1.15 * big
			var w := h * hung.get_width() / hung.get_height()
			draw_set_transform(place.at(Vector3(x, float(d.h), z)), 0.07 * sin(place.clock * 2.3 + x) * (0.3 + float(place.go)) + 0.05 * sin(place.clock * 5.1 + x * 2.0))
			draw_texture_rect(hung, Rect2(-w * 0.5, 0, w, h), false, lit.lightened(0.12))
		draw_set_transform(Vector2.ZERO)
		for b in d.front:
			_front(x0 + float(b[0]) * long, d.fronts[posmod(n + int(b[1]), d.fronts.size())], lit)


## A bench between the player and the fight, seen from behind: red leather in the depth, the steel shell in front of it.
func _front(x: float, tex: String, lit: Color) -> void:
	var steel := _tex(tex)
	var red := _tex("carriage_b0")
	var h := float(d.front_h)
	var w := h * steel.get_width() / steel.get_height()
	var near := float(d.seat_z)
	var a: Vector2 = place.at(Vector3(x - w, 0.0, near))
	var b: Vector2 = place.at(Vector3(x + w, 0.0, near))
	if b.x < 0.0 or a.x > place.sheet.size.x:
		return
	var src := red.get_size()
	for i in range(8):                               # the padding: a thick rim of leather around the shell
		var k := i / 7.0
		var z := lerpf(near - 0.5, near - 0.06, k)
		var p: Vector2 = place.at(Vector3(x - w * 0.485, h * 1.02, z))
		var q: Vector2 = place.at(Vector3(x + w * 0.485, h * 0.34, z))
		var tone := lerpf(0.42, 0.8, k) if i < 7 else 1.25
		draw_texture_rect_region(red, Rect2(p, q - p), Rect2(src.x * 0.07, 0.0, src.x * 0.86, src.y * 0.455), Color(lit.r * tone, lit.g * tone, lit.b * tone))
	var foot: Vector2 = place.at(Vector3(x, 0.0, near))
	var big := place._scale_at(near) as float
	draw_texture_rect(steel, Rect2(foot - Vector2(w * 0.5, h * 0.97) * big, Vector2(w, h) * big), false, lit)
