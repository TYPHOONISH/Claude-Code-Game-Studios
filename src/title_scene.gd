## What happens on the first screen, on top of its painted picture: the dead come out of the fog and the hunter shoots
## them down, lightning strikes over the mountain, the logo beats and burns, embers fly. Lies in the coordinates of the
## picture (1560 x 720). Numbers: TITLE in assets/data/living.json.
extends Node2D

const EnemyCast := preload("res://src/enemy_cast.gd")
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
var _dead: Array = []                 # who is on the road: {kind, x, y, at, hp, fall, step}
var _next := 0.4
var _line := 0
var _kind := 0
var _aim := 1.6                       # until the next burst
var _burst := 0                       # shots left in it
var _flash := 0.0                     # of the muzzle
var _tracers: Array = []              # [from, to, age]
var _bits: Array = []                 # [at, speed, age, life, size, colour]
var _bolt := PackedVector2Array()
var _bolt_t := 9.0
var _storm := 2.5                     # until the next lightning
var _embers: Array = []
var _light: Node2D                    # everything that shines
var _logo: Sprite2D
var _fire: Sprite2D
var _fire_mat: ShaderMaterial
var _sheets := {}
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
	_logo.position = at + _logo.texture.get_size() * 0.5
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


## The pictures of the dead come one by one while the screen is already alive.
func _fetch() -> void:
	if clock > 0.5 + 0.4 * _sheets.size():
		var k: String = cfg.dead[_sheets.size()]
		_sheets[k] = load(EnemyCast.file(k, "walk"))


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_sheets.clear()                          # their pictures are heavy: the phone needs the room elsewhere
		_dead.clear()
		return
	dt = minf(dt, 0.05)
	clock += dt
	if _sheets.size() < cfg.dead.size():
		_fetch()
	_walk(dt)
	_shoot(dt)
	_bolt_t += dt
	_storm -= dt
	if _storm < 0.0:
		_storm = _rng.randf_range(cfg.storm[0], cfg.storm[1])
		_strike()
	for b in _bits:
		b[1].y += b[6] * dt
		b[0] += b[1] * dt
		b[2] += dt
	_bits = _bits.filter(func(b: Array) -> bool: return b[2] < b[3])
	for s in _tracers:
		s[2] += dt
	_tracers = _tracers.filter(func(s: Array) -> bool: return s[2] < 0.12)
	_flash = maxf(0.0, _flash - dt * 9.0)
	var beat := _heart()
	_logo.scale = Vector2.ONE * (1.004 + 0.016 * beat)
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


func _tall(y: float) -> float:
	return float(cfg.tall[0]) + (y - float(cfg.road[0])) * float(cfg.tall[1])


func _walk(dt: float) -> void:
	_next -= dt
	var most := int(cfg.crowd) - int(round(2.0 * thrift))
	if _next < 0.0 and not _sheets.is_empty() and _dead.size() < most:
		_next = _rng.randf_range(0.5, 1.4)
		_line = (_line + 2) % 5                        # five tracks from far to near, never the same twice in a row
		var y := lerpf(cfg.road[0], cfg.road[1], (_line + _rng.randf() * 0.6) / 4.6)
		_kind = (_kind + _rng.randi_range(1, 2)) % _sheets.size()
		_dead.append({"kind": _sheets.keys()[_kind], "x": _rng.randf_range(cfg.from[0], cfg.from[1]) + (y - float(cfg.road[0])) * 0.9, "y": y, "age": 0.0, "hp": _rng.randi_range(2, 3), "fall": -1.0, "hit": 0.0, "step": _rng.randf() * 8.0, "pace": _rng.randf_range(0.8, 1.25)})
		for i in range(6):
			_puff(Vector2(_dead.back().x, y), Color(0.55, 0.35, 0.95, 0.5))
	for e in _dead:
		e.age += dt
		e.hit = maxf(0.0, e.hit - dt * 6.0)
		if e.fall >= 0.0:
			e.fall += dt
		elif e.age > 0.9:
			var v: float = float(cfg.pace) * e.pace * _tall(e.y) / 150.0
			for o in _dead:                             # nobody treads on the heels of the one in front
				if o != e and o.fall < 0.0 and o.x < e.x and e.x - o.x < 95.0 and absf(o.y - e.y) < 40.0:
					v *= 0.35
			e.x -= v * dt * (1.0 - 0.8 * e.hit)
			e.y += v * dt * 0.10
			e.step += dt * 9.0 * e.pace * (1.0 - e.hit)
	_dead = _dead.filter(func(e: Dictionary) -> bool: return e.fall < 1.1 and e.x > float(cfg.near) - 60.0)
	_dead.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y)


## The nearest of those who stand, the hunter's next target; empty when nobody is near.
func _target() -> Dictionary:
	var best := {}
	for e in _dead:
		if e.fall < 0.0 and e.age > 1.2 and (best.is_empty() or e.x < best.x):
			best = e
	return best


func _shoot(dt: float) -> void:
	_aim -= dt
	if _aim > 0.0:
		return
	var e := _target()
	if e.is_empty():
		_aim = 0.4
		_burst = 0
		return
	if _burst <= 0:
		_burst = _rng.randi_range(3, 5)
	_burst -= 1
	_aim = 0.11 if _burst > 0 else _rng.randf_range(cfg.rest[0], cfg.rest[1])
	var from := Vector2(cfg.muzzle[0], cfg.muzzle[1])
	var h := _tall(e.y)
	var to := Vector2(e.x + _rng.randf_range(-8, 8), e.y - h * _rng.randf_range(0.45, 0.8))
	_flash = 1.0
	_tracers.append([from, to, 0.0])
	heard.emit("shot")
	e.hit = 1.0
	e.x += 5.0
	e.hp -= 1
	for i in range(7):
		var a := _rng.randf_range(-0.9, 0.9)
		_bits.append([to, Vector2(cos(a), sin(a) - 0.3) * _rng.randf_range(90, 330), 0.0, _rng.randf_range(0.25, 0.5), _rng.randf_range(5, 11), Color(1.0, _rng.randf_range(0.35, 0.8), 0.2), 500.0])
	_bits.append([from + Vector2(-60, -6), Vector2(_rng.randf_range(-90, -40), -210), 0.0, 0.55, 7.0, Color(1.0, 0.8, 0.3), 900.0])
	if e.hp <= 0:
		e.fall = 0.0
		_burst = 0
		_aim = _rng.randf_range(cfg.rest[0], cfg.rest[1])
		for i in range(int(16.0 - 8.0 * thrift)):
			_bits.append([Vector2(e.x + _rng.randf_range(-24, 24), e.y - h * _rng.randf()), Vector2(_rng.randf_range(-40, 90), _rng.randf_range(-150, -30)), -_rng.randf() * 0.4, _rng.randf_range(0.7, 1.4), _rng.randf_range(6, 15), Color(0.75, 0.3, 1.0) if i % 3 > 0 else Color(1.0, 0.35, 0.5), -40.0])


func _puff(at: Vector2, col: Color) -> void:
	_bits.append([at + Vector2(_rng.randf_range(-30, 30), 0), Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-90, -20)), 0.0, _rng.randf_range(0.5, 1.0), _rng.randf_range(14, 30), col, 20.0])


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


## The dead with their shadows, and the fog between them and in front.
func _draw() -> void:
	var fog := Color(cfg.fog[0])
	for i in range(int(cfg.fog[2]) - int(3.0 * thrift)):
		var u := fposmod(clock * (0.010 + 0.004 * (i % 3)) + i * 0.137, 1.0)
		_soft(self, Vector2(-200.0 + 1960.0 * u, 428.0 + 9.0 * sin(clock * 0.5 + i * 2.0)), Vector2(230, 46), Color(fog, float(cfg.fog[1]) * sin(u * PI)), Living.puff())
	for e in _dead:
		var d: Dictionary = EnemyCast.data()[e.kind]
		var f: Dictionary = d.walk[int(e.step) % d.walk.size()]
		var h := _tall(e.y)
		var k := h / float(d.tall)
		var up := clampf(e.age / 0.9, 0.0, 1.0)                    # climbs out of the fog
		var a := up
		var turn := 0.0
		var foot := Vector2(e.x, e.y)
		if e.fall >= 0.0:
			var u: float = clampf(e.fall / 0.42, 0.0, 1.0)
			turn = u * u * 1.45
			foot.x += 26.0 * u
			a = 1.0 - smoothstep(0.55, 1.05, e.fall)
		_soft(self, foot, Vector2(h * 0.36, h * 0.07), Color(0, 0, 0, 0.55 * a), Living.puff())
		var far := 1.0 - clampf((e.y - float(cfg.road[0])) / (float(cfg.road[1]) - float(cfg.road[0])), 0.0, 1.0)
		var col := Color(0.80, 0.78, 0.95).lerp(Color.WHITE, 1.0 - 0.75 * far)
		col = col.lerp(Color(2.2, 1.5, 1.3), e.hit * 0.6)
		var src := Rect2(f.rect[0], f.rect[1], f.rect[2], f.rect[3])
		draw_set_transform_matrix(Transform2D(turn, foot + Vector2(0, 14.0 * (1.0 - up))) * Transform2D(0.0, Vector2(-k, k), 0.0, Vector2.ZERO))
		draw_texture_rect_region(_sheets[e.kind], Rect2(-Vector2(f.at[0], f.at[1]), src.size), src, Color(col, a))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in range(int(cfg.fog[2]) - int(3.0 * thrift)):
		var u := fposmod(clock * (0.018 + 0.006 * (i % 3)) + i * 0.171, 1.0)
		_soft(self, Vector2(1800.0 - 2040.0 * u, 575.0 + 30.0 * (i % 3) + 12.0 * sin(clock * 0.6 + i)), Vector2(300, 60), Color(fog, float(cfg.fog[1]) * 0.8 * sin(u * PI)), Living.puff())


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
	# the shot
	if _flash > 0.0:
		var m := Vector2(cfg.muzzle[0], cfg.muzzle[1])
		_soft(on, m, Vector2.ONE * 150.0 * _flash, Color(1.0, 0.55, 0.15, 0.55))
		for i in range(5):
			_ray(on, m, 0.25 + (i - 2) * 0.42, 0.15, 0.0, (74.0 - 16.0 * absi(i - 2)) * _flash, Color(1.0, 0.8, 0.35, 0.95))
		_soft(on, m, Vector2.ONE * 22.0 * _flash, Color(1, 1, 0.9, 1.0))
		_soft(on, m + Vector2(-130, -60), Vector2(130, 240), Color(1.0, 0.5, 0.15, 0.20 * _flash))
	for s in _tracers:
		var u: float = s[2] / 0.12
		var from: Vector2 = s[0].lerp(s[1], clampf(u * 1.4 - 0.4, 0.0, 1.0))
		var to: Vector2 = s[0].lerp(s[1], clampf(u * 2.2, 0.0, 1.0))
		on.draw_line(from, to, Color(1.0, 0.6, 0.2, 0.5), 9.0)
		on.draw_line(from, to, Color(1.0, 0.95, 0.7, 0.95), 3.0)
	for b in _bits:
		if b[2] >= 0.0:
			var u: float = b[2] / b[3]
			_soft(on, b[0], Vector2.ONE * float(b[4]) * (1.0 - 0.5 * u), Color(b[5], b[5].a * (1.0 - u)))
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
