## What happens on the first screen, on top of its painted picture; nobody fights there: fog drifts, bats cross the moon,
## leaves blow past, fireflies wander, lightning strikes over the mountain, the logo beats and burns, embers fly. Lies in the coordinates of the
## picture (1560 x 720). Numbers: TITLE in assets/data/living.json.
extends Node2D

const Living := preload("res://src/living_picture.gd")
const LOGO := "res://assets/ui/title_logo.webp"
const GLOW := "res://assets/ui/title_glow.png"
const BLAZE := preload("res://assets/shaders/button_fire.gdshader")
const FIRE := preload("res://assets/shaders/title_logo.gdshader")

signal heard(what: String)            # "thunder" or "shot"

var button := Rect2()                 # the big button of the screen, in picture px: it burns
var thrift := 0.0                     # 0 everything, 1 the least (weak phones)
var cfg := {}
var clock := 0.0
var _rng := RandomNumberGenerator.new()
var _bolt := PackedVector2Array()
var _bolt_t := 9.0
var _storm := 2.5                     # until the next lightning
var _embers: Array = []
var _light: Node2D                    # everything that shines
var _logo: Sprite2D
var _fire: Sprite2D
var _fire_mat: ShaderMaterial
var _hearth: Polygon2D                # the fire round the button
var _hearth_mat: ShaderMaterial
var _lit := Rect2()                   # the button it is laid round


## `numbers`: the "scene" of the title in living.json.
func setup(numbers: Dictionary) -> void:
	cfg = numbers
	_rng.seed = 7
	_light = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	add_child(_light)
	var at := Vector2(cfg.logo[0], cfg.logo[1])
	_logo = Sprite2D.new()
	_logo.texture = load(LOGO)
	_logo.position = at + _logo.texture.get_size() * 0.5 / float(cfg.fine)
	add_child(_logo)
	_fire = Sprite2D.new()
	_fire.texture = _logo.texture
	_fire_mat = ShaderMaterial.new()
	_fire_mat.shader = FIRE
	_fire.material = _fire_mat
	_logo.add_child(_fire)
	_hearth_mat = ShaderMaterial.new()
	_hearth_mat.shader = BLAZE
	_hearth = Polygon2D.new()
	_hearth.material = _hearth_mat
	_hearth.texture = Living.soft_dot()                      # only so that the UV is handed over
	_hearth.uv = PackedVector2Array([Vector2.ZERO, Vector2(1, 0) * _hearth.texture.get_size(), _hearth.texture.get_size(), Vector2(0, 1) * _hearth.texture.get_size()])
	add_child(_hearth)
	for i in range(int(cfg.embers)):
		_embers.append([_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()])


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	dt = minf(dt, 0.05)
	clock += dt
	_bolt_t += dt
	_storm -= dt
	if _storm < 0.0:
		_storm = _rng.randf_range(cfg.storm[0], cfg.storm[1])
		_strike()
	var beat := _heart()
	_logo.scale = Vector2.ONE * (1.0 + 0.022 * beat) / float(cfg.fine)      # the letters and their town are one piece
	_logo.rotation = 0.004 * sin(clock * 0.9)
	_fire_mat.set_shader_parameter("t", clock)
	if _lit != button:
		_lit = button
		var r := button.grow_individual(120, 150, 120, 70)
		var c := button.get_center()                     # the same room on both sides of the middle
		var half := Vector2(r.size.x * 0.5, c.y - r.position.y)
		_hearth.polygon = PackedVector2Array([c - half, c + Vector2(half.x, -half.y), c + half, c + Vector2(-half.x, half.y)])
		_hearth_mat.set_shader_parameter("size", half * 2.0)
		_hearth_mat.set_shader_parameter("box", button.size * 0.5)
	_hearth_mat.set_shader_parameter("t", clock)
	_fire_mat.set_shader_parameter("beat", beat)
	queue_redraw()
	_light.queue_redraw()


## Two beats of a heart and a rest, 0..1.
func _heart() -> float:
	var u := fposmod(clock, 1.5)
	return exp(-pow((u - 0.15) * 11.0, 2.0)) + 0.6 * exp(-pow((u - 0.42) * 11.0, 2.0))


func _strike() -> void:
	_bolt_t = 0.0
	_bolt.clear()
	var g: Array = cfg.bolts[_rng.randi() % cfg.bolts.size()]
	var from := Vector2(g[0], g[1])
	var to := Vector2(g[2], g[3])
	for i in range(11):
		var u := i / 10.0
		_bolt.append(from.lerp(to, u) + Vector2(_rng.randf_range(-24, 24) * sin(u * PI), 0))
	heard.emit("thunder")


## Fog, bats before the moon and leaves in the wind.
func _draw() -> void:
	var fog := Color(cfg.fog[0])
	for i in range(int(cfg.fog[2]) - int(3.0 * thrift)):
		var u := fposmod(clock * (0.010 + 0.004 * (i % 3)) + i * 0.137, 1.0)
		_soft(self, Vector2(-200.0 + 1960.0 * u, 428.0 + 9.0 * sin(clock * 0.5 + i * 2.0)), Vector2(230, 46), Color(fog, float(cfg.fog[1]) * sin(u * PI)), Living.puff())
	for i in range(int(cfg.fog[2]) - int(3.0 * thrift)):
		var u := fposmod(clock * (0.018 + 0.006 * (i % 3)) + i * 0.171, 1.0)
		_soft(self, Vector2(1800.0 - 2040.0 * u, 575.0 + 30.0 * (i % 3) + 12.0 * sin(clock * 0.6 + i)), Vector2(300, 60), Color(fog, float(cfg.fog[1]) * 0.8 * sin(u * PI)), Living.puff())
	for i in range(int(cfg.bats)):                         # a flock crosses the moon, then the sky is empty for a while
		var u := fposmod(clock * 0.045 + 0.55, 1.0) * 1.9 - 0.1 * float(i % 4) - 0.02 * i
		if u < 0.0 or u > 1.0:
			continue
		var w := (0.7 + 0.12 * (i * 7 % 5)) * (1.25 - 0.55 * u)
		var at := Vector2(1640.0 - 1050.0 * u, 60.0 + 26.0 * (i * 5 % 7) + 34.0 * sin(u * 7.0 + i * 1.9))
		var flap := sin(clock * (13.0 + i % 3) + i * 1.3)
		for s in [-1.0, 1.0]:
			var top := at + Vector2(s * 13.0, -9.0 * flap - 3.0) * w      # a wing: two pieces, whatever way it is folded
			var low := at + Vector2(s * 9.0, 5.0 - 2.0 * flap) * w
			for piece in [[at + Vector2(0, -3) * w, top, low, at + Vector2(0, 7) * w], [top, at + Vector2(s * 27.0, -15.0 * flap + 3.0) * w, at + Vector2(s * 18.0, 4.0 - 5.0 * flap) * w, low]]:
				draw_primitive(PackedVector2Array(piece), PackedColorArray([Color(0.05, 0.03, 0.1)]), PackedVector2Array())
	for i in range(int(float(cfg.leaves) * (1.0 - 0.6 * thrift))):
		var u := fposmod(clock * (0.07 + 0.02 * (i % 4)) + i * 0.217, 1.0)
		var at := Vector2(1680.0 - 1840.0 * u, 250.0 + 63.0 * (i * 5 % 8) + 60.0 * sin(u * 8.0 + i * 2.1))
		var size := 6.0 + 2.2 * (i * 3 % 4)
		draw_set_transform(at, clock * (1.2 + 0.4 * (i % 3)) + i, Vector2(1.0, 0.35 + 0.65 * absf(sin(clock * 2.3 + i))))
		var tone := Color(0.55, 0.2, 0.1, sin(u * PI)) if i % 2 == 0 else Color(0.66, 0.36, 0.1, sin(u * PI))
		draw_colored_polygon(PackedVector2Array([Vector2(-1.3, 0) * size, Vector2(-0.7, -0.45) * size, Vector2(0.0, -0.55) * size, Vector2(0.7, -0.35) * size, Vector2(1.4, 0) * size, Vector2(0.7, 0.35) * size, Vector2(0.0, 0.55) * size, Vector2(-0.7, 0.45) * size]), tone)
		draw_line(Vector2(-2.0, 0) * size, Vector2(1.1, 0) * size, tone.darkened(0.45), 1.6)
	draw_set_transform(Vector2.ZERO)


## All that shines: the moon, the crown on the mountain, the logo's halo, lightning, shots, embers.
func _draw_light() -> void:
	var beat := _heart()
	var on := _light
	var moon := Vector2(cfg.moon[0], cfg.moon[1])
	_soft(on, moon, Vector2.ONE * (float(cfg.moon[2]) * (1.0 + 0.05 * sin(clock * 0.8))), Color(0.25, 0.75, 0.85, 0.42))
	if thrift < 0.9:
		for i in range(7):                             # its rays
			var an := 1.55 + i * 0.24 + 0.05 * sin(clock * 0.21 + i * 1.7)
			var v := 0.055 * (0.6 + 0.4 * sin(clock * 0.6 + i * 2.3))
			_ray(on, moon, an, 0.045 + 0.02 * (i % 3), 95.0, 760.0, Color(0.45, 0.95, 1.0, v))
	var king := Vector2(cfg.king[0], cfg.king[1])
	var rage := clampf(1.0 - _bolt_t / 1.1, 0.0, 1.0)
	_soft(on, king, Vector2(300, 150) * (1.0 + 0.10 * sin(clock * 1.3)), Color(1.0, 0.12, 0.25, 0.34 + 0.14 * sin(clock * 1.3) + 0.4 * rage))
	for i in range(9):
		_ray(on, king + Vector2(0, 40), PI + (i + 0.5) * PI / 9.0 + 0.06 * sin(clock * 0.3 + i), 0.06, 60.0, 330.0, Color(1.0, 0.15, 0.3, (0.05 + 0.03 * sin(clock * 0.9 + i * 1.9)) * (1.0 + 1.5 * rage)))
	for s in [-1.0, 1.0]:
		var c := king + Vector2(s * float(cfg.king[2]), float(cfg.king[3]))
		_soft(on, c, Vector2.ONE * (10.0 + 14.0 * rage + 2.0 * sin(clock * 5.0)), Color(1.0, 0.25, 0.2, 0.9))
		_soft(on, c, Vector2(4.5, 3.0) * (1.0 + rage), Color(1, 0.9, 0.8, 1.0))
	# the halo of the logo
	var tex: Texture2D = _halo_pic()
	var sz := tex.get_size() * 4.0 * (1.0 + 0.025 * beat)
	on.draw_texture_rect(tex, Rect2(_logo.position - sz * 0.5, sz), false, Color(1.0, 0.10, 0.22, 0.42 + 0.38 * beat + 0.10 * sin(clock * 2.0)))
	if _bolt_t < 0.55:
		var v := (1.0 - _bolt_t / 0.55) * (0.35 if _bolt_t > 0.09 and _bolt_t < 0.16 else 1.0)
		on.draw_rect(Rect2(-800, -200, 3200, 1100), Color(0.45, 0.35, 0.75, 0.30 * v))
		if _bolt_t < 0.3 and _bolt.size() > 1:
			on.draw_polyline(_bolt, Color(0.6, 0.45, 1.0, 0.5 * v), 13.0)
			on.draw_polyline(_bolt, Color(0.95, 0.9, 1.0, v), 4.0)
			_soft(on, _bolt[0], Vector2(170, 120), Color(0.7, 0.55, 1.0, 0.7 * v))
	for i in range(int(float(cfg.flies) * (1.0 - 0.6 * thrift))):          # fireflies over the graves
		var c := Vector2(520.0 + 1000.0 * fposmod(i * 0.377, 1.0) + 60.0 * sin(clock * 0.37 + i * 1.7), 400.0 + 130.0 * fposmod(i * 0.619, 1.0) + 34.0 * sin(clock * 0.53 + i * 2.9))
		var v := pow(maxf(0.0, sin(clock * 1.1 + i * 1.31)), 2.0)
		_soft(on, c, Vector2.ONE * 19.0, Color(0.3, 1.0, 0.45, 0.5 * v))
		_soft(on, c, Vector2.ONE * 4.0, Color(0.9, 1.0, 0.7, v))
	# embers: the far ones small and slow, a few big blurred ones right before the eyes
	for i in range(int(_embers.size() * (1.0 - 0.6 * thrift))):
		var p: Array = _embers[i]
		var near: bool = i % 9 == 0
		var u := fposmod(clock * (0.05 + 0.09 * p[1]) * (1.6 if near else 1.0) + p[3], 1.0)
		var at := Vector2(fposmod(p[0] * 1700.0 + 90.0 * sin(clock * 0.5 + p[2] * 9.0) + u * 160.0, 1700.0) - 70.0, 760.0 - u * (820.0 if near else 640.0))
		var v := sin(u * PI) * (0.65 + 0.35 * sin(clock * (4.0 + 5.0 * p[1]) + p[2] * 30.0))
		_soft(on, at, Vector2.ONE * (26.0 + 34.0 * p[2] if near else 7.0 + 8.0 * p[2]), Color(1.0, 0.42 + 0.3 * p[1], 0.12, (0.34 if near else 1.0) * v))
		if not near and i % 3 == 0:                    # with a white-hot heart
			_soft(on, at, Vector2.ONE * 3.5, Color(1.0, 0.9, 0.6, v))


var _halo: Texture2D

func _halo_pic() -> Texture2D:
	if _halo == null:
		_halo = load(GLOW)
	return _halo


func _soft(on: Node2D, c: Vector2, r: Vector2, col: Color, tex: Texture2D = null) -> void:
	on.draw_texture_rect(tex if tex != null else Living.soft_dot(), Rect2(c - r, r * 2.0), false, col)


## A beam of light that fades with the distance.
func _ray(on: Node2D, c: Vector2, an: float, half: float, near: float, far: float, col: Color) -> void:
	var a := Vector2.from_angle(an - half)
	var b := Vector2.from_angle(an + half)
	var no := Color(col, 0.0)
	on.draw_polygon(PackedVector2Array([c + a * near, c + b * near, c + b * far, c + a * far]), PackedColorArray([col, col, no, no]))
