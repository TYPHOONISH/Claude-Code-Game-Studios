## What falls and drifts over a place: snow, rain, fog, ash, embers. Two sheets of it: one behind the fighters, one before
## them. The colours of the place change with it. Kinds are described in assets/data/world_air.json.
extends Node2D

const PATH := "res://assets/data/world_air.json"

static var _kinds := {}
static var _dot: GradientTexture2D

var kind := ""
var spec: Dictionary = {}
var near := false                # the sheet before the fighters: fewer and bigger
var cam_x := 0.0
var share := 1.0                 # src/quality.gd thins it out on slow phones
var clock := 0.0
var _seeds := PackedFloat32Array()


static func kinds() -> Dictionary:
	if _kinds.is_empty():
		_kinds = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _kinds


## Changes the weather; "" clears the sky.
func set_kind(what: String) -> void:
	kind = what
	spec = kinds().get(what, {})
	visible = not spec.is_empty()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if near else 11
	_seeds.clear()
	for i in range(320):
		_seeds.append(rng.randf())
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32


func _process(dt: float) -> void:
	if visible:
		clock += dt
		queue_redraw()


func _draw() -> void:
	var vs := get_viewport_rect().size
	var u := vs.y / 720.0
	var slide := cam_x * u * (100.0 if near else 60.0)
	if spec.has("fog"):
		for i in range(3 if near else 5):               # long banks of fog, slowly passing
			var w := vs.x * 0.9
			var x := fposmod(_seeds[i] * vs.x * 2.0 + clock * u * (14.0 + 9.0 * i) - slide, vs.x + w) - w
			var y := vs.y * (0.62 + 0.1 * _seeds[i + 9] + (0.12 if near else 0.0))
			draw_texture_rect(_dot, Rect2(x, y - vs.y * 0.13, w, vs.y * 0.34), false, Color(Color(String(spec.color)), float(spec.fog) * (0.7 if near else 1.0)))
	var n := int(spec.get("n", 0)) / (3 if near else 1)
	var col := Color(String(spec.get("color", "#ffffff")))
	for i in range(int(mini(n, 105) * share)):
		var a := _seeds[i * 3]
		var b := _seeds[i * 3 + 1]
		var c := _seeds[i * 3 + 2]
		var size := float(spec.size) * u * lerpf(0.6, 1.5, c) * (1.9 if near else 1.0)
		var fall := float(spec.fall) * u * lerpf(0.6, 1.3, c) * (1.5 if near else 1.0)
		var y := fposmod(b * vs.y + clock * fall, vs.y + 40.0) - 20.0
		var x := fposmod(a * vs.x + clock * float(spec.wind) * u * lerpf(0.7, 1.2, a) + sin(clock * (0.8 + a) + c * TAU) * float(spec.sway) * u - slide, vs.x + 40.0) - 20.0
		var tone := Color(col, float(spec.alpha) * lerpf(0.5, 1.0, a) * (0.6 if near else 1.0))
		if spec.has("line"):
			draw_line(Vector2(x, y), Vector2(x + float(spec.wind) * 0.03 * u, y + float(spec.line) * u * lerpf(0.7, 1.3, c)), tone, size)
		else:
			draw_texture_rect(_dot, Rect2(x - size, y - size, size * 2.0, size * 2.0), false, tone)
