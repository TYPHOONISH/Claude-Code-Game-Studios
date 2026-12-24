## A painted background brought to life: the picture itself bends and glows in a shader
## (assets/shaders/living.gdshader), and small inhabitants are drawn on top of it.
## Everything is described per picture in assets/data/living.json, in picture pixels.
## Move and scale this node to place the picture; call startle() when something loud happens.
extends Node2D

signal heard(what: String)    # an inhabitant made a noise: train, crow, bats

const SHADER := preload("res://assets/shaders/living.gdshader")
const DIR := "res://assets/backgrounds/live/"

static var _spec := {}
static var _dot: GradientTexture2D
static var _puff: GradientTexture2D
static var _disc: ImageTexture

var cfg := {}
var size := Vector2.ZERO
var wide := 0.0                # how far actors roam: the picture plus its mirrored run-on, picture px
var clock := 0.0
var rumble := 0.0             # 0..1 while the ghost train goes by (the game may shake a little)
var view := Rect2()           # visible part of the picture, picture px; set by the owner
var _pic: Polygon2D
var _mat: ShaderMaterial
var _glow: Node2D             # additive layer
var _glow2: Node2D            # the same lights over the mirrored run-on
var _lamps := PackedFloat32Array()
var _a: Array = []            # actors with their running state
var _rng := RandomNumberGenerator.new()
var _fear := 0.0


## The settings of every picture (assets/data/living.json).
static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/living.json"))
	return _spec


## The light over the whole picture.
func light(tone: Color) -> void:
	_mat.set_shader_parameter("tint", Vector3(tone.r, tone.g, tone.b))
	for g in [_glow, _glow2]:
		if g != null:
			g.modulate = tone


## A white dot that fades to nothing; shared by every soft effect in the game.
static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = _radial([0.0, 0.35, 1.0], [1.0, 0.45, 0.0])
	return _dot


## A filled circle that joins the engine's batches: draw_circle() uploads a new mesh every time.
static func spot(on: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if _disc == null:
		var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in range(128):
			for x in range(128):
				im.set_pixel(x, y, Color(1, 1, 1, clampf(63.0 - Vector2(x - 63.5, y - 63.5).length(), 0.0, 1.0)))
		im.generate_mipmaps()
		_disc = ImageTexture.create_from_image(im)
	r *= 64.0 / 62.5
	on.draw_texture_rect(_disc, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static func puff() -> GradientTexture2D:
	if _puff == null:
		_puff = _radial([0.0, 0.55, 1.0], [0.9, 0.55, 0.0])
	return _puff


static func _radial(at: Array, alpha: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(at)
	var c := PackedColorArray()
	for x in alpha:
		c.append(Color(1, 1, 1, x))
	g.colors = c
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


## Shows the picture `key` of living.json. `side` px of mirrored picture are added left and right.
func setup(key: String, side := 0.0) -> void:
	cfg = spec()[key]
	var tex: Texture2D = load(cfg.file)
	size = tex.get_size() if not cfg.has("size") else Vector2(cfg.size[0], cfg.size[1])   # sharper files keep the old coordinates
	wide = size.x
	view = Rect2(Vector2.ZERO, size)
	_rng.seed = hash(key)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("map_a", load(DIR + key + "_a.png"))
	_mat.set_shader_parameter("map_b", load(DIR + key + "_b.png"))
	_mat.set_shader_parameter("size", size)
	_pic = Polygon2D.new()
	_pic.texture = tex
	_pic.material = _mat
	_pic.show_behind_parent = true
	add_child(_pic)
	set_side(side)
	var sp: Array = cfg.get("spin", [0, 0, 0, 0])
	_mat.set_shader_parameter("spin", Vector4(sp[0], sp[1], sp[2], sp[3]))
	var sh := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
	for i in range(mini(2, cfg.get("shine", []).size())):
		var r: Array = cfg.shine[i]
		sh[i] = Vector4(r[0], r[1], r[2], r[3])
	_mat.set_shader_parameter("shine", sh)
	var mc := PackedVector4Array()
	for m in cfg.get("movers", []):
		mc.append(Vector4(m.c[0], m.c[1], m.c[2], m.c[3]))
	_mat.set_shader_parameter("movers", mc.size())
	mc.resize(12)
	_mat.set_shader_parameter("mover_c", mc)
	_lamps.resize(16)
	_lamps.fill(1.0)
	_glow = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow.bind(_glow))
	add_child(_glow)
	for d in cfg.get("actors", []):
		_a.append(_make_actor(d))


## Widens the picture by `side` mirrored, darkened px on both edges (very wide phones).
## `over`: the same above and below, on squarish screens.
func set_side(side: float, over := 0.0) -> void:
	_pic.polygon = PackedVector2Array([Vector2(-side, -over), Vector2(size.x + side, -over), Vector2(size.x + side, size.y + over), Vector2(-side, size.y + over)])
	var fine := _pic.texture.get_size() / size
	_pic.uv = _pic.polygon * Transform2D(0.0, fine, 0.0, Vector2.ZERO)
	_mat.set_shader_parameter("sides", 1.0 if side > 0.0 else 0.6 if over > 0.0 else 0.0)


## Continues the picture to the right with its lit mirror image, `more` px long (long arenas).
func run_on(more: float) -> void:
	set_side(maxf(more, 0.0))
	if more <= 0.0:
		return
	_mat.set_shader_parameter("sides", 2.0)
	wide = size.x + more
	_glow2 = Node2D.new()
	_glow2.material = _glow.material
	_glow2.position.x = size.x * 2.0
	_glow2.scale.x = -1.0
	_glow2.draw.connect(_draw_glow.bind(_glow2))
	add_child(_glow2)


## Something loud happened: crows take off, rats run, eyes close.
func startle() -> void:
	_fear = 2.5


func _make_actor(d: Dictionary) -> Dictionary:
	var a := {"d": d, "k": d.kind, "t": _rng.randf() * float(d.get("every", 1.0)), "p": []}
	var n: int = int(d.get("n", 0))
	for i in range(n):
		a.p.append([_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()])
	if d.has("color"):
		a.c = Color(String(d.color))
	return a


## Brightness of a lamp of this kind at this moment, 1 = as painted.
func _lamp(kind: String, i: int) -> float:
	var s := float(i) * 7.31
	match kind:
		"neon":
			return 0.97 + 0.05 * sin(clock * 31.0 + s) - (0.55 if _blink(clock * 11.0, s, 0.985) else 0.0)
		"hum":
			return 0.98 + 0.03 * sin(clock * 23.0 + s)
		"broken":
			var fit := sin(clock * 0.7 + s) > 0.55
			return (0.35 if _blink(clock * 14.0, s, 0.5) else 1.05) if fit else 1.0 + 0.03 * sin(clock * 27.0)
		"candle":
			return 1.0 + 0.12 * sin(clock * 7.0 + s) + 0.09 * sin(clock * 12.7 + s * 2.0) + 0.06 * sin(clock * 23.0 + s)
		"fire":
			return 1.05 + 0.16 * sin(clock * 9.0 + s) + 0.13 * sin(clock * 16.3) + 0.08 * sin(clock * 29.0)
		"siren_a":
			return 0.45 + 1.0 * pow(maxf(0.0, sin(clock * 6.0)), 2.0)
		"siren_b":
			return 0.45 + 1.0 * pow(maxf(0.0, -sin(clock * 6.0)), 2.0)
		"screen":
			return 1.0 + 0.25 * sin(clock * 3.0 + s) - (0.5 if _blink(clock * 6.0, s, 0.9) else 0.0)
	return 1.0 + 0.12 * sin(clock * 0.9 + s)


func _blink(x: float, s: float, over: float) -> bool:
	return absf(fmod(sin(floor(x) * 12.9898 + s) * 43758.5453, 1.0)) > over


func _process(dt: float) -> void:
	if cfg.is_empty() or not is_visible_in_tree():
		return
	clock += dt
	_fear = maxf(0.0, _fear - dt)
	var lamps: Array = cfg.get("lamps", [])
	for i in range(lamps.size()):
		_lamps[i] = _lamp(lamps[i].kind, i)
	_mat.set_shader_parameter("lamp", _lamps)
	_mat.set_shader_parameter("t", clock)
	_mat.set_shader_parameter("gust", pow(maxf(0.0, sin(clock * 0.37)), 4.0))
	var mo := PackedVector2Array()
	for m in cfg.get("movers", []):
		var an: float = TAU * (clock * float(m.hz) + float(m.ph))
		mo.append(Vector2(float(m.amp[0]) * sin(an), float(m.amp[1]) * sin(an + 0.7)))
	mo.resize(12)
	_mat.set_shader_parameter("mover_o", mo)
	rumble = 0.0
	for a in _a:
		a.t += dt
		_step(a, dt)
	queue_redraw()
	_glow.queue_redraw()
	if _glow2 != null:
		_glow2.queue_redraw()


## Picks the next time a rare actor shows up.
func _again(a: Dictionary) -> void:
	a.t = -float(a.d.every) * _rng.randf_range(0.6, 1.5)


func _step(a: Dictionary, dt: float) -> void:
	match a.k:
		"tunnel":
			if a.t > 0.0:
				if a.t - dt <= 0.0:
					heard.emit("train")
				rumble = sin(clampf(a.t / 3.2, 0.0, 1.0) * PI)
			if a.t > 3.2:
				_again(a)
		"bats":
			if a.t > 0.0 and a.p.is_empty():
				heard.emit("bats")
				var dir := 1.0 if _rng.randf() < 0.5 else -1.0
				var y := _rng.randf_range(a.d.y[0], a.d.y[1])
				for i in range(_rng.randi_range(2, 6)):
					a.p.append([(-60.0 if dir > 0.0 else wide + 60.0) - dir * _rng.randf() * 240.0, y + _rng.randf_range(-45, 45), dir * _rng.randf_range(150, 230), _rng.randf() * 9.0])
			var gone := true
			for b in a.p:
				b[0] += b[2] * dt
				gone = gone and (b[0] < -90.0 or b[0] > wide + 90.0) and (b[0] - wide * 0.5) * b[2] > 0.0
			if gone and not a.p.is_empty():
				a.p.clear()
				_again(a)
		"rat":
			if a.t > 0.0 and a.p.is_empty():
				var right := _rng.randf() < 0.5
				a.p.append([-50.0 if right else wide + 50.0, 1.0 if right else -1.0, 0.0])
			if not a.p.is_empty():
				var r: Array = a.p[0]
				var stop := fmod(clock, 3.1) < 0.7 and _fear <= 0.0
				r[2] = lerpf(r[2], 0.0 if stop else (430.0 if _fear > 0.0 else 250.0), minf(1.0, dt * 9.0))
				r[0] += r[1] * r[2] * dt
				if r[0] < -60.0 or r[0] > wide + 60.0:
					a.p.clear()
					_again(a)
		"crow":
			# state: 0 sitting, 1 away (flying off), 2 coming back
			if a.p.is_empty():
				a.p = [0, 0.0, 1.0 if _rng.randf() < 0.5 else -1.0]
			if a.p[0] == 0 and _fear > 0.0 and _rng.randf() < dt * 6.0:
				heard.emit("crow")
				a.p = [1, 0.0, 1.0 if _rng.randf() < 0.5 else -1.0]
			elif a.p[0] > 0:
				a.p[1] += dt
				if a.p[0] == 1 and a.p[1] > 12.0 and _fear <= 0.0:
					a.p = [2, 0.0, a.p[2]]
				elif a.p[0] == 2 and a.p[1] > 1.8:
					a.p = [0, 0.0, a.p[2]]
		"eyes":
			if a.t > float(a.d.every):
				a.t = -_rng.randf_range(1.5, 4.0)
		"shade":
			if a.t > 4.5:
				_again(a)
		"drips":
			if a.t > float(a.d.every) + 1.2:
				a.t = _rng.randf() * 0.5
		"sparks":
			if a.t > 0.0 and a.p.is_empty():
				for i in range(12):
					a.p.append([Vector2(a.d.x, a.d.y), Vector2(_rng.randf_range(-130, 130), _rng.randf_range(-170, 30))])
			for s in a.p:
				s[1].y += 620.0 * dt
				s[0] += s[1] * dt
			if a.t > 0.7:
				a.p.clear()
				_again(a)


func _blob(at: Node2D, c: Vector2, r: Vector2, col: Color, tex: Texture2D = null) -> void:
	at.draw_texture_rect(tex if tex != null else soft_dot(), Rect2(c - r, r * 2.0), false, col)


## Solid shapes: silhouettes, fog, leaves, drops.
func _draw() -> void:
	for a in _a:
		var d: Dictionary = a.d
		match a.k:
			"fog":
				for p in a.p:
					var w: float = 260.0 + 220.0 * p[2]
					var x: float = fposmod(p[0] * (wide + w * 2.0) + clock * (9.0 + 14.0 * p[3]), wide + w * 2.0) - w
					var y: float = float(d.y) + (p[1] - 0.5) * float(d.h) + 8.0 * sin(clock * 0.4 + p[3] * 9.0)
					_blob(self, Vector2(x, y), Vector2(w, float(d.h) * (0.5 + 0.35 * p[2])), Color(a.c, float(d.a) * (0.8 + 0.2 * sin(clock * 0.6 + p[2] * 9.0))), puff())
			"leaves":
				for p in a.p:
					var life: float = 9.0 + 6.0 * p[2]
					var u: float = fposmod(clock / life + p[3], 1.0)
					var pos := Vector2(fposmod(p[0] * wide + u * 420.0 + 40.0 * sin(clock * 1.6 + p[2] * 9.0), wide), -20.0 + u * size.y * 0.84)
					var turn: float = clock * (1.2 + p[1] * 2.0) + p[2] * 9.0
					draw_set_transform(pos, turn, Vector2(1.0, 0.3 + 0.7 * absf(sin(turn * 1.7))) * (0.7 + 0.6 * p[1]))
					draw_colored_polygon(PackedVector2Array([Vector2(-9, 0), Vector2(-2, -5), Vector2(9, 0), Vector2(-2, 5)]), Color((a.c as Color).darkened(p[2] * 0.4), clampf((1.0 - u) * 6.0, 0.0, 1.0)))
				draw_set_transform(Vector2.ZERO)
			"smoke":
				for p in a.p:
					var u: float = fposmod(clock * 0.16 + p[3], 1.0)
					var pos := Vector2(float(d.x) + (p[0] - 0.5) * 26.0 + u * u * 90.0, float(d.y) - u * float(d.h))
					_blob(self, pos, Vector2.ONE * (18.0 + 62.0 * u), Color(0.12, 0.08, 0.14, 0.34 * sin(u * PI)), puff())
			"bats":
				for b in a.p:
					_bat(Vector2(b[0], b[1] + 16.0 * sin(clock * 2.4 + b[3])), sin(clock * 17.0 + b[3]), float(d.size), signf(b[2]))
			"crow":
				_crow(a)
			"rat":
				if not a.p.is_empty():
					_rat(Vector2(a.p[0][0], d.y), a.p[0][1], a.p[0][2])
			"shade":
				if a.t > 0.0:
					_shade(d.rect, a.t / 4.5)
			"drips":
				var gt: float = a.t
				var fall: float = 0.5 * 900.0 * pow(maxf(0.0, gt - 1.0), 2.0)
				var span: float = float(d.to) - float(d.y)
				if gt < 1.0:
					_drop(Vector2(d.x, float(d.y) + 3.0 * gt), 2.0 + 3.5 * maxf(0.0, gt), a.c)
				elif fall < span:
					_drop(Vector2(d.x, float(d.y) + 3.0 + fall), 5.0, a.c)
				else:
					var su: float = clampf((gt - 1.0 - sqrt(2.0 * span / 900.0)) / 0.4, 0.0, 1.0)
					if su < 1.0:
						draw_set_transform(Vector2(d.x, d.to), 0.0, Vector2(1.0, 0.35))
						draw_arc(Vector2.ZERO, 5.0 + 22.0 * su, 0.0, TAU, 18, Color(a.c, 1.0 - su), 3.0)
						draw_set_transform(Vector2.ZERO)
			"bubbles":
				for i in range(4):
					var c: float = clock * 0.55 + i * 0.37
					var u := fposmod(c, 1.0)
					var h := absf(sin(floor(c) * 91.7 + i * 13.1))
					var pos := Vector2(float(d.x) + (h - 0.5) * 2.0 * float(d.w), float(d.y) + (fposmod(h * 7.0, 1.0) - 0.5) * float(d.w) * 0.16)
					var r := float(d.w) * 0.02 + 5.0 * u * (0.6 + 0.6 * h)
					if u < 0.82:
						spot(self, pos + Vector2(0, -r * 0.5), r, (a.c as Color).darkened(0.25))
						spot(self, pos + Vector2(-r * 0.3, -r * 0.8), r * 0.35, Color(1, 1, 0.9, 0.85))
						draw_arc(pos + Vector2(0, -r * 0.5), r, 0.0, TAU, 14, Color(0.1, 0.2, 0.05, 0.8), 1.4)
					else:
						draw_arc(pos, r * 1.5, PI, TAU, 10, Color(a.c, (1.0 - u) * 5.0), 1.6)


## Light: lamps, embers, eyes, sparks. Drawn additively.
func _draw_glow(on: Node2D) -> void:
	var lamps: Array = cfg.get("lamps", [])
	for i in range(lamps.size()):
		var g: Array = lamps[i].glow
		var v := _lamps[i]
		var r: float = float(g[2]) * (0.92 + 0.08 * v)
		_blob(on, Vector2(g[0], g[1]), Vector2.ONE * r, Color(Color(String(g[3])), float(g[4]) * v * v))
	for a in _a:
		var d: Dictionary = a.d
		match a.k:
			"embers":
				for p in a.p:
					var u: float = fposmod(clock * (0.25 + 0.3 * p[1]) + p[3], 1.0)
					var pos := Vector2(float(d.x) + (p[0] - 0.5) * float(d.w) + 26.0 * sin(u * 7.0 + p[2] * 9.0) * u + 40.0 * u * u, float(d.y) - u * float(d.h) * (0.5 + 0.5 * p[2]))
					_blob(on, pos, Vector2.ONE * (7.0 - 4.0 * u), Color(1.0, 0.75 - 0.45 * u, 0.2, 1.0 - u))
			"motes":
				for p in a.p:
					var pos := Vector2(float(d.rect[0]) + fposmod(p[0] * float(d.rect[2]) + clock * (5.0 + 9.0 * p[2]), float(d.rect[2])), float(d.rect[1]) + p[1] * float(d.rect[3]) + 14.0 * sin(clock * 0.7 + p[3] * 9.0))
					_blob(on, pos, Vector2.ONE * (2.5 + 3.0 * p[2]), Color(a.c, 0.32 + 0.25 * sin(clock * 1.5 + p[3] * 20.0)))
			"wisps":
				for p in a.p:
					var pos := Vector2(float(d.rect[0]) + float(d.rect[2]) * (0.5 + 0.5 * sin(clock * (0.07 + 0.06 * p[2]) + p[0] * 9.0)), float(d.rect[1]) + float(d.rect[3]) * (0.5 + 0.5 * sin(clock * (0.3 + 0.2 * p[1]) + p[3] * 9.0)))
					var v: float = 0.55 + 0.45 * sin(clock * 2.0 + p[3] * 20.0)
					_blob(on, pos, Vector2.ONE * 30.0, Color(a.c, 0.35 * v))
					_blob(on, pos, Vector2.ONE * 8.0, Color(1, 1, 1, 0.8 * v))
			"eyes":
				var open: float = clampf(a.t * 3.0, 0.0, 1.0) * clampf((float(d.every) - a.t) * 4.0, 0.0, 1.0)
				if fmod(clock + float(d.x), 2.7) < 0.13:
					open = 0.0
				if open > 0.0 and _fear <= 0.0:
					var look := 2.0 * sin(clock * 0.8 + float(d.x))
					for s in [-0.5, 0.5]:
						var c := Vector2(float(d.x) + s * float(d.gap) + look, d.y)
						_blob(on, c, Vector2(12, 12), Color(a.c, 0.55 * open))
						_blob(on, c, Vector2(5.0, 5.0 * open), Color(1, 1, 1, open))
						_blob(on, c, Vector2(4.5, 4.5 * open), Color(a.c, open))
			"sparks":
				for s in a.p:
					var f: float = clampf(1.0 - a.t / 0.7, 0.0, 1.0)
					on.draw_line(s[0], s[0] - s[1] * 0.03, Color(0.7, 0.9, 1.0, f), 2.5)
				if a.t > 0.0 and a.t < 0.2:
					_blob(on, Vector2(d.x, d.y), Vector2.ONE * 70.0, Color(0.6, 0.85, 1.0, 0.8))
			"tunnel":
				if a.t > 0.0:
					var u: float = a.t / 3.2
					var near := u * u
					var c := Vector2(float(d.x) - 60.0 * near, float(d.y) + 26.0 * near)
					var v := clampf(u * 4.0, 0.0, 1.0) * clampf((1.0 - u) * 6.0, 0.0, 1.0)
					for s in [-1.0, 1.0]:
						var h := c + Vector2(s * (5.0 + 48.0 * near), 0.0)
						_blob(on, h, Vector2.ONE * (12.0 + 78.0 * near), Color(1.0, 0.93, 0.7, 0.9 * v))
						_blob(on, h, Vector2.ONE * (4.0 + 16.0 * near), Color(1, 1, 1, v))
					_blob(on, Vector2(1140, 380), Vector2(float(d.r) * 1.3, float(d.r)), Color(1.0, 0.85, 0.5, 0.5 * near * v))


func _drop(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 2.2), c + Vector2(r * 0.8, -r * 0.4), c + Vector2(-r * 0.8, -r * 0.4)]), col)
	spot(self, c, r, col)
	spot(self, c + Vector2(-r * 0.3, -r * 0.2), r * 0.3, Color(1, 1, 1, 0.7))


func _bat(c: Vector2, flap: float, s: float, dir: float) -> void:
	var y := -flap * s * 0.9
	var ink := Color(0.05, 0.02, 0.09)
	draw_set_transform(c, 0.0, Vector2(dir, 1.0))
	for k in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(0, -s * 0.25), Vector2(k * s * 0.9, y * 0.65 - s * 0.25), Vector2(k * s * 1.9, y * 0.55), Vector2(k * s * 1.2, y * 0.45 + s * 0.12), Vector2(k * s * 0.6, y * 0.2 + s * 0.3), Vector2(0, s * 0.35)]), ink)
	spot(self, Vector2(0, 0), s * 0.34, ink)
	spot(self, Vector2(s * 0.3, -s * 0.2), s * 0.26, ink)
	spot(self, Vector2(s * 0.38, -s * 0.24), s * 0.08, Color(1.0, 0.25, 0.2))
	draw_set_transform(Vector2.ZERO)


func _crow(a: Dictionary) -> void:
	if a.p.is_empty():
		return
	var ink := Color(0.07, 0.05, 0.12)
	var sheen := Color(0.24, 0.2, 0.42)
	var home := Vector2(a.d.x, a.d.y)
	var dir: float = a.p[2]
	if a.p[0] == 0:
		var hop := absf(sin(clock * 9.0)) * 5.0 if fmod(clock + home.x, 6.0) < 0.35 else 0.0
		var peck := sin(clampf(fmod(clock + home.x * 0.3, 4.3) / 0.5, 0.0, 1.0) * PI)
		var look := 1.0 if sin(clock * 0.6 + home.x) > -0.4 else -1.0
		draw_set_transform(home + Vector2(0, -hop), 0.0, Vector2(dir * 1.25, 1.25))
		draw_line(Vector2(-2, 0), Vector2(-2, -7), ink, 2.0)
		draw_line(Vector2(3, 0), Vector2(3, -7), ink, 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-22, -5), Vector2(-14, -13), Vector2(0, -21), Vector2(10, -20), Vector2(9, -9), Vector2(-2, -5), Vector2(-14, -6)]), ink)
		draw_colored_polygon(PackedVector2Array([Vector2(-16, -8), Vector2(-4, -17), Vector2(5, -16), Vector2(0, -9)]), sheen)
		var h := Vector2(9, -23).lerp(Vector2(15, -12), peck)
		spot(self, h, 6.0, ink)
		draw_colored_polygon(PackedVector2Array([h + Vector2(look * 4, -3), h + Vector2(look * 14, 1 + peck * 4), h + Vector2(look * 4, 3)]), Color(0.32, 0.3, 0.36))
		spot(self, h + Vector2(look * 2.0, -1.5), 1.6, Color(1.0, 0.85, 0.3))
		draw_set_transform(Vector2.ZERO)
	else:
		var u: float = a.p[1] if a.p[0] == 1 else 1.8 - a.p[1]
		if u < 3.0:
			var c := home + Vector2(dir * (60.0 * u + 150.0 * u * u), -90.0 * u - 90.0 * u * u)
			_bat(c, sin(clock * 21.0), 17.0, dir)


func _rat(c: Vector2, dir: float, v: float) -> void:
	var fur := Color(0.2, 0.15, 0.2)
	var ink := Color(0.05, 0.03, 0.06)
	var run := clock * v * 0.13
	draw_set_transform(c + Vector2(0, -absf(sin(run)) * 3.0 * minf(1.0, v / 200.0)), 0.0, Vector2(dir, 1.0))
	var tail := PackedVector2Array()
	for i in range(8):
		tail.append(Vector2(-14 - i * 5, -6 - i * 0.8 + sin(clock * 11.0 - i * 0.8) * i * 0.8))
	draw_polyline(tail, Color(0.62, 0.4, 0.42), 2.4)
	for k in range(4):
		var s := sin(run + k * PI * 0.5) * 6.0 * minf(1.0, v / 120.0)
		draw_line(Vector2(-10 + k * 7, -5), Vector2(-10 + k * 7 + s, 1), ink, 3.0)
	for g in [[ink, 1.6], [fur, 0.0]]:
		draw_set_transform(c + Vector2(0, -8.0 - absf(sin(run)) * 3.0 * minf(1.0, v / 200.0)), 0.0, Vector2(dir, 0.6))
		spot(self, Vector2(-3, 0), 14.0 + g[1], g[0])
		spot(self, Vector2(12, 2), 9.0 + g[1], g[0])
		spot(self, Vector2(20, 4), 5.0 + g[1], g[0])
	spot(self, Vector2(8, -9), 4.0, Color(0.62, 0.4, 0.42))
	spot(self, Vector2(16, 0), 1.8, Color(1.0, 0.3, 0.2))
	draw_set_transform(Vector2.ZERO)


## A hunched figure shuffling past inside the lit carriage door.
func _shade(r: Array, u: float) -> void:
	var clip := Rect2(r[0], r[1], r[2], r[3])
	var x := lerpf(clip.position.x - 70.0, clip.end.x + 70.0, u)
	var bob := absf(sin(u * 22.0)) * 7.0
	var f := Vector2(x, clip.end.y + 12.0 - bob)
	var pts := PackedVector2Array([Vector2(-38, 0), Vector2(-34, -120), Vector2(-46, -180), Vector2(-24, -218), Vector2(2, -226), Vector2(4, -262), Vector2(26, -282), Vector2(50, -270), Vector2(56, -240), Vector2(40, -218), Vector2(44, -190), Vector2(96, -176 + 8 * sin(clock * 5.0)), Vector2(98, -160 + 8 * sin(clock * 5.0)), Vector2(46, -160), Vector2(36, -110), Vector2(40, 0), Vector2(12, 0), Vector2(4, -80), Vector2(-10, 0)])
	for i in range(pts.size()):
		pts[i] += f
	var door := PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)])
	for poly in Geometry2D.intersect_polygons(pts, door):
		if poly.size() > 2 and not Geometry2D.triangulate_polygon(poly).is_empty():
			draw_colored_polygon(poly, Color(0.01, 0.05, 0.03, 0.82))
