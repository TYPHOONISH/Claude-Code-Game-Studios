## What the great ones do besides walking up and hitting. Every move is shown on the floor before it comes and can be
## dodged; the numbers are in assets/data/tuning.json, "boss_moves". Charge: runs through the hero, then stands out of
## breath and takes more. Rain: things fall into marked rings. Wave: runs along the ground both ways, a dash carries over
## it. Call: helpers come, and until they are dead a shield holds most of the harm off.
## In a fight for two the host chooses the moves and tells the other phone; both show them, each hurts its own hero.
extends RefCounted

const Words := preload("res://src/words.gd")
const TIPS := {"charge": "ТАРАН! РЫВОК!", "rain": "ВЫЙДИ ИЗ КРУГА!", "wave": "ВОЛНА! РЫВОК!", "call": "ЩИТ! СНАЧАЛА СВИТА"}

var main: Node3D
var falls: Array = []          # {x, t, full, r}
var waves: Array = []          # {x, dir, way, hit}
var told := {}


func _d() -> Dictionary:
	return main.tuning.boss_moves


## A new fight.
func begin() -> void:
	falls.clear()
	waves.clear()
	told.clear()


## The moves of this enemy, in the order he makes them; empty for the crowd.
func of(e: Dictionary) -> Array:
	if not (e.get("marked", false) or main.is_boss(e.kind)) or main.tuning[e.kind].has("rain_dmg"):
		return []
	var d: Dictionary = main.tuning[e.kind]
	var sets: Dictionary = _d().sets
	if main.game_mode == "campaign" and main.cur_mission % 20 == 19 and main.cur_mission > int(_d().simple):
		return sets.finale
	var out: Array = sets.boss if main.is_boss(e.kind) else sets.big if d.get("big", false) else sets.ranged if float(d.get("range", 0.0)) > 0.0 else sets.fast
	if main.game_mode == "coop":
		return out.slice(0, mini(out.size(), 1 + int(main.coop.level) / 2))
	return out.slice(0, 1) if main.game_mode == "campaign" and main.cur_mission <= int(_d().simple) else out


## The turn of one enemy. True: he is busy with a move and does nothing else.
func act(e: Dictionary, dx: float, dt: float) -> bool:
	if e.get("weak", 0.0) > 0.0:
		e.weak -= dt
		e.moving = false
		return true
	if e.has("move"):
		_run(e, dt)
		return true
	if not e.has("next"):
		e.next = float(_d().first)
	e.next -= dt
	if e.next > 0.0 or e.slam > 0.0 or e.hop > 0.0 or e.volley > 0 or not _seen(e.x):
		return false
	var list := of(e)
	if list.is_empty():
		e.next = 99.0
		return false
	var k: String = list[int(e.get("nth", 0)) % list.size()]
	e.nth = int(e.get("nth", 0)) + 1
	e.next = main.rng.randf_range(_d().every[0], _d().every[1]) * (float(_d().rage) if e.phase2 else 1.0)
	start(e, k, 1.0 if dx >= 0.0 else -1.0)
	return true


## Is there a hero to see him? In a fight for two the partner may be far from the host.
func _seen(x: float) -> bool:
	return main.in_view(x) or (main.coop.active() and not main.coop.mate.down and absf(x - float(main.coop.mate.x)) < 8.0)


## Begins move `k` towards `dir`.
func start(e: Dictionary, k: String, dir: float) -> void:
	var warn := float(_d()[k].warn)
	e.move = {"k": k, "t": warn, "full": warn, "dir": dir, "way": 0.0, "hit": false}
	e.moving = false
	main.coop.tell(["move", e.get("id", 0), k, dir, snappedf(e.x, 0.01)])
	main.sfx.play("roar" if k != "rain" else "rage", 1.25, -4.0)
	if not told.has(k):
		told[k] = true
		main._floater(main.hero_x, 2.9, Words.t(TIPS[k]), Color(1.0, 0.78, 0.3))


func _run(e: Dictionary, dt: float) -> void:
	var m: Dictionary = e.move
	var d: Dictionary = _d()[m.k]
	m.t -= dt
	e.moving = false
	e.face = int(m.dir)
	if m.t > 0.0:
		return
	match m.k:
		"charge":
			_charge(e, m, d, dt)
			return
		"rain" when not main.coop.guest():          # the host says where
			var aims: Array = [main.hero_x]
			if main.coop.active() and not main.coop.mate.down:
				aims.append(main.coop.mate.x)
			var xs: Array = []
			var n := int(d.count) + (1 if e.phase2 else 0)
			for i in range(n):                       # one on the hero, the others beside him with room in between
				var q := i / aims.size()
				var side := float((q + 1) / 2) * (1.0 if q % 2 == 0 else -1.0)
				xs.append(snappedf(clampf(float(aims[i % aims.size()]) + side * float(d.gap), main.left_edge, main.lane + main.CAM_OVER), 0.01))
			drop(xs)
			main.coop.tell(["falls", xs])
		"wave":
			for dir in [1.0, -1.0]:
				waves.append({"x": e.x + dir * 0.8, "dir": dir, "way": 0.0, "hit": false, "dust": 0.0})
			main.fxl.slam(e.x, 1.6)
			main.sfx.play("boom", 0.8)
			main.shake = maxf(main.shake, 0.6)
		"call" when not main.coop.guest():
			e.guard = float(d.time)
			e.kin = []
			var kinds: Array = main._run_kinds().filter(func(k: String) -> bool: return not main.is_big(k) and k != "survivor" and k != "foe")
			for i in range(int(d.count)):
				main._spawn(kinds[main.rng.randi() % kinds.size()] if not kinds.is_empty() else "walker")
				e.kin.append(main.enemies.back())
			main.coop.tell(["guard", e.get("id", 0), e.kin.map(func(k: Dictionary) -> int: return int(k.get("id", 0)))])
	e.atk = 0.4
	e.erase("move")


## Things begin to fall at `xs`, one after another.
func drop(xs: Array) -> void:
	var d: Dictionary = _d().rain
	for i in range(xs.size()):
		var t := float(d.fall) + float(d.step) * i
		falls.append({"x": float(xs[i]), "t": t, "full": t, "r": float(d.r), "spin": main.rng.randf() * TAU})


## Guest: goes on with a move the host has begun. True: he is where the move has him, not where the host last said.
func follow(e: Dictionary, dt: float) -> bool:
	if e.get("weak", 0.0) > 0.0:
		e.weak -= dt
	if not e.has("move"):
		return false
	_run(e, dt)
	e.nx = e.x
	return true


func _charge(e: Dictionary, m: Dictionary, d: Dictionary, dt: float) -> void:
	var step := float(d.speed) * dt
	var to := clampf(e.x + float(m.dir) * step, main.left_edge, main.lane + main.CAM_OVER)
	m.way += step
	e.moving = true
	if int(m.way * 1.6) != int((m.way - step) * 1.6):
		main.fxl.dust(e.x, -m.dir, 1.6)
	main.shake = maxf(main.shake, 0.18)
	if not m.hit and (absf(main.hero_x - to) < float(d.touch) or signf(main.hero_x - e.x) != signf(main.hero_x - to)):
		m.hit = true
		main._hurt(float(d.dmg))
	var wall := absf(to - e.x) < step * 0.5
	e.x = to
	if m.way >= float(d.reach) or wall:
		e.erase("move")
		e.weak = float(d.tired)
		main._floater(lerpf(e.x, main.hero_x, 0.45), 2.9, Words.t("МОМЕНТ! БЕЙ!"), Color(1.0, 0.92, 0.4))
		main.sfx.play("fall", 0.8)


## How much of a hit gets through to him now.
func wound(e: Dictionary) -> float:
	if e.get("weak", 0.0) > 0.0:
		return float(_d().charge.wound)
	return float(_d().call.guard) if e.get("guard", 0.0) > 0.0 else 1.0


## 0..1: how far he has drawn himself up before the move, for the picture.
func rise(e: Dictionary) -> float:
	return smoothstep(0.0, 0.8, 1.0 - e.move.t / e.move.full) if e.has("move") and e.move.t > 0.0 else 0.0


func tick(dt: float) -> void:
	for f in falls.duplicate():
		f.t -= dt
		if f.t > 0.0:
			continue
		falls.erase(f)
		main.fxl.slam(f.x, f.r)
		main.sfx.play("boom", 1.2, -5.0)
		main.shake = maxf(main.shake, 0.3)
		if absf(main.hero_x - f.x) < f.r:
			main._hurt(float(_d().rain.dmg))
	var d: Dictionary = _d().wave
	for w in waves.duplicate():
		var step := float(d.speed) * dt
		w.x += w.dir * step
		w.way += step
		w.dust += step
		if w.dust > 0.7:
			w.dust = 0.0
			main.fxl.dust(w.x, w.dir, 1.3)
		if not w.hit and absf(main.hero_x - w.x) < float(d.half) + step * 0.5:
			w.hit = true                             # whoever dashes now is carried over it
			main._hurt(float(d.dmg))
		if w.way > float(d.reach):
			waves.erase(w)
	for e in main.enemies:
		if e.get("guard", 0.0) > 0.0:
			e.guard -= dt
			if not e.kin.any(func(k: Dictionary) -> bool: return k.hp > 0.0):
				e.guard = 0.0
			if e.guard <= 0.0:
				main.fxl.sparkle(e.x, 2.4, Color(0.8, 0.55, 1.0))
				main.sfx.play("ice", 0.8)


func _floor(l: Node2D, a: float, b: float, U: float, half: float) -> PackedVector2Array:
	var up := Vector2(0.0, half * U)
	return PackedVector2Array([l.at(a, 0.02) - up, l.at(b, 0.02) - up, l.at(b, 0.02) + up, l.at(a, 0.02) + up])


## The warnings on the floor. `l`: the effects layer, U: pixels in a world unit.
func draw_on(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	for f in falls:
		var u: float = 1.0 - f.t / f.full
		c.draw_set_transform(l.at(f.x, 0.02), 0.0, Vector2(1.0, 0.2))
		l.Living.spot(c, Vector2.ZERO, f.r * U, Color(1.0, 0.25, 0.1, 0.2 + 0.4 * u))
		c.draw_arc(Vector2.ZERO, f.r * U * (1.6 - 0.6 * u), 0.0, TAU, 40, Color(1.0, 0.5, 0.2, 0.95), 7.0)
		c.draw_set_transform(Vector2.ZERO)
	for e in main.enemies:
		if not e.has("move") or e.move.t <= 0.0:
			continue
		var m: Dictionary = e.move
		var u: float = 1.0 - m.t / m.full
		if m.k == "charge":
			var to: float = e.x + m.dir * float(_d().charge.reach)
			c.draw_colored_polygon(_floor(l, e.x, to, U, 0.17), Color(1.0, 0.16, 0.08, 0.22))
			c.draw_colored_polygon(_floor(l, e.x, lerpf(e.x, to, u), U, 0.17), Color(1.0, 0.2, 0.08, 0.34))
			for i in range(8):
				var k := fposmod(clock * 1.5 + i / 8.0, 1.0)
				var p: Vector2 = l.at(lerpf(e.x, to, k), 0.02)
				var w: float = 0.3 * U * m.dir
				c.draw_polyline(PackedVector2Array([p + Vector2(-w, -0.14 * U), p, p + Vector2(-w, 0.14 * U)]), Color(1.0, 0.75, 0.35, sin(k * PI)), 8.0)
		else:
			var r: float = (1.2 + 1.4 * u) * U
			c.draw_set_transform(l.at(e.x, 0.02), 0.0, Vector2(1.0, 0.2))
			var tone := Color(0.8, 0.45, 1.0) if m.k == "call" else Color(1.0, 0.35, 0.12)
			l.Living.spot(c, Vector2.ZERO, r, Color(tone, 0.3 + 0.3 * u))
			c.draw_arc(Vector2.ZERO, r, 0.0, TAU, 44, Color(tone.lightened(0.35), 0.9), 7.0)
			c.draw_set_transform(Vector2.ZERO)


## What falls and runs, the shield and the stars, in front of the figures.
func draw_over(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	var tones: Array = _d().rain.tones[clampi(int(main.cur_mission / 120.0), 0, 3) if main.game_mode == "campaign" else 0]
	for f in falls:
		var left: float = f.t / 0.42
		if left > 1.0:
			continue
		var p: Vector2 = l.at(f.x, 0.35 + 8.5 * left)
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-0.34 * U, 0), p + Vector2(0.34 * U, 0), p + Vector2(0, -2.4 * U)]), Color(Color(tones[1]), 0.35))
		for k in range(2):
			var pts := PackedVector2Array()
			for i in range(9):
				pts.append(p + Vector2.from_angle(f.spin + clock * 5.0 + i * TAU / 9.0) * U * (0.47 - 0.08 * k) * (1.0 - 0.2 * ((i * 5) % 3) * 0.5))
			c.draw_colored_polygon(pts, Color(0.05, 0.03, 0.08) if k == 0 else Color(tones[0]))
		c.draw_circle(p + Vector2(-0.1, -0.12) * U, 0.13 * U, Color(tones[1]))
	for w in waves:
		var a: float = minf(1.0, (float(_d().wave.reach) - w.way) * 0.6)
		var p: Vector2 = l.at(w.x, 0.0)
		var low := Color(Color(tones[0]).darkened(0.45), a)
		for k in [4, 3, 2, 0, 1]:                    # a comb of broken ground leaning forward, the second tooth in front
			var h: float = [0.95, 1.4, 1.1, 0.75, 0.45][k] * U * (0.86 + 0.14 * sin(clock * 24.0 + k * 2.1))
			var foot: Vector2 = p + Vector2(w.dir * (0.35 - 0.36 * k) * U, (0.16 if k == 1 else 0.06) * U)
			var wide: float = [0.24, 0.32, 0.29, 0.25, 0.2][k] * U
			var tip := foot + Vector2(w.dir * 0.36 * h, -h)
			var out := PackedVector2Array([foot + Vector2(-wide, 0), foot + Vector2(-wide * 0.45, -h * 0.5), tip, foot + Vector2(wide * 0.75, -h * 0.34), foot + Vector2(wide, 0)])
			if w.dir < 0.0:
				out[1] = foot + Vector2(-wide * 0.75, -h * 0.34)
				out[3] = foot + Vector2(wide * 0.45, -h * 0.5)
			c.draw_polygon(out, PackedColorArray([low, Color(Color(tones[0]), a), Color(Color(tones[1]), a), Color(Color(tones[0]), a), low]))
			var edge := out.duplicate()
			edge.append(out[0])
			c.draw_polyline(edge, Color(0.04, 0.02, 0.07, a), 7.0)
			c.draw_line(tip.lerp(foot, 0.16), foot + Vector2(-w.dir * wide * 0.1, -h * 0.3), Color(Color(tones[1]).lightened(0.35), a), 5.0)
	for e in main.enemies:
		var tall := float(main.tuning[e.kind].height) * (float(main.tuning.champions.marked_height) if e.get("marked", false) else 1.0)
		if e.get("guard", 0.0) > 0.0:
			var mid: Vector2 = l.at(e.x, tall * 0.5)
			for k in e.kin:
				if k.hp > 0.0:
					c.draw_line(mid, l.at(k.x, 1.2), Color(0.8, 0.5, 1.0, 0.35 + 0.2 * sin(clock * 9.0)), 5.0)
			c.draw_set_transform(mid, 0.0, Vector2(0.72, 1.0))
			l.Living.spot(c, Vector2.ZERO, tall * 0.66 * U, Color(0.6, 0.3, 1.0, 0.3))
			c.draw_arc(Vector2.ZERO, tall * 0.63 * U, 0.0, TAU, 52, Color(0.85, 0.6, 1.0, 0.75 + 0.2 * sin(clock * 6.0)), 6.0)
			c.draw_arc(Vector2.ZERO, tall * 0.58 * U, clock * 2.0, clock * 2.0 + 1.1, 14, Color(1.0, 0.95, 1.0, 0.8), 8.0)
			c.draw_set_transform(Vector2.ZERO)
		if e.get("weak", 0.0) > 0.0:
			for i in range(4):
				var turn := clock * 4.0 + i * TAU / 4.0
				var p: Vector2 = l.at(e.x, minf(tall + 0.15, 3.75)) + Vector2(cos(turn) * 0.75, sin(turn) * 0.2) * U
				var star := PackedVector2Array()
				for k in range(10):
					star.append(p + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * U * (0.2 if k % 2 == 0 else 0.09))
				c.draw_colored_polygon(star, Color(1.0, 0.85, 0.25))
				star.append(star[0])
				c.draw_polyline(star, Color(0.1, 0.05, 0.1), 4.0)
