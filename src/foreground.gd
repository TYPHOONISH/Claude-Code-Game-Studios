## What stands between the eye and the fight in the Dead City: wires and pipes above, rubble and grass at the lower edge.
## A picture only: it goes by faster than the street because it is nearer, and it fades
## as soon as it would hide somebody who can be seen. Data: assets/data/depth.json.
extends Node2D

const ART := "res://assets/sprites/royale/near/"
const EYE := 12.0              # as in src/world_3d.gd
const HIGH := 7.2
const REST := 2.3              # the height of the eye when nobody jumps

static var _all := {}

var list: Array = []            # [kind, texture, x, z, height, alpha, mirrored]
var tone := Color.WHITE
var main: Node


static func spec() -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/depth.json"))
	return _all


## Lays out the things of a place over a lane `wide` long; always the same ones. signs: where the ways out are, they stay free.
func setup(place: String, wide: float, signs: Array = []) -> void:
	list.clear()
	var here: Dictionary = spec().places.get(place, {})
	if here.is_empty():
		return
	tone = Color(String(here.tone))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(place) + 5
	for kind in ["hang", "low"]:            # far to near
		var l: Dictionary = spec().layers[kind]
		var ids: Array = here.near[kind]
		var x := -4.0 + rng.randf() * float(l.gap[0])
		var i := rng.randi() % ids.size()
		while x < wide + 6.0:
			var path := ART + str(ids[i % ids.size()]) + ".webp"
			if ResourceLoader.exists(path) and (kind == "low" or not signs.any(func(e: float) -> bool: return absf(e - x) < 4.5)):
				list.append([kind, load(path), x, float(l.z) + rng.randf_range(-0.4, 0.4), float(l.h) * rng.randf_range(0.85, 1.1), 1.0, rng.randf() < 0.5])
			x += rng.randf_range(float(l.gap[0]), float(l.gap[1]))
			i += 1


## Where a thing is on the screen now.
func box(q: Array, eye: Vector2, vs: Vector2) -> Rect2:
	var s := EYE / (EYE - float(q[3])) * vs.y / HIGH
	var size := Vector2((q[1] as Texture2D).get_size().aspect(), 1.0) * float(q[4]) * s
	var x := vs.x * 0.5 + (float(q[2]) - eye.x) * s
	match str(q[0]):
		"hang": return Rect2(x - size.x * 0.5, -6.0 + (eye.y - REST) * s, size.x, size.y)
	return Rect2(x - size.x * 0.5, vs.y * 0.5 + (eye.y + 0.12) * s - size.y, size.x, size.y)


## How much of a thing may be seen: next to nothing where it would hide one of `folk` ([x, y, tall] each).
func clear_of(q: Array, r: Rect2, folk: Array, eye: Vector2, vs: Vector2) -> float:
	var f: Dictionary = spec().fade
	var k := vs.y / HIGH
	for p in folk:
		var x: float = vs.x * 0.5 + (float(p[0]) - eye.x) * k
		if x < r.position.x - float(f.room) * k or x > r.end.x + float(f.room) * k:
			continue
		var top: float = vs.y * 0.5 - (float(p[1]) + float(p[2]) - eye.y) * k
		var foot: float = vs.y * 0.5 - (float(p[1]) - eye.y) * k
		if foot < r.position.y or top > r.end.y:
			continue
		match str(q[0]):
			"hang": return float(f.above)
			"low":
				if float(p[2]) < 1.5:
					return float(f.lying)
	return 1.0


func _process(dt: float) -> void:
	if main == null or not visible:
		return
	var r: Node = main.royale
	var eye := Vector2(main.cam.position.x, main.cam.position.y)
	var vs := get_viewport_rect().size
	var tall: Array = r.d.body.tall
	var folk: Array = [[main.hero_x, r.y, float(tall[r.low])]]
	for p in r.people.values():                     # only those who can be seen: what fades must not give anybody away
		if p.node.visible:
			folk.append([p.x, p.y, float(tall[p.low])])
	for e in r.d.places[r.place].exits if r.d.places.has(r.place) else []:      # the names over the ways out
		folk.append([float(e[1]), 3.0, 1.6])
	for z in main.enemies:
		if z.node.visible:
			folk.append([z.x, z.y, 2.6])
	for q in list:
		if absf(float(q[2]) - eye.x) < 14.0:
			q[5] = move_toward(float(q[5]), clear_of(q, box(q, eye, vs), folk, eye, vs), dt * float(spec().fade.speed))
	queue_redraw()


func _draw() -> void:
	if main == null:
		return
	var eye := Vector2(main.cam.position.x, main.cam.position.y)
	var vs := get_viewport_rect().size
	var out := 1.0 - clampf(float(main.royale.under) * 2.0, 0.0, 1.0)      # in a cellar there is no street before the eye
	if out <= 0.0:
		return
	var dark := Color(0.02, 0.01, 0.05)
	draw_polygon(PackedVector2Array([Vector2(0, vs.y * 0.86), Vector2(vs.x, vs.y * 0.86), vs, Vector2(0, vs.y)]), PackedColorArray([Color(dark, 0.0), Color(dark, 0.0), Color(dark, 0.6 * out), Color(dark, 0.6 * out)]))
	for q in list:
		var b := box(q, eye, vs)
		if b.end.x < 0.0 or b.position.x > vs.x:
			continue
		if q[6]:
			b = Rect2(b.end.x, b.position.y, -b.size.x, b.size.y)
		var up := 1.0 - clampf(float(main.cam_up) * 0.4, 0.0, 0.7) if q[0] == "hang" else 1.0
		var c := Color(tone, float(q[5]) * out * up)
		draw_texture_rect(q[1], b, false, c)
		if q[0] == "hang" and b.position.y > 0.0:      # it goes on upwards, out of the picture
			draw_texture_rect_region(q[1], Rect2(b.position.x, -1.0, b.size.x, b.position.y + 1.5), Rect2(0, 1, q[1].get_width(), 1), c)
