## The things of DEAD ROYALE on the lane, painted (assets/sprites/royale, tools/import_royale.py), or drawn in code
## where a picture is missing:
## ways out, cover, places to hide, loot, nests, the lorry, the crate, the infection. State: src/royale.gd.
extends RefCounted

const Living := preload("res://src/living_picture.gd")
const HeroCast := preload("res://src/hero_cast.gd")
const Words := preload("res://src/words.gd")
const INK := Color(0.05, 0.03, 0.08)
const PROPS := "res://assets/sprites/props/"
const ZONE := [Color(0.35, 0.95, 0.55), Color(1.0, 0.82, 0.25), Color(0.85, 0.35, 1.0), Color(1.0, 0.2, 0.3)]
const U := 100.0
## Per place: the stuff its cover is made of.
const COVER := {"cemetery": "stone", "city": "bin", "gas": "tyres", "base": "bags", "lab": "crate", "factory": "block",
	"fair": "cart", "mall": "vend", "port": "cargo", "hospital": "bed", "metro": "ticket", "sewer": "pipe"}

## The light of each place: the same bush or door is blue in the graveyard and red in the city.
const LIGHT := {"cemetery": Color(0.80, 0.88, 1.08), "city": Color(1.08, 0.84, 0.84), "gas": Color(0.98, 0.90, 0.92), "base": Color(0.80, 0.92, 1.12), "lab": Color(0.86, 0.98, 0.96),
	"factory": Color(1.10, 0.90, 0.80), "fair": Color(1.02, 0.88, 1.0), "mall": Color(1.02, 0.94, 0.88), "port": Color(0.86, 0.98, 0.98), "hospital": Color(0.84, 0.98, 1.10),
	"metro": Color(1.02, 0.96, 0.82), "sewer": Color(0.84, 1.02, 0.88)}
## The move that gets one past a thing in the way, and its colour: the same over the thing and on the button.
const MOVES := {"low": "jump", "high": "slide"}
const MOVE_COLOR := {"jump": Color(1.0, 0.76, 0.18), "slide": Color(0.2, 0.92, 1.0)}
const LOOT := Color(1.5, 1.45, 1.4)      # a chest is to be seen from afar
const FOOT := 0.76            # how much of the light is left at the ground

## How high the painted things stand, world units (a picture with a second number hangs or lies that far above the ground).
const HIGH := {"stone": [1.95], "bin": [1.85], "tyres": [1.85], "bags": [1.85], "crate": [1.85], "block": [1.85], "cart": [2.0], "vend": [1.9],
	"cargo": [1.85], "bed": [1.9], "ticket": [1.9], "pipe": [1.8], "gate": [3.7], "tunnel": [3.5], "bridge": [3.6], "metro": [3.3], "door": [3.5],
	"shut": [2.9], "burst": [2.9], "bush": [2.5], "tarp": [2.6], "nest": [1.9], "radio": [2.6], "truck": [3.3], "parachute": [3.4], "supply": [1.25], "chest": [1.05], "chest_open": [1.45], "vault": [1.1], "vault_open": [1.5], "legend": [1.3], "legend_open": [1.7],
	"hole": [0.62, -0.3], "growth": [1.5, 2.2],
	"scaffold": [3.5], "roof": [3.5], "gallery": [3.5], "balcony": [3.5], "span": [3.4], "car": [1.62], "van": [2.55], "boxes": [1.5], "ladder": [3.9], "lift": [3.3], "hatch": [1.25, -0.34], "hatch_iron": [1.25, -0.34], "hatch_snow": [1.25, -0.34], "low": [1.2], "high": [2.45], "cellar": [4.42, -0.36], "basement": [4.42, -0.36]}

var _shield := 0.0            # the light round whoever has just come
var _c: CanvasItem
var _light := Color.WHITE      # of the place being drawn


## Paints a thing if its picture is there. up: how far above its place; tone: its light.
func _pic(id: String, x: float, up := 0.0, tone := Color.WHITE, turn := 0.0, tall := 1.0) -> bool:
	var t := HeroCast.picture("res://assets/sprites/royale/%s.webp" % id)
	if t == null:
		return false
	var h: Array = HIGH[id]
	var k := float(h[0]) * U / t.get_height()
	var size := t.get_size() * k * Vector2(1.0 / sqrt(tall), tall)
	_c.draw_set_transform(at(x, up + (float(h[1]) if h.size() > 1 else 0.0)), turn)
	var top := tone * _light
	var foot := Color(top.r * FOOT, top.g * FOOT, top.b * FOOT, top.a)
	var q := Rect2(-size.x * 0.5, -size.y + (2.0 if h.size() < 2 else 0.0), size.x, size.y)
	var mid := q.position.y + size.y * 0.55              # lit down to here, then ever darker towards the ground
	_c.draw_polygon(PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), Vector2(q.end.x, mid), Vector2(q.position.x, mid)]), PackedColorArray([top]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.55), Vector2(0, 0.55)]), t)
	_c.draw_polygon(PackedVector2Array([Vector2(q.position.x, mid), Vector2(q.end.x, mid), q.end, Vector2(q.position.x, q.end.y)]), PackedColorArray([top, top, foot, foot]), PackedVector2Array([Vector2(0, 0.55), Vector2(1, 0.55), Vector2(1, 1), Vector2(0, 1)]), t)
	_c.draw_set_transform(Vector2.ZERO)
	return true


static func zone_color(n: int) -> Color:
	return ZONE[clampi(n, 0, 3)]


static func at(x: float, y: float) -> Vector2:
	return Vector2(x * U, -y * U)


## A filled shape in world units around x with a thick dark line, as everything painted in the game has.
func _slab(x: float, pts: Array, col: Color, line := 7.0) -> void:
	var p := PackedVector2Array()
	for q in pts:
		p.append(at(x + q[0], q[1]))
	_c.draw_colored_polygon(p, col)
	p.append(p[0])
	_c.draw_polyline(p, INK, line, true)


func _box(x: float, l: float, b: float, w: float, h: float, col: Color, line := 7.0) -> void:
	_slab(x, [[l, b], [l + w, b], [l + w, b + h], [l, b + h]], col, line)
	_c.draw_rect(Rect2(at(x + l + 0.05, b + h - 0.05), Vector2(w - 0.1, minf(0.1, h * 0.2)) * U), Color(1, 1, 1, 0.16))
	_c.draw_rect(Rect2(at(x + l + w * 0.72, b + h - 0.04), Vector2(w * 0.28 - 0.04, h - 0.08) * U), Color(0, 0, 0, 0.18))


func _shade(x: float, w: float, y := 0.0) -> void:
	_c.draw_texture_rect(Living.puff(), Rect2(at(x, y) + Vector2(-w * U * 0.6, -16), Vector2(w * U * 1.2, 34)), false, Color(0, 0, 0, 0.6))


## Behind the fighters.
func behind(c: CanvasItem, r: Node, clock: float) -> void:
	_c = c
	_light = LIGHT.get(r.place, Color.WHITE)
	if r.place == "":
		return
	var p: Dictionary = r.d.places[r.place]
	for x in p.holes:
		if _pic("hole", x):
			continue
		_c.draw_set_transform(at(x, -0.02), 0.0, Vector2(1.0, 0.24))
		_c.draw_circle(Vector2.ZERO, 74.0, INK)
		_c.draw_circle(Vector2.ZERO, 62.0, Color(0.02, 0.0, 0.03))
		_c.draw_arc(Vector2.ZERO, 68.0, 0.0, TAU, 40, Color(0.36, 0.34, 0.4), 9.0)
		_c.draw_set_transform(Vector2.ZERO)
	for x in p.doors:
		_door(x, r, clock)
	for f in p.get("floors", []):
		_floor(f, r)
	for e in p.exits:
		_exit(e, r, clock)
	for x in r.nests:
		_nest(x, clock)
	if float(p.radio) > 0.0:
		_radio(float(p.radio), r.radio, clock)
	if not r.truck.is_empty():
		_truck(r.truck, clock)
	if r.under > 0.0:
		_below(p, r)
	for m in r.marks:
		if m[0] == "open" and level(m[4], r):
			_opened(m[3], m[1], m[2], clock, m[4])
	for t in r.things:
		if level(r.ty(t), r):
			_thing(t, r, clock)


## From the street nobody looks into a cellar, and from a cellar nobody sees the street.
func level(y: float, r: Node) -> bool:
	return (y < -0.6) == (r.under > 0.5)


## What to do about a thing in the way, over it from afar: the picture and the colour of the button, and an arrow the way he
## will go. Near it the word too.
func _sign(x: float, top: float, move: String, r: Node, clock: float, arrow := true) -> void:
	var gap: float = absf(x - r.main.hero_x)
	var near := clampf((6.5 - gap) / 1.5, 0.0, 1.0)
	var col: Color = MOVE_COLOR[move]
	var beat := 0.5 + 0.5 * sin(clock * 5.0)
	var side := signf(x - r.main.hero_x) if gap > 0.3 else float(r.main.hero_face)
	if arrow and near > 0.0 and absf(r.y) < 1.0:                       # over it, or along the ground under it
		var path := PackedVector2Array()
		for i in range(17):
			var t := i / 16.0
			path.append(at(x + side * lerpf(-1.5, 1.5, t), 0.35 + 1.5 * 4.0 * t * (1.0 - t)) if move == "jump" else at(x + side * lerpf(-2.7, 2.7, t), 0.3))
		var run := fposmod(clock * 1.1, 1.0)
		for i in range(1, 17):
			var lit := 0.35 + 0.65 * maxf(0.0, 1.0 - absf(i / 16.0 - run) * 4.0)
			_c.draw_line(path[i - 1], path[i], Color(INK, near), 17.0, true)
			_c.draw_line(path[i - 1], path[i], Color(col, near * lit), 9.0, true)
		var way := (path[16] - path[15]).normalized()
		var tip := PackedVector2Array([path[16] + way * 30.0, path[16] + way.orthogonal() * 23.0, path[16] - way.orthogonal() * 23.0])
		_c.draw_colored_polygon(tip, Color(col, near))
		tip.append(tip[0])
		_c.draw_polyline(tip, Color(INK, near), 5.0, true)
	if gap < 1.3 and (r.y > 0.2 or r._dash_t > 0.0) or r.y > 2.0:      # he is at it: the sign is out of his face
		return
	var c := at(x, top + 0.42) + Vector2(0, -5.0 * beat)
	var size := 36.0 + 6.0 * near
	_c.draw_circle(c, size + 7.0, INK)
	_c.draw_circle(c, size + 3.0, col)
	_c.draw_circle(c, size - 3.0, Color(0.08, 0.05, 0.16))
	_c.draw_texture_rect(HeroCast.picture("res://assets/sprites/icons/%s.png" % move), Rect2(c - Vector2.ONE * size * 0.86, Vector2.ONE * size * 1.72), false)
	if near > 0.0:
		var f: Font = r.main.ui.font
		var word: String = Words.t("ПРЫЖОК") if move == "jump" else Words.t("ПОДКАТ")
		var p := c + Vector2(-150, -size - 18.0)
		_c.draw_string_outline(f, p, word, HORIZONTAL_ALIGNMENT_CENTER, 300, 30, 10, Color(INK, near))
		_c.draw_string(f, p, word, HORIZONTAL_ALIGNMENT_CENTER, 300, 30, Color(col, near))


const HATCH := {"factory": "hatch_iron", "lab": "hatch_iron", "metro": "hatch_iron", "hospital": "hatch_iron", "port": "hatch_iron", "base": "hatch_snow", "fair": "hatch_snow"}


## A deck with its ladder or lift, a car, the hatch of a cellar.
func _floor(f: Dictionary, r: Node) -> void:
	var x := float(f.x)
	if float(f.y) < 0.0:
		_c.draw_texture_rect(Living.puff(), Rect2(at(float(f.way), -0.05) - Vector2(1.75, 0.42) * U, Vector2(3.5, 0.84) * U), false, Color(0.02, 0.01, 0.04, 0.75))      # it lies in the ground
		_pic(HATCH.get(r.place, "hatch"), float(f.way), 0.0, Color(1.2, 1.18, 1.18))
		_way(float(f.way), 1.35, 1.0, r)
		return
	_shade(x, float(f.w))
	_pic(f.k, x)
	match f.get("by", ""):
		"ladder":
			_pic("ladder", float(f.way), 0.0, Color(1.7, 1.6, 1.5))
			_way(float(f.way), 4.4, -1.0, r)
		"lift":
			var up := float(r.lifts.get(f.way, 0.0))
			for q in [-0.62, 0.62]:                # its ropes
				_c.draw_line(at(float(f.way) + q, 13.0), at(float(f.way) + q, up + 3.2), INK, 8.0)
				_c.draw_line(at(float(f.way) + q, 13.0), at(float(f.way) + q, up + 3.2), Color(0.34, 0.32, 0.36), 4.0)
			_pic("lift", float(f.way), up, Color(1.25, 1.25, 1.25))


## A small arrow that says: here is a way up or down. It is seen from close by only.
func _way(x: float, y: float, down: float, r: Node) -> void:
	var a := clampf(1.6 - absf(x - r.main.hero_x) * 0.2, 0.0, 0.9)
	if a <= 0.0 or absf(r.y) > 0.3:
		return
	var p := at(x, y) + Vector2(0, 7.0 * sin(r.clock * 4.0))
	var tip := PackedVector2Array([p + Vector2(-17, -10 * down), p + Vector2(17, -10 * down), p + Vector2(0, 14 * down)])
	_c.draw_colored_polygon(tip, Color(1.0, 0.82, 0.3, a))
	tip.append(tip[0])
	_c.draw_polyline(tip, Color(INK, a), 4.0, true)


## The cellar I am in: the street over it goes dark, the room stands out of the earth.
func _below(p: Dictionary, r: Node) -> void:
	var cam: float = r.main.cam.position.x
	var k := minf(1.0, r.under * 1.2)
	_c.draw_rect(Rect2(at(cam - 16.0, 14.0), Vector2(32, 14) * U), Color(0.03, 0.025, 0.05, 0.74 * k))      # the empty street, far off
	_c.draw_rect(Rect2(at(cam - 16.0, 0.0), Vector2(32, 10) * U), Color(0.045, 0.035, 0.045, k))            # earth
	for i in range(34):                            # with stones in it
		var x := floorf(cam) - 17.0 + i
		var h := fposmod(sin(x * 12.9898) * 43758.5, 1.0)
		_c.draw_circle(at(x + h, -0.5 - h * 4.6), (0.07 + 0.13 * fposmod(h * 7.0, 1.0)) * U, Color(0.10, 0.08, 0.10, k))
	_c.draw_line(at(cam - 16.0, 0.0), at(cam + 16.0, 0.0), Color(0.16, 0.13, 0.17, k), 7.0)
	for f in p.get("floors", []):
		if float(f.y) < 0.0:
			_pic(f.k, float(f.x), float(f.y), Color(1.25, 1.25, 1.25, r.under))
			_pic("ladder", float(f.way), float(f.y), Color(0.9, 0.9, 0.9, r.under))


func _door(x: float, r: Node, clock: float) -> void:
	var open := 0.0
	for m in r.marks:
		if m[0] == "door" and absf(m[1] - x) < 1.5:
			open = minf(1.0, m[2])
	if _pic("burst" if open > 0.5 else "shut", x, 0.0, Color.WHITE, 0.02 * sin(open * 40.0) if open > 0.0 and open < 0.5 else 0.0):
		return
	_box(x, -0.95, 0.0, 1.9, 3.1, Color(0.2, 0.17, 0.25))
	_box(x, -0.72, 0.0, 1.44, 2.8, Color(0.02, 0.0, 0.03))
	_box(x, -0.72, 0.0, 1.44 * (1.0 - open * 0.8), 2.8, Color(0.34, 0.22, 0.2))
	for i in range(3):                             # boards across it
		var y := 0.6 + i * 0.8
		if open < 0.1:
			_slab(x, [[-0.85, y], [0.8, y + 0.18], [0.82, y + 0.4], [-0.83, y + 0.22]], Color(0.5, 0.36, 0.24), 5.0)
	Living.spot(_c, at(x, 1.7), 60.0, Color(1.0, 0.2, 0.2, 0.08 + 0.05 * sin(clock * 3.0 + x)))


func _exit(e: Array, r: Node, clock: float) -> void:
	var x := float(e[1])
	var z: int = r.zones.get(e[0], 0)
	var col := zone_color(z)
	_shade(x, 3.4)
	var stone := Color(0.33, 0.31, 0.4)
	var way := String(e[2])
	match "" if _pic(way, x) else way:
		"":
			pass
		"gate":
			_box(x, -1.75, 0.0, 0.6, 3.5, stone)
			_box(x, 1.15, 0.0, 0.6, 3.5, stone)
			_c.draw_rect(Rect2(at(x - 1.15, 3.1), Vector2(2.3, 3.1) * U), Color(0.02, 0.01, 0.05, 0.85))
			for i in range(6):
				_c.draw_line(at(x - 0.95 + i * 0.38, 0.0), at(x - 0.95 + i * 0.38, 3.0), INK, 13.0)
				_c.draw_line(at(x - 0.95 + i * 0.38, 0.0), at(x - 0.95 + i * 0.38, 3.0), Color(0.42, 0.42, 0.52), 6.0)
		"tunnel":
			var arc: Array = []
			for i in range(13):
				arc.append([1.8 * cos(PI * i / 12.0), 2.9 * sin(PI * i / 12.0)])
			_slab(x, arc, stone)
			arc = arc.map(func(q: Array) -> Array: return [q[0] * 0.74, q[1] * 0.8])
			_slab(x, arc, Color(0.02, 0.0, 0.04))
			for i in range(4):
				Living.spot(_c, at(x + 0.9 * cos(i * 1.7 + 0.6), 0.4 + 0.4 * i), 26.0, Color(col, 0.13))
		"bridge":
			_box(x, -1.9, 0.0, 0.34, 3.4, Color(0.5, 0.3, 0.24))
			_box(x, 1.56, 0.0, 0.34, 3.4, Color(0.5, 0.3, 0.24))
			_slab(x, [[-1.6, 3.4], [1.6, 3.4], [1.9, 3.0], [-1.9, 3.0]], Color(0.6, 0.36, 0.28))
			_slab(x, [[-1.55, 0.0], [1.55, 0.0], [0.7, 1.7], [-0.7, 1.7]], Color(0.24, 0.23, 0.3))
			for i in range(3):
				_box(x, -0.06, 0.15 + i * 0.5, 0.12, 0.26, Color(0.95, 0.8, 0.35), 2.0)
		"metro":
			_box(x, -1.9, 0.0, 3.8, 0.9, stone)
			_slab(x, [[-1.4, 0.0], [1.4, 0.0], [1.1, 2.6], [-1.1, 2.6]], Color(0.03, 0.02, 0.06))
			for i in range(5):
				_c.draw_rect(Rect2(at(x - 1.25 + i * 0.05, 0.36 * i + 0.2), Vector2(2.5 - i * 0.1, 0.12) * U), Color(0.4, 0.4, 0.5, 0.9 - i * 0.15))
			_box(x, -1.3, 2.6, 2.6, 0.3, Color(0.75, 0.16, 0.18))
		_:
			_box(x, -1.5, 0.0, 3.0, 3.4, Color(0.3, 0.33, 0.42))
			_box(x, -1.2, 0.0, 1.17, 3.0, Color(0.46, 0.5, 0.6))
			_box(x, 0.03, 0.0, 1.17, 3.0, Color(0.46, 0.5, 0.6))
			for i in range(5):
				_slab(x, [[-1.15 + i * 0.48, 1.3], [-0.95 + i * 0.48, 1.3], [-0.8 + i * 0.48, 1.6], [-1.0 + i * 0.48, 1.6]], Color(0.95, 0.75, 0.15) if i % 2 == 0 else Color(0.1, 0.08, 0.1), 0.5)
	if z > 2 and not _pic("growth", x, 0.0, Color.WHITE, 0.02 * sin(clock * 1.5)):      # grown over
		for i in range(7):
			Living.spot(_c, at(x + 1.3 * sin(i * 2.1), 0.4 + 0.42 * i), 46.0 + 12.0 * sin(clock * 2.0 + i), Color(0.55, 0.1, 0.6, 0.8))
	if r.clock < 5.0:                              # the first words of the match stand there
		return
	# the board over it: where it leads, in the colour of that place
	var beat := 0.75 + 0.25 * sin(clock * 3.2)
	_box(x, -1.7, 3.75, 3.4, 0.74, Color(0.08, 0.06, 0.13))
	_c.draw_rect(Rect2(at(x - 1.62, 4.41), Vector2(3.24, 0.58) * U), Color(col, beat), false, 5.0)
	var f: Font = r.main.ui.font
	var text: String = r.d.places[e[0]].name
	var size := 40
	while size > 18 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 296.0:
		size -= 2
	_c.draw_string(f, at(x - 1.6, 3.98), text, HORIZONTAL_ALIGNMENT_CENTER, 320.0, size, Color.WHITE)


func _nest(x: float, clock: float) -> void:
	_shade(x, 2.6)
	if _pic("nest", x, 0.0, Color(1, 1, 1).lerp(Color(1.25, 1.05, 1.1), 0.5 + 0.5 * sin(clock * 4.0)), 0.01 * sin(clock * 3.0)):
		Living.spot(_c, at(x, 0.95), 90.0 + 10.0 * sin(clock * 4.0), Color(1.0, 0.5, 0.3, 0.3))
		return
	for i in range(6):
		var a := PI * i / 5.0
		var s := 0.55 + 0.05 * sin(clock * 3.0 + i)
		var p := at(x + cos(a) * 0.85, 0.35 + sin(a) * 0.95)
		_c.draw_circle(p, s * 62.0 + 6.0, INK)
		_c.draw_circle(p, s * 62.0, Color(0.42, 0.1, 0.4))
		_c.draw_circle(p + Vector2(-9, -11), s * 26.0, Color(0.75, 0.25, 0.6))
	var r := 44.0 + 6.0 * sin(clock * 4.0)
	_c.draw_circle(at(x, 0.85), r + 6.0, INK)
	_c.draw_circle(at(x, 0.85), r, Color(0.95, 0.3, 0.35))
	Living.spot(_c, at(x, 0.95), r * 1.9, Color(1.0, 0.5, 0.3, 0.4))


func _radio(x: float, works: bool, clock: float) -> void:
	_shade(x, 1.6)
	var painted := _pic("radio", x)
	if not painted:
		_box(x, -0.6, 0.0, 1.2, 0.85, Color(0.3, 0.36, 0.3))
		_box(x, -0.42, 0.85, 0.84, 0.62, Color(0.2, 0.26, 0.24))
		_c.draw_line(at(x + 0.3, 1.45), at(x + 0.62, 2.7), INK, 9.0)
		_c.draw_line(at(x + 0.3, 1.45), at(x + 0.62, 2.7), Color(0.6, 0.65, 0.7), 4.0)
		_c.draw_circle(at(x - 0.16, 1.16), 17.0, INK)
		_c.draw_circle(at(x - 0.16, 1.16), 12.0, Color(0.5, 0.55, 0.5))
	if works:
		var u := fposmod(clock * 0.7, 1.0)
		_c.draw_circle(at(x + 0.62, 2.7), 9.0, Color(1.0, 0.25, 0.2))
		_c.draw_arc(at(x + 0.62, 2.7), 16.0 + 60.0 * u, 0.0, TAU, 30, Color(0.5, 1.0, 0.7, 1.0 - u), 5.0)


func _truck(t: Array, clock: float) -> void:
	var x := float(t[0])
	var jolt := 0.03 * sin(clock * 17.0)
	_shade(x, 5.6)
	if _pic("truck", x, jolt):
		_bar(x, float(t[1]))
		return
	_box(x, -2.5, 0.6 + jolt, 3.5, 2.6, Color(0.3, 0.36, 0.26))
	_slab(x, [[1.05, 0.6 + jolt], [2.5, 0.6 + jolt], [2.5, 1.6 + jolt], [2.05, 2.7 + jolt], [1.05, 2.7 + jolt]], Color(0.36, 0.43, 0.3))
	_slab(x, [[1.35, 1.65 + jolt], [2.2, 1.65 + jolt], [1.9, 2.4 + jolt], [1.35, 2.4 + jolt]], Color(0.1, 0.16, 0.2), 5.0)
	for w in [-1.75, -0.75, 1.75]:
		_c.draw_circle(at(x + w, 0.48), 50.0, INK)
		_c.draw_circle(at(x + w, 0.48), 24.0, Color(0.4, 0.4, 0.45))
		_c.draw_line(at(x + w, 0.48), at(x + w + 0.3 * cos(clock * 6.0), 0.48 - 0.3 * sin(clock * 6.0)), INK, 6.0)
	for i in range(5):
		Living.spot(_c, at(x - 2.2 + i * 0.75, 2.3 + 0.5 * sin(i * 2.3)), 40.0, Color(0.6, 0.12, 0.6, 0.65))
	_bar(x, float(t[1]))


## What is left of the lorry.
func _bar(x: float, left: float) -> void:
	_c.draw_rect(Rect2(at(x - 1.6, 3.8), Vector2(320, 18)), INK)
	_c.draw_rect(Rect2(at(x - 1.57, 3.77), Vector2(314.0 * left / 100.0, 12)), Color(1.0, 0.45, 0.2))


## A closed chest; the rare one glows and now and then moves its lid.
func _chest(id: String, x: float, r: Node, clock: float, y := 0.0) -> void:
	var fine := id != "chest"
	var col := Color(1.0, 0.66, 0.15) if id == "legend" else Color(0.45, 1.0, 0.5) if fine else Color(1.0, 0.8, 0.35)
	var knock := maxf(0.0, sin(clock * 1.7 + x)) ** 24
	var busy := 0.0                                # somebody is at it: the lid jumps, light comes out of the crack
	if r.opening > 0.0 and absf(x - r.main.hero_x) < 1.6 and absf(y - r.y) < 0.8:
		busy = 0.3 + 0.7 * float(r.opening)
	for q in r.people.values():
		if q.open and absf(x - q.x) < 1.6 and absf(y - q.y) < 0.8:
			busy = maxf(busy, 0.6)
	_shade(x, 1.3, y)
	_c.draw_texture_rect(Living.puff(), Rect2(at(x, y + 0.6) - Vector2(120, 85) * (1.0 + 0.5 * busy), Vector2(240, 170) * (1.0 + 0.5 * busy)), false, Color(col, 0.3 + 0.1 * sin(clock * 2.4 + x) + 0.4 * busy))
	if id == "legend":                              # seen from afar
		_rays(at(x, y + 0.8), col, 0.35 + 0.12 * sin(clock * 2.0), 230.0, clock)
	if busy > 0.0:
		_rays(at(x, y + 0.72), col, busy * 0.55, 60.0 + 80.0 * busy, clock)
	_pic(id, x, y + 0.05 * knock + 0.09 * busy * absf(sin(clock * 21.0)), LOOT, 0.05 * knock * sin(clock * 40.0) + 0.07 * busy * sin(clock * 34.0))


## The first moments of an open chest: the lid flies back, light shoots out, then it fades. left: seconds it still stands.
func _opened(kind: String, x: float, left: float, clock: float, y := 0.0) -> void:
	var age := 2.6 - left
	var fine := kind != "chest"
	var col := Color(1.0, 0.66, 0.15) if kind == "legend" else Color(0.45, 1.0, 0.5) if fine else Color(1.0, 0.8, 0.35)
	var a := minf(1.0, left * 1.6)
	var pop := 1.0 + 0.35 * exp(-age * 7.0) * cos(age * 22.0)
	var lit := maxf(0.0, 1.0 - age / 1.3)
	if lit > 0.0:
		_rays(at(x, y + 0.8), col, lit, 150.0 + 140.0 * minf(1.0, age * 4.0), clock)
		_c.draw_texture_rect(Living.puff(), Rect2(at(x, y + 0.9) - Vector2(190, 160), Vector2(380, 320)), false, Color(col, 0.6 * lit))
	_shade(x, 1.3, y)
	_pic("legend_open" if kind == "legend" else "vault_open" if fine else "chest_open", x, y, Color(LOOT, a), 0.0, pop)


## Beams out of one point, upwards.
func _rays(p: Vector2, col: Color, a: float, far: float, clock: float) -> void:
	for i in range(7):
		var turn := -PI * 0.5 + (i - 3) * 0.36 + 0.07 * sin(clock * 2.0 + i * 1.7)
		var l := far * (0.75 + 0.25 * sin(clock * 5.0 + i * 2.3))
		_c.draw_polygon(PackedVector2Array([p, p + Vector2.from_angle(turn - 0.07) * l, p + Vector2.from_angle(turn + 0.07) * l]), PackedColorArray([Color(col, 0.75 * a), Color(col, 0.0), Color(col, 0.0)]))


## In front of everybody: the ring over the chest I am at, and what flies into my pocket.
func _loot(r: Node) -> void:
	if r.opening > 0.0:
		var p := at(r.main.hero_x + r.main.hero_face * 0.7, r.y + 2.05)
		_c.draw_circle(p, 27.0, Color(0.06, 0.04, 0.1, 0.8))
		_c.draw_arc(p, 21.0, -PI * 0.5, -PI * 0.5 + TAU * float(r.opening), 32, Color(1.0, 0.82, 0.3), 9.0, true)
	for q in r.grabs:
		var u: float = clampf(q[3] / r.GRAB, 0.0, 1.0)
		var id: String = q[0]
		var gun: bool = r.d.guns.has(id)
		var pic: Texture2D = r.main.ui._item_icon(id) if gun else HeroCast.picture("res://assets/sprites/icons/armor.png" if id == "armor" else PROPS + id + ".png")
		if pic == null:
			continue
		var p := at(lerpf(q[1], r.main.hero_x, u * u), r.y + lerpf(0.45, 1.5, u) + sin(u * PI) * 0.8)
		var k := (110.0 if gun else 66.0) / maxf(pic.get_width(), pic.get_height()) * (1.15 - 0.75 * u * u)
		_c.draw_set_transform(p, (-PI * 0.5 if gun else 0.0) + u * 2.6 * signf(r.main.hero_x - q[1] + 0.01), Vector2(k, k))
		_c.draw_texture(pic, -pic.get_size() * 0.5, Color(1, 1, 1, 1.0 - maxf(0.0, u - 0.75) * 3.0))
		_c.draw_set_transform(Vector2.ZERO)


func _thing(t: Array, r: Node, clock: float) -> void:
	var id := String(t[1])
	var x := float(t[2])
	if r.d.chests.has(id):
		_chest(id, x, r, clock, r.ty(t))
		return
	var base: float = r.ty(t)
	var y := base + 0.42 + 0.07 * sin(clock * 2.6 + x)
	if r.jumps.has(t[0]):
		var u: float = minf(1.0, float(r.jumps[t[0]][1]) / 0.55)
		x = lerpf(r.jumps[t[0]][0], x, u)
		y += sin(u * PI) * 1.7 + 0.5 * (1.0 - u)
	var gun: bool = r.d.guns.has(id)
	var col: Color = r.rare(int(t[3])) if gun else {"medkit": Color(1.0, 0.4, 0.42), "armor": Color(0.4, 0.7, 1.0)}.get(id, Color(1.0, 0.8, 0.35))
	_c.draw_texture_rect(Living.puff(), Rect2(at(x, base + 0.4) - Vector2(85, 70), Vector2(170, 140)), false, Color(col, 0.4))
	if gun:
		var high := base + 1.2 + 0.55 * int(t[3])
		_c.draw_polygon(PackedVector2Array([at(x - 0.3, base + 0.05), at(x + 0.3, base + 0.05), at(x + 0.12, high), at(x - 0.12, high)]), PackedColorArray([Color(col, 0.5), Color(col, 0.5), Color(col, 0.0), Color(col, 0.0)]))
		var tex: Texture2D = r.main.ui._item_icon(id)
		if tex != null:
			var k := minf(135.0 / tex.get_height(), 58.0 / tex.get_width())
			_c.draw_set_transform(at(x, y), -PI * 0.5 - 0.12, Vector2(k, k))
			_c.draw_texture(tex, -tex.get_size() * 0.5)
			_c.draw_set_transform(Vector2.ZERO)
		return
	var pic := HeroCast.picture("res://assets/sprites/icons/armor.png" if id == "armor" else PROPS + id + ".png")
	if pic != null:
		var k := 66.0 / maxf(pic.get_width(), pic.get_height())
		_c.draw_texture_rect(pic, Rect2(at(x, y) - pic.get_size() * k * 0.5, pic.get_size() * k), false)


## In front of the fighters.
func before(c: CanvasItem, r: Node, clock: float) -> void:
	_c = c
	_light = LIGHT.get(r.place, Color.WHITE)
	if r.place == "":
		return
	var p: Dictionary = r.d.places[r.place]
	if r.under < 0.5:
		for x in r.covers:
			_cover(float(x), COVER[r.place])
		for b in p.get("bars", []):
			_shade(float(b[0]), 1.8 if b[1] == "low" else 4.0)
			_pic(b[1], float(b[0]))
			_sign(float(b[0]), 1.35 if b[1] == "low" else 2.5, MOVES[b[1]], r, clock)
		for x in p.hide:
			_bush(float(x), r, clock)
		for f in p.get("floors", []):                 # what one gets onto only with a jump
			if not f.has("by") and float(f.y) < 2.0 and r.y < 0.3 and absf(float(f.x) - r.main.hero_x) < float(f.w) * 0.5 + 3.0:
				_sign(float(f.x), float(f.y) + 0.2, "jump", r, clock, false)
	for q in r.marks:
		if q[0] == "hole":
			for i in range(5):
				var a: float = clampf(q[2], 0.0, 1.0)
				_c.draw_texture_rect(Living.puff(), Rect2(at(q[1] + sin(i * 2.0 + clock) * 0.9, 0.4 + i * 0.4) - Vector2(110, 60), Vector2(220, 120)), false, Color(0.35, 0.28, 0.26, 0.5 * a))
	if not r.crate.is_empty():
		var x := float(r.crate[0])
		var up := float(r.crate[1]) * 1.6
		var sway := 0.12 * sin(clock * 2.0)
		if _pic("parachute", x + sway * 0.5, up + 0.9, Color.WHITE, sway * 0.1):
			_pic("supply", x, up)
		else:
			_slab(x + sway, [[-1.5, up + 3.0], [-1.1, up + 3.9], [0.0, up + 4.3], [1.1, up + 3.9], [1.5, up + 3.0]], Color(0.9, 0.35, 0.3))
			for q in [-1.4, -0.5, 0.5, 1.4]:
				_c.draw_line(at(x + sway + q, up + 3.0), at(x + q * 0.3, up + 1.0), INK, 4.0)
			_box(x, -0.6, up, 1.2, 1.0, Color(0.62, 0.45, 0.25))
		_c.draw_set_transform(at(x, 0.0), 0.0, Vector2(1.0, 0.22))
		_c.draw_arc(Vector2.ZERO, 95.0 + 12.0 * sin(clock * 6.0), 0.0, TAU, 40, Color(1.0, 0.8, 0.3, 0.9), 8.0)
		_c.draw_set_transform(Vector2.ZERO)
	for q in r.people.values():                    # the name and what is left of whoever I have hurt
		if not q.node.visible:
			continue
		var top := at(q.x, q.y + float(r.d.body.tall[q.low]) + 0.35)
		var f: Font = r.main.ui.font
		_c.draw_string_outline(f, top + Vector2(-120, 0), q.name, HORIZONTAL_ALIGNMENT_CENTER, 240, 24, 7, INK)
		_c.draw_string(f, top + Vector2(-120, 0), q.name, HORIZONTAL_ALIGNMENT_CENTER, 240, 24, Color(1.0, 0.55, 0.5))
		if q.hurt > 0.0:
			_c.draw_rect(Rect2(top + Vector2(-54, 8), Vector2(108, 13)), INK)
			_c.draw_rect(Rect2(top + Vector2(-51, 11), Vector2(102.0 * q.hp / 100.0, 7)), Color(1.0, 0.25, 0.25))
	_shield = move_toward(_shield, 1.0 if r.safe else 0.0, 0.06)
	if _shield > 0.0 and r.main.hp > 0.0:
		var tall: float = float(r.d.body.tall[r.low])
		var mid := at(r.main.hero_x, r.y + tall * 0.5)
		var size := absf(at(0.0, 0.0).y - at(0.0, tall).y) * 0.62
		_c.draw_set_transform(mid, 0.0, Vector2(0.8 if r.low < 2 else 2.2, 1.0))
		_c.draw_circle(Vector2.ZERO, size, Color(0.35, 0.85, 1.0, 0.10 * _shield))
		_c.draw_arc(Vector2.ZERO, size, 0.0, TAU, 48, Color(0.55, 0.95, 1.0, (0.55 + 0.2 * sin(clock * 6.0)) * _shield), 5.0, true)
		_c.draw_arc(Vector2.ZERO, size * 0.93, clock * 2.0, clock * 2.0 + 1.1, 14, Color(1, 1, 1, 0.5 * _shield), 4.0, true)
		_c.draw_set_transform(Vector2.ZERO)
	_loot(r)
	_fog(r, clock)
	_laser(r, clock)
	_murk(r, clock)


func _cover(x: float, kind: String) -> void:
	_shade(x, 1.6)
	if _pic(kind, x):
		return
	match kind:
		"stone":
			var arc: Array = [[-0.55, 0.0], [0.55, 0.0]]
			for i in range(9):
				arc.append([0.55 * cos(PI * i / 8.0), 1.2 + 0.55 * sin(PI * i / 8.0)])
			_slab(x, arc, Color(0.46, 0.47, 0.56))
			_box(x, -0.7, 0.0, 1.4, 0.26, Color(0.36, 0.36, 0.45))
			_c.draw_line(at(x, 0.7), at(x, 1.45), INK, 9.0)
			_c.draw_line(at(x - 0.22, 1.2), at(x + 0.22, 1.2), INK, 9.0)
		"bin":
			_box(x, -0.62, 0.1, 1.24, 1.4, Color(0.2, 0.42, 0.36))
			_slab(x, [[-0.72, 1.5], [0.72, 1.5], [0.6, 1.75], [-0.6, 1.75]], Color(0.26, 0.52, 0.45))
			for i in range(3):
				_c.draw_line(at(x - 0.35 + i * 0.35, 0.3), at(x - 0.35 + i * 0.35, 1.3), Color(0, 0, 0, 0.35), 7.0)
		"tyres":
			for i in range(4):
				_box(x + (0.05 if i % 2 == 0 else -0.05), -0.6, i * 0.44, 1.2, 0.42, Color(0.17, 0.16, 0.21))
				_c.draw_line(at(x - 0.5, i * 0.44 + 0.2), at(x + 0.5, i * 0.44 + 0.2), Color(0.32, 0.31, 0.38), 5.0)
		"bags":
			for row in range(4):
				for i in range(2 + (row + 1) % 2):
					var l := -0.78 + i * 0.52 + (0.26 if row % 2 == 1 else 0.0)
					_slab(x, [[l + 0.06, row * 0.43], [l + 0.46, row * 0.43], [l + 0.54, row * 0.43 + 0.2], [l + 0.46, row * 0.43 + 0.43], [l + 0.06, row * 0.43 + 0.43], [l - 0.02, row * 0.43 + 0.2]], Color(0.6, 0.52, 0.36).darkened(0.06 * row), 5.0)
		"crate":
			_box(x, -0.62, 0.0, 1.24, 1.74, Color(0.5, 0.56, 0.64))
			_c.draw_line(at(x - 0.5, 0.15), at(x + 0.5, 1.6), Color(0.3, 0.34, 0.42), 11.0)
			_c.draw_line(at(x + 0.5, 0.15), at(x - 0.5, 1.6), Color(0.3, 0.34, 0.42), 11.0)
			_c.draw_circle(at(x, 0.88), 17.0, Color(0.95, 0.75, 0.15))
		_:
			_slab(x, [[-0.75, 0.0], [0.75, 0.0], [0.62, 0.5], [0.3, 1.74], [-0.3, 1.74], [-0.62, 0.5]], Color(0.52, 0.5, 0.52))
			for i in range(3):
				_slab(x, [[-0.4 + i * 0.28, 0.75], [-0.26 + i * 0.28, 0.75], [-0.14 + i * 0.28, 1.05], [-0.28 + i * 0.28, 1.05]], Color(0.95, 0.7, 0.15), 0.5)


func _bush(x: float, r: Node, clock: float) -> void:
	var a: float = 0.55 if absf(x - r.main.hero_x) < (1.6 if r.hid else 0.8) else 1.0
	for e in r.main.enemies:                       # whoever attacks me is seen through it
		if absf(x - e.x) < 1.5:
			a = minf(a, 0.55)
	var dry: bool = r.place in ["lab", "base", "factory", "gas", "hospital", "mall", "metro"]
	var sway_x := 0.012 * sin(clock * 1.3 + x)
	if _pic("tarp" if dry else "bush", x, 0.0, Color(1, 1, 1, a), sway_x):
		return
	if dry:                                        # a torn sheet over a frame
		var sway := 0.04 * sin(clock * 1.3 + x)
		_slab(x, [[-1.0, 0.0], [1.0, 0.0], [0.85 + sway, 2.3], [0.1, 2.55], [-0.85 + sway, 2.25]], Color(0.34, 0.37, 0.33, a))
		for i in range(4):
			_c.draw_line(at(x - 0.6 + i * 0.4, 0.1), at(x - 0.5 + i * 0.35 + sway, 2.2), Color(0, 0, 0, 0.25 * a), 6.0)
		return
	for pass_n in range(2):
		for i in range(9):
			var q := at(x + 0.95 * sin(i * 2.4), 0.45 + 0.23 * i + 0.03 * sin(clock * 1.7 + i)) if i < 8 else at(x, 0.5)
			var s := 58.0 - i * 2.6
			_c.draw_circle(q, s + (6.0 if pass_n == 0 else 0.0), Color(INK, a) if pass_n == 0 else Color(Color(0.13, 0.3, 0.2).lightened(0.05 * (i % 3)), a))


## The fog of war past the cover I am down behind, and the marks where I lost somebody from sight.
func _fog(r: Node, clock: float) -> void:
	for i in range(2):
		var a: float = r.dim[i]
		if a <= 0.01:
			continue
		var s := -1.0 if i == 0 else 1.0
		var x: float = float(r.dim_x[i]) + s * 0.35
		var dark := Color(0.03, 0.02, 0.07, 0.8 * a)
		_c.draw_polygon(PackedVector2Array([at(x, 12.0), at(x + s * 1.6, 12.0), at(x + s * 1.6, -3.0), at(x, -3.0)]), PackedColorArray([Color(dark, 0.0), dark, dark, Color(dark, 0.0)]))
		_c.draw_rect(Rect2(at(minf(x + s * 1.6, x + s * 32.0), 12.0), Vector2(30.4, 15.0) * U), dark)
		for k in range(9):
			var p := at(x + s * (0.9 + 0.5 * sin(clock * 0.7 + k * 1.9)), 0.3 + k * 0.75)
			_c.draw_texture_rect(Living.puff(), Rect2(p - Vector2(170, 90), Vector2(340, 180)), false, Color(0.16, 0.14, 0.24, 0.5 * a))
	for q in r.marks:
		if q[0] == "lost":
			var u: float = clampf(q[2], 0.0, 1.0)
			var f: Font = r.main.ui.font
			_c.draw_texture_rect(Living.puff(), Rect2(at(q[1], q[4] + 1.4) - Vector2(80, 150), Vector2(160, 300)), false, Color(1.0, 0.45, 0.4, 0.28 * u))
			_c.draw_string_outline(f, at(q[1], q[4] + 1.3) - Vector2(60, 0), "?", HORIZONTAL_ALIGNMENT_CENTER, 120, 86, 14, Color(INK, u))
			_c.draw_string(f, at(q[1], q[4] + 1.3) - Vector2(60, 0), "?", HORIZONTAL_ALIGNMENT_CENTER, 120, 86, Color(1.0, 0.62, 0.55, u))


## Where my own round would go.
func _laser(r: Node, clock: float) -> void:
	if not r.aiming or not r.hand or float(r.d.guns[r.main.sel].mag) <= 0.0:
		return
	var h: Array = r.ray(r.main.hero_face, true)
	var from := at(r.main.hero_x + r.main.hero_face * r.main.gun.muzzle.x, r.y + r.main.gun.muzzle.y)
	var to := at(r.main.hero_x + r.main.hero_face * h[0], maxf(r.cellar_floor() + 0.05, r.y + float(r.d.body.muzzle[r.low]) + h[1] * h[0]))
	_c.draw_line(from, to, Color(1.0, 0.2, 0.2, 0.32), 5.0)
	_c.draw_circle(to, 9.0 + 2.0 * sin(clock * 12.0), Color(1.0, 0.3, 0.25, 0.9))


## The purple fog: it comes from below, thickens, and in the last place stands as a wall at both ends.
func _murk(r: Node, clock: float) -> void:
	var cam: float = r.main.cam.position.x
	var m: float = r.murk
	if m > 0.02:
		_c.draw_rect(Rect2(at(cam - 14.0, 9.0), Vector2(28, 12) * U), Color(0.34, 0.06, 0.42, 0.3 * m))
		for i in range(int(16.0 * m) + 2):
			var u := fposmod(i * 0.377 + clock * (0.012 + 0.004 * (i % 4)), 1.0)
			var p := at(cam - 11.0 + 22.0 * u, 0.2 + (i % 5) * 0.75 * m + 0.2 * sin(clock * 0.8 + i))
			_c.draw_texture_rect(Living.puff(), Rect2(p - Vector2(330, 130), Vector2(660, 260)), false, Color(0.62, 0.22, 0.78, (0.16 + 0.2 * m) * sin(u * PI)))
		for i in range(int(26.0 * m)):             # spores
			var u := fposmod(i * 0.619 + clock * 0.03 * (1 + i % 3), 1.0)
			var p := at(cam - 9.0 + 18.0 * fposmod(i * 0.29 + 0.02 * sin(clock + i), 1.0), 6.0 * u)
			Living.spot(_c, p, 5.0 + 3.0 * (i % 3), Color(0.95, 0.6, 1.0, 0.75 * sin(u * PI)))
	if not r.edge.is_empty():
		for k in range(2):
			var x := float(r.edge[k])
			var out := -1.0 if k == 0 else 1.0
			if absf(x - cam) > 12.0 and (x - cam) * out > 0.0:
				continue
			_c.draw_rect(Rect2(at(minf(x, x + out * 24.0), 9.0), Vector2(24, 12) * U), Color(0.4, 0.04, 0.42, 0.45))
			for i in range(7):
				_c.draw_texture_rect(Living.puff(), Rect2(at(x + out * (0.4 + 0.3 * sin(clock * 1.4 + i)), i * 1.1) - Vector2(150, 110), Vector2(300, 220)), false, Color(0.85, 0.2, 0.75, 0.6))
