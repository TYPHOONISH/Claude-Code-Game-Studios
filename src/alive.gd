## A place of the Dead City that lives: works that turn, lamps and chains that swing, shadows behind the glass, and glass,
## tanks and light that answer shots and blasts. Picture and sound only: every phone shows its own, nobody walks into it
## and the server knows nothing of it. Everything stands behind the fight. Data: assets/data/alive.json.
extends Node2D

const ART := "res://assets/sprites/royale/alive/"
const SEEN := 13.0             # units to both sides of the eye that are drawn and counted

static var _all := {}
static var broken := {}        # place -> {number of the thing: true}, for the length of a match

var main: Node
var bg: Node2D                 # the 3D place it hangs in
var here := {}
var things: Array = []         # the lines of the data, each with t (its own clock), sway, push, hits, broke, since
var bits: Array = []           # [pos, speed, s left, s in all, kind, size, turn]: made once and used again
var clock := 0.0
var walker := []               # the shadow on its way: [kind, x, y, z, speed, tall, s left]
var flash := 0.0
var wait := 6.0
var _place := ""
var _next := 0
var _rng := RandomNumberGenerator.new()
var _late: Array = []          # [s left, what to do]
var _ping := 0.0
var _trot := 0.0
var _light: Node2D
var _pics := {}
var _tone := Color.WHITE
var _share := 1.0              # of the bits, on slow phones less


## The whole table of assets/data/alive.json.
static func spec() -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/alive.json"))
	return _all


## Does anything live in this place?
static func has(place: String) -> bool:
	return spec().places.has(place)


## Fills the place; what was broken in this match stays broken.
func setup(place: String) -> void:
	_place = place
	here = spec().places[place]
	_tone = Color(String(here.tone))
	_rng.seed = hash(place)
	wait = _rng.randf_range(4.0, 8.0)
	if not broken.has(place):
		broken[place] = {}
	for i in range(here.things.size()):
		var t: Dictionary = (here.things[i] as Dictionary).duplicate()
		t["t"] = _rng.randf() * 20.0
		t["sway"] = 0.0
		t["push"] = 0.0
		t["hits"] = 0
		t["broke"] = broken[place].has(i)
		t["since"] = 99.0
		t["n"] = i
		things.append(t)
	for i in range(int(rules().most)):
		bits.append([Vector3.ZERO, Vector3.ZERO, 0.0, 1.0, "", 0.0, 0.0])
	_light = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	add_child(_light)


func rules() -> Dictionary:
	return spec().rules


## A line of assets/data/quality.json: a slow phone gets fewer bits.
func set_quality(q: Dictionary) -> void:
	_share = float(q.air)


func _tex(id: String) -> Texture2D:
	if not _pics.has(id):                          # held here, or it would be gone before it is drawn
		var path := ART + id + ".webp"
		_pics[id] = load(path) if ResourceLoader.exists(path) else null
	return _pics[id]


func _eye() -> float:
	return main.cam.position.x


func _play(kind: String, pitch: float, db: float) -> void:
	if main.sfx.has(kind):
		main.sfx.play(kind, pitch, db)


## One bit of glass, spark, smoke or iron; when all are in the air the oldest is taken.
func bit(kind: String, p: Vector3, v: Vector3, life: float, size: float) -> void:
	var b: Array = bits[_next]
	_next = (_next + 1) % maxi(8, int(bits.size() * _share))
	b[0] = p
	b[1] = v
	b[2] = life
	b[3] = life
	b[4] = kind
	b[5] = size
	b[6] = _rng.randf() * TAU


func _spray(kind: String, p: Vector3, n: int, push: float, life: float, size: float) -> void:
	for i in range(maxi(2, int(n * _share))):
		bit(kind, p + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.3, 0.3), 0), Vector3(_rng.randf_range(-push, push), _rng.randf_range(-0.2 * push, push), 0.0), life * _rng.randf_range(0.6, 1.1), size * _rng.randf_range(0.6, 1.3))


# ---------------------------------------------------------------- answers to the fight
## A round that flew from x over `far` units: what stands behind its way feels it, iron at its end throws sparks.
func shot(x: float, face: int, y: float, slope: float, far: float, reach: float, speed: float) -> void:
	if absf(x - _eye()) > SEEN + 4.0:
		return
	if y > -0.5:
		bg.flare(x, maxf(y, 0.5), Color(1.0, 0.72, 0.38), 7.0, 1.5)
	for t in things:
		var way: float = (float(t.x) - x) * face
		if way < 0.6 or way > far:
			continue
		var at := y + slope * way
		if t.k == "lamp" or t.k == "hook":
			t.push += face * float(rules().swing) * clampf(at - 1.0, 0.2, 2.0)
		if not breaks(t) or not in_way(t, at):
			continue
		t.hits += 1
		if t.hits >= int(rules().shots):
			var q: Dictionary = t
			_late.append([way / speed, func() -> void: smash(q)])
		elif _ping <= 0.0:
			_ping = 0.12
			var p := Vector3(float(t.x) + _rng.randf_range(-0.2, 0.2), maxf(0.4, at), float(t.z) + 0.1)
			_late.append([way / speed, func() -> void: _spray("spark", p, 5, 2.6, 0.3, 1.0)])
	if y < -0.5:
		return
	if far < reach - 0.2 and not _body_at(x + face * far):
		var e := Vector2(x + face * far, maxf(0.2, y + slope * far))
		_late.append([far / speed, func() -> void: main.fxl.clang(e.x, e.y, -float(face))])
	elif _ping <= 0.0 and _rng.randf() < float(rules().ricochet):      # past everybody, into the iron at the back
		_ping = 0.25
		var u := _rng.randf_range(0.5, 1.0) * minf(far, 11.0)
		var p := Vector3(x + face * u, maxf(0.4, y + slope * u) + _rng.randf_range(-0.2, 0.5), -2.6)
		_late.append([u / speed, func() -> void: _spray("spark", p, 6, 3.0, 0.32, 1.0)])


## Can this thing be broken, and is it still whole?
func breaks(t: Dictionary) -> bool:
	return not t.broke and t.k in ["window", "cabinet", "tank"]


## Does a round that is `at` high pass before it, as the eye sees it?
func in_way(t: Dictionary, at: float) -> bool:
	var k := 12.0 / (12.0 - float(t.z))
	var mid := 2.3
	var foot := mid + (float(t.y) - mid) * k
	return at > foot - 0.1 and at < foot + float(t.h) * k + 0.1


func _body_at(x: float) -> bool:
	var r: Node = main.royale
	if absf(main.hero_x - x) < 1.0:
		return true
	return main.enemies.any(func(e: Dictionary) -> bool: return absf(e.x - x) < 1.2) or r.people.values().any(func(p: Dictionary) -> bool: return absf(p.x - x) < 1.0)


## A blast: chains fly aside, glass bursts, the lamps go out for a moment.
func blast(x: float) -> void:
	if absf(x - _eye()) > SEEN + 6.0:
		return
	for t in things:
		var gap: float = float(t.x) - x
		if t.k in ["lamp", "hook", "ladle"]:
			t.push += (1.0 if gap >= 0.0 else -1.0) * 2.4 / (1.0 + absf(gap) * 0.35)
		if breaks(t) and absf(gap) < float(rules().blast):
			var q: Dictionary = t
			_late.append([0.04 + absf(gap) * 0.03, func() -> void: smash(q)])
	bg.dip = maxf(bg.dip, float(rules().dark))


## The dead come: dust falls from above and the light trembles.
func risen(x: float) -> void:
	if absf(x - _eye()) > SEEN:
		return
	bg.dip = maxf(bg.dip, 0.35)
	for i in range(maxi(3, int(8 * _share))):
		bit("dust", Vector3(x + _rng.randf_range(-1.6, 1.6), 6.4, -1.2), Vector3(0, -1.2 - _rng.randf(), 0), 2.2, 0.16)


## Breaks a thing for the rest of the match.
func smash(t: Dictionary) -> void:
	if t.broke:
		return
	t.broke = true
	t.since = 0.0
	broken[_place][t.n] = true
	var p := Vector3(float(t.x), float(t.y) + float(t.h) * 0.55, float(t.z) + 0.1)
	if t.k == "tank":
		_spray("iron", p, 7, 3.4, 0.9, 1.0)
		_spray("spark", p, 8, 3.6, 0.4, 1.0)
		_play("steam", 0.8, -9.0)
	else:
		_spray("glass", p, 16, 2.6, 1.0, 1.0)
		if t.k == "cabinet":
			_spray("spark", p, 8, 3.0, 0.45, 1.0)
		_play("ice", 1.5, -8.0)


# ---------------------------------------------------------------- by itself
func _process(dt: float) -> void:
	if main == null or bg == null or not bg.is_visible_in_tree() or main.mode == "pause":
		return
	clock += dt
	_ping -= dt
	flash = maxf(0.0, flash - dt * 1.4)
	var ex := _eye()
	var due: Array = _late.filter(func(l: Array) -> bool: return l[0] - dt <= 0.0)
	_late = _late.filter(func(l: Array) -> bool: return l[0] - dt > 0.0)
	for l in _late:
		l[0] -= dt
	for l in due:
		l[1].call()
	for t in things:
		t.t += dt
		t.since += dt
		if absf(float(t.x) - ex) > SEEN + float(t.get("way", 0.0)):
			continue
		if t.k in ["lamp", "hook", "ladle"]:
			t.push += (-t.sway * 7.0 - t.push * 0.7) * dt
			t.sway = clampf(t.sway + t.push * dt, -0.7, 0.7)
		if t.k == "tank" and t.broke and t.since < float(rules().leak) and fmod(t.t, 0.12) < dt:
			bit("steam", Vector3(float(t.x) + 0.25, 1.1, float(t.z) + 0.1), Vector3(1.8 + _rng.randf(), 0.7 + _rng.randf() * 0.5, 0), 1.0, 0.45)
		if t.k == "ladle" and _pours(t) and fmod(t.t, 0.1) < dt:
			bit("spark", Vector3(_ladle_x(t), 0.4, float(t.z)), Vector3(_rng.randf_range(-2, 2), _rng.randf_range(1.5, 3.5), 0), 0.5, 1.2)
		if t.k == "cabinet" and t.broke and fmod(t.t, 5.3) < dt:
			_spray("spark", Vector3(float(t.x), 1.1, float(t.z) + 0.1), 6, 2.0, 0.35, 1.0)
	for b in bits:
		if b[2] > 0.0:
			_fly(b, dt)
	_trot -= dt
	if _trot <= 0.0:                               # the dead raise dust as they run
		_trot = float(rules().trot)
		var n := 0
		for e in main.enemies:
			if n < 4 and e.node.visible and absf(e.x - ex) < 8.0 and absf(e.x - float(e.get("trod", e.x))) > 0.5:
				n += 1
				main.fxl.dust(e.x, -signf(e.x - float(e.trod)), 0.45)
			e["trod"] = e.x
	if not walker.is_empty():
		walker[1] += walker[4] * dt
		walker[6] -= dt
		if walker[6] <= 0.0:
			walker = []
	wait -= dt
	if wait <= 0.0:
		var every: Array = rules().every
		wait = _rng.randf_range(float(every[0]), float(every[1]))
		happen(here.far[_rng.randi() % here.far.size()])
	queue_redraw()
	_light.queue_redraw()


func _fly(b: Array, dt: float) -> void:
	b[2] -= dt
	var v: Vector3 = b[1]
	match b[4]:
		"steam": v *= 1.0 - dt * 1.2
		"dust": pass
		_: v.y -= 8.0 * dt
	var p: Vector3 = b[0] + v * dt
	if p.y < 0.02:
		p.y = 0.02
		v = Vector3(v.x * 0.4, -v.y * 0.25, 0)
	b[0] = p
	b[1] = v
	b[6] += dt * 7.0 * signf(v.x)


## Something rare in the distance. It bears no mark, is dark and small, and is heard only as if through walls.
func happen(what: String) -> void:
	var ex := _eye()
	var way := 1.0 if _rng.randf() < 0.5 else -1.0
	match what:
		"zombie", "man":                              # past the inside of a lit window
			var panes := things.filter(func(t: Dictionary) -> bool: return t.k == "window" and not t.broke and absf(float(t.x) - ex) < 9.0)
			if not panes.is_empty():
				var w: Dictionary = panes[_rng.randi() % panes.size()]
				var v := 0.55 if what == "zombie" else 1.0
				walker = [what, float(w.x) - way * 1.7, float(w.y) + 0.12, float(w.z) + 0.05, way * v, float(w.h) * 0.74, 3.4 / v, w]
		"crow":
			walker = ["crow", ex - way * 12.0, 5.7, -4.2, way * 4.2, 0.5, 6.0, {}]
			_play("crow", 0.9, -24.0)
		"flash":                                      # a blast far away: light through the windows first, the thud later
			flash = 1.0
			_late.append([1.1, func() -> void: _play("far_blast", 1.0, -13.0)])
			_late.append([1.2, func() -> void: _hush()])
		"siren": _play("far_siren", 1.0, -19.0)
		"dip": bg.dip = 0.9
		"breath":
			for i in range(maxi(3, int(9 * _share))):
				bit("steam", Vector3(ex + way * 5.0 + _rng.randf_range(-0.2, 0.2), 0.2, -3.0), Vector3(_rng.randf_range(-0.3, 0.3), 2.0 + _rng.randf() * 1.6, 0), 1.6, 0.55)
			_play("steam", 0.7, -22.0)


## Dust from the ceiling and a light sway after a distant blast.
func _hush() -> void:
	for t in things:
		if t.k in ["lamp", "hook"]:
			t.push += _rng.randf_range(-0.3, 0.3)
	for i in range(maxi(2, int(6 * _share))):
		bit("dust", Vector3(_eye() + _rng.randf_range(-7, 7), 6.5, -2.0), Vector3(0, -1.4, 0), 2.4, 0.14)


func _ladle_x(t: Dictionary) -> float:
	return float(t.x) + float(t.way) * clampf(sin(t.t * 0.16) * 1.25, -1.0, 1.0)


## The ladle tips at both ends of its way.
func _pours(t: Dictionary) -> bool:
	return absf(sin(t.t * 0.16)) > 0.88


# ---------------------------------------------------------------- the picture
## One picture; its middle (or, hanging, its upper end; or its foot) at p.
func _pic(id: String, p: Vector3, tall: float, rot := 0.0, hold := 0.5, tone := Color.WHITE, flip := false) -> void:
	var tex := _tex(id)
	if tex == null:
		return
	var h: float = tall * bg._scale_at(p.z)
	var w := h * tex.get_size().aspect()
	draw_set_transform(bg.at(p), rot, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect(tex, Rect2(-w * 0.5, -h * hold, w, h), false, tone)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if main == null or bg == null or bg.eye == null:
		return
	var ex := _eye()
	var tone := _tone.darkened(bg.dip * 0.35)
	for t in things:
		if absf(float(t.x) - ex) > SEEN + float(t.get("way", 0.0)):
			continue
		var p := Vector3(float(t.x), float(t.y), float(t.z))
		match str(t.k):
			"gear", "cog":
				_pic(t.k, p + Vector3(0.09, -0.09, 0), float(t.r) * 2.0, t.t * float(t.turn), 0.5, Color(0, 0, 0, 0.45))
				_pic(t.k, p, float(t.r) * 2.0, t.t * float(t.turn), 0.5, tone)
			"fan":
				draw_circle(bg.at(p), float(t.r) * 0.92 * bg._scale_at(p.z), Color(0.13, 0.05, 0.06))
				_pic("rotor", p, float(t.r) * 1.62, t.t * float(t.turn), 0.5, tone)
				_pic("cage", p, float(t.r) * 2.0, 0.0, 0.5, tone)
			"window":
				_pic("window_broken" if t.broke else "window", p, float(t.h), 0.0, 0.5, tone if t.broke else tone.lightened(0.25 + 0.5 * flash))
				if not walker.is_empty() and walker[7].get("n", -1) == t.n and not t.broke:
					_shadow(t)
			"cabinet", "tank":
				var foot: Vector2 = bg.at(p)
				draw_set_transform(foot, 0.0, Vector2(1.0, 0.2))
				draw_circle(Vector2.ZERO, float(t.h) * 0.42 * bg._scale_at(p.z), Color(0, 0, 0, 0.4))
				draw_set_transform(Vector2.ZERO)
				_pic(str(t.k) + ("_broken" if t.broke else ""), p, float(t.h), 0.0, 0.98, tone)
			"lamp", "hook": _pic(t.k, p, float(t.h), _sway(t), 0.0, tone)
			"ladle":
				p.x = _ladle_x(t)
				_pic("ladle", p, float(t.h), _sway(t), 0.0, tone.lightened(0.2))
	if not walker.is_empty() and walker[0] == "crow":
		_pic("crow", Vector3(walker[1], walker[2] + 0.25 * sin(clock * 3.0), walker[3]), float(walker[5]) * (0.72 + 0.28 * absf(sin(clock * 9.0))), 0.0, 0.5, Color(0.05, 0.02, 0.05, 0.9), walker[4] < 0.0)
	for b in bits:
		if b[2] <= 0.0 or b[4] == "spark" or absf(b[0].x - ex) > SEEN:
			continue
		var c: Vector2 = bg.at(b[0])
		var k: float = bg._scale_at(b[0].z)
		var u: float = b[2] / b[3]
		match str(b[4]):
			"steam": bg._blob(self, c, Vector2.ONE * float(b[5]) * (1.6 - u) * k, Color(0.85, 0.82, 0.86, 0.3 * u), bg.puff())
			"dust": bg._blob(self, c, Vector2.ONE * float(b[5]) * k, Color(0.62, 0.5, 0.46, 0.45 * minf(1.0, u * 2.0)), bg.puff())
			_:
				var s: float = (0.09 if b[4] == "glass" else 0.13) * float(b[5]) * k
				draw_set_transform(c, b[6], Vector2.ONE)
				draw_colored_polygon(PackedVector2Array([Vector2(-s, s * 0.5), Vector2(s * 0.2, -s), Vector2(s, s * 0.6)]), Color(1.0, 0.86, 0.6, 0.85 * minf(1.0, u * 3.0)) if b[4] == "glass" else Color(0.3, 0.2, 0.2, minf(1.0, u * 3.0)))
				draw_set_transform(Vector2.ZERO)


func _sway(t: Dictionary) -> float:
	return float(t.sway) + 0.028 * sin(t.t * 1.1) + 0.012 * sin(t.t * 2.3)


## Whoever goes past behind the glass, cut off by its frame.
func _shadow(t: Dictionary) -> void:
	var tex := _tex(walker[0])
	var pane := _tex("window")
	if tex == null or pane == null:
		return
	var k: float = bg._scale_at(float(t.z))
	var mid: Vector2 = bg.at(Vector3(float(t.x), float(t.y), float(t.z)))
	var room := Vector2(pane.get_size().aspect(), 1.0) * float(t.h) * k * Vector2(0.86, 0.74)
	var glass := Rect2(mid - room * 0.5, room)
	var h: float = float(walker[5]) * k
	var bob: float = 0.03 * k * absf(sin(clock * (3.0 if walker[0] == "zombie" else 5.0)))
	var r := Rect2(mid.x + (float(walker[1]) - float(t.x)) * k - h * tex.get_size().aspect() * 0.5, glass.end.y - h * 0.94 + bob, h * tex.get_size().aspect(), h)
	var cut := r.intersection(glass)
	if cut.size.x < 1.0 or cut.size.y < 1.0:
		return
	var s := tex.get_size() / r.size
	var src := Rect2((cut.position - r.position) * s, cut.size * s)
	if walker[4] < 0.0:
		src = Rect2(Vector2(tex.get_width() - src.end.x, src.position.y), src.size)
		draw_set_transform(Vector2(cut.position.x * 2.0 + cut.size.x, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect_region(tex, cut, src, Color(0.08, 0.03, 0.05, 0.78))
	draw_set_transform(Vector2.ZERO)


func _draw_light() -> void:
	if main == null or bg == null or bg.eye == null:
		return
	var ex := _eye()
	var lit: float = 1.0 - bg.dip
	for t in things:
		if absf(float(t.x) - ex) > SEEN + float(t.get("way", 0.0)):
			continue
		var k: float = bg._scale_at(float(t.z))
		var p: Vector2 = bg.at(Vector3(float(t.x), float(t.y), float(t.z)))
		match str(t.k):
			"lamp":
				var v := lit * (0.85 + 0.15 * sin(t.t * 13.0))
				if t.get("bad", false) and (fmod(t.t, 6.1) < 0.5 and fmod(t.t, 0.16) < 0.09 or fmod(t.t, 9.7) < 0.25):
					v *= 0.12
				var a := _sway(t)
				var c := p + Vector2(0, float(t.h) * 0.84 * k).rotated(a)
				bg._blob(_light, c, Vector2.ONE * 0.9 * k, Color(1.0, 0.6, 0.28, 0.42 * v))
				var down := Vector2(0, 1).rotated(a)
				var side := down.orthogonal()
				var foot := c + down * 4.6 * k
				var c0 := Color(1.0, 0.62, 0.3, 0.13 * v)
				_light.draw_polygon(PackedVector2Array([c - side * 0.14 * k, c + side * 0.14 * k, foot + side * 1.3 * k, foot - side * 1.3 * k]), PackedColorArray([c0, c0, Color(c0, 0.0), Color(c0, 0.0)]))
			"ladle":
				var x := _ladle_x(t)
				var c: Vector2 = bg.at(Vector3(x, float(t.y) - float(t.h) * 0.7, float(t.z)))
				bg._blob(_light, c, Vector2.ONE * 1.5 * k, Color(1.0, 0.5, 0.15, 0.4 + 0.06 * sin(clock * 7.0)))
				if _pours(t):
					var top: Vector2 = bg.at(Vector3(x + 0.14, float(t.y) - float(t.h) * 0.8, float(t.z)))
					var end: Vector2 = bg.at(Vector3(x + 0.16, 0.35, float(t.z)))
					for w in [[0.16, 0.35], [0.06, 0.9]]:
						_light.draw_line(top, end, Color(1.0, 0.55, 0.16, w[1]), float(w[0]) * k)
					bg._blob(_light, end, Vector2(1.6, 0.7) * k, Color(1.0, 0.5, 0.15, 0.7))
			"window":
				if not t.broke:
					bg._blob(_light, p, Vector2(1.9, 1.2) * k, Color(1.0, 0.72, 0.4, 0.12 * lit + 0.4 * flash))
			"cabinet":
				if not t.broke:
					bg._blob(_light, bg.at(Vector3(float(t.x), float(t.h) * 0.62, float(t.z))), Vector2.ONE * 0.45 * k, Color(1.0, 0.65, 0.2, (0.16 + 0.1 * sin(t.t * 3.0)) * lit))
				elif t.since < 0.4:
					bg._blob(_light, bg.at(Vector3(float(t.x), 1.0, float(t.z))), Vector2.ONE * 1.6 * k, Color(0.8, 0.9, 1.0, 1.0 - t.since * 2.5))
	for b in bits:
		if b[2] > 0.0 and b[4] == "spark" and absf(b[0].x - ex) < SEEN:
			var c: Vector2 = bg.at(b[0])
			var tail: Vector2 = bg.at(b[0] - b[1] * 0.045)
			_light.draw_line(tail, c, Color(1.0, 0.8, 0.45, minf(1.0, b[2] / b[3] * 2.0)), 2.6 * float(b[5]))
	if flash > 0.01:                               # the sky behind the great windows
		_light.draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size * Vector2(1.0, 0.72)), Color(1.0, 0.55, 0.25, 0.16 * flash * flash))
