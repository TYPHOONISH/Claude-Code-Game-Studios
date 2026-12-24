## What the time of the year does to a fight; every act has an omen of its own (assets/data/tuning.json, "omens").
## Act II: icicles break off, they wound whoever stands below and freeze the dead. Act III: the Voice from the tower puts
## the dead to sleep, then they wake in a hurry. Act IV: a beam of the dawn heals the hero and burns the dead in it.
## On the rails of any act a train comes instead: it takes the whole crowd along, and the hero too if he does not dash.
extends RefCounted

const Words := preload("res://src/words.gd")

var main: Node3D
var kind := ""                 # "icicles", "voice", "beam" or ""
var wait := 0.0                # s to the next one
var falls: Array = []          # icicles on their way: {x, t, full, r}
var sleep := 0.0               # s of sleep left
var hurry := 0.0               # s of the hurry after it
var warn := 0.0                # s left before the Voice speaks
var beam := {}                 # {x, t, full}
var train := {}                # {x, dir, wait, hit, safe, past}
var told := false


func _d() -> Dictionary:
	return main.tuning.omens[kind]


## Called when a run starts in act `act`: finds the omen of this stage. Games for two and the roads go without.
func begin(act: int) -> void:
	falls.clear()
	beam = {}
	train = {}
	sleep = 0.0
	hurry = 0.0
	warn = 0.0
	told = false
	kind = ""
	if main.game_mode != "campaign" or main.rogue or main.goal == "reach" or main.coop.active():
		return
	kind = String(main.tuning.omens.acts.get(str(act), ""))
	if not main.bg_pic.spec_.get("line", {}).is_empty():
		kind = "train"
	if kind != "":
		wait = float(_d().first)


## Does this enemy sleep now? The great ones never do.
func asleep(e: Dictionary) -> bool:
	return sleep > 0.0 and not main.is_boss(e.kind)


## How much faster the dead walk now.
func pace() -> float:
	return float(main.tuning.omens.voice.hurry) if hurry > 0.0 else 1.0


## How much harder a hit lands on this enemy now.
func wound(e: Dictionary) -> float:
	return float(main.tuning.omens.voice.wound) if asleep(e) else 1.0


## Is the hero in the light?
func lit() -> bool:
	return not beam.is_empty() and absf(main.hero_x - beam.x) < float(main.tuning.omens.beam.r)


## Damage of the hero's weapons in the light.
func might() -> float:
	return float(main.tuning.omens.beam.might) if lit() else 1.0


func tick(dt: float) -> void:
	if kind == "":
		return
	_falls(dt)
	_voice(dt)
	_beam(dt)
	_train(dt)
	if sleep > 0.0 or warn > 0.0 or not beam.is_empty() or not train.is_empty() or main.enemies.is_empty():
		return
	wait -= dt
	if wait > 0.0:
		return
	wait = main.rng.randf_range(_d().every[0], _d().every[1])
	match kind:
		"icicles":
			drop(main.rng.randi_range(int(_d().count[0]), int(_d().count[1])))
		"voice":
			warn = float(_d().warn)
			main.sfx.play("radio")
			_tell("ГОЛОС В ЭФИРЕ…", Color(0.7, 1.0, 0.95))
		"beam":
			var far := float(_d().far)
			var x: float = main.hero_x + main.rng.randf_range(-far, far)
			shine(clampf(x, main.left_edge + 1.5, main.lane - 1.5))
		"train":
			call_train(1.0 if main.rng.randf() < 0.5 else -1.0)


func _tell(text: String, c: Color) -> void:
	main._floater(main.hero_x, 4.4, Words.t(text), c)


## n icicles break off over the hero and over the dead nearest to him.
func drop(n: int) -> void:
	var xs: Array = [main.hero_x]
	var near: Array = main.enemies.filter(func(e: Dictionary) -> bool: return e.hp > 0.0 and absf(e.x - main.hero_x) < 9.0)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a.x - main.hero_x) < absf(b.x - main.hero_x))
	for i in range(n - 1):
		xs.append(near[i].x if i < near.size() else main.hero_x + main.rng.randf_range(-6.0, 6.0))
	var d: Dictionary = main.tuning.omens.icicles
	for i in range(xs.size()):
		var t := float(d.warn) + 0.16 * i
		falls.append({"x": float(xs[i]), "t": t, "full": t, "r": float(d.r)})
	main.sfx.play("ice", 1.5, -8.0)
	if not told:
		told = true
		_tell("СОСУЛЬКИ! НЕ СТОЙ В КРУГУ", Color(0.75, 0.93, 1.0))


func _falls(dt: float) -> void:
	for f in falls.duplicate():
		f.t -= dt
		if f.t > 0.0:
			continue
		falls.erase(f)
		var d: Dictionary = main.tuning.omens.icicles
		var s: Dictionary = main.Shots.style("cryo")
		main.sfx.play("ice")
		main.shake = maxf(main.shake, 0.22)
		main.shots.burst(f.x, 0.5, s, 6, 0.4, 0.4)
		main.fxl.shower(f.x, 0.5, s, 9)
		if absf(main.hero_x - f.x) < f.r:
			main._hurt(float(d.dmg))
		for e in main.enemies.duplicate():
			if e.hp > 0.0 and absf(e.x - f.x) < f.r + 0.25:
				main._damage(e, float(d.foe) * (0.5 if main.is_boss(e.kind) else 1.0), "ice")
				if e.hp > 0.0 and not main.is_boss(e.kind):
					e.ice = maxf(e.ice, float(d.freeze))


func _voice(dt: float) -> void:
	hurry = maxf(0.0, hurry - dt)
	if warn > 0.0:
		warn -= dt
		if warn <= 0.0:
			warn = 0.0
			sleep = float(main.tuning.omens.voice.sleep)
			main.sfx.play("heart")
			_tell("ОНИ УСНУЛИ. БЕЙ!", Color(0.75, 1.0, 0.92))
	elif sleep > 0.0:
		sleep = maxf(0.0, sleep - dt)
		if sleep <= 0.0:
			hurry = float(main.tuning.omens.voice.awake)
			main.sfx.play("rage", 1.2, -6.0)
			_tell("ПРОСНУЛИСЬ!", Color(1.0, 0.6, 0.75))


## The beam of the dawn falls on x.
func shine(x: float) -> void:
	var full := float(main.tuning.omens.beam.time)
	beam = {"x": x, "t": full, "full": full, "bite": 0.0}
	main.sfx.play("star", 0.8)
	_tell("ЛУЧ РАССВЕТА! ВСТАНЬ В НЕГО", Color(1.0, 0.86, 0.45))


func _beam(dt: float) -> void:
	if beam.is_empty():
		return
	var d: Dictionary = main.tuning.omens.beam
	beam.t -= dt
	if lit():
		main.hp = minf(main.hp_max, main.hp + float(d.heal) * dt)
	beam.bite -= dt
	if beam.bite <= 0.0:
		beam.bite = 0.5
		for e in main.enemies.duplicate():
			if e.hp > 0.0 and absf(e.x - beam.x) < float(d.r):
				main._damage(e, float(d.burn) * 0.5, "burn", "flamer")
	if beam.t <= 0.0:
		beam = {}


## A train is announced; after the warning it comes along the track, towards dir.
func call_train(dir: float) -> void:
	train = {"dir": dir, "wait": float(_d().warn), "x": 0.0, "hit": {}, "safe": false, "past": false, "beep": 0.0}
	main.sfx.play("train")
	_tell("ПОЕЗД! РЫВОК!", Color(1.0, 0.85, 0.35))


func _train(dt: float) -> void:
	if train.is_empty():
		return
	var d: Dictionary = main.tuning.omens.train
	var tex: String = main.bg_pic.spec_.line.tex
	if train.wait > 0.0:
		train.wait -= dt
		train.x = main.hero_x - train.dir * float(d.from)
		train.beep -= dt
		if train.beep <= 0.0:
			train.beep = 0.4
			main.sfx.play("tick", 0.8, -4.0)
		return
	train.x += train.dir * float(d.speed) * dt
	main.bg_pic.train_at(tex, train.x, train.dir)
	main.shake = maxf(main.shake, 0.3)
	var long: float = main.bg_pic.trains[tex].len
	for e in main.enemies.duplicate():
		var in_front: float = (e.x - train.x) * train.dir
		if e.hp <= 0.0 or train.hit.has(e.seed) or in_front > 0.0 or in_front < -long:
			continue
		train.hit[e.seed] = true
		main.fxl.shower(e.x, 1.4, main.Shots.style("shotgun"), 8, train.dir)
		main._damage(e, float(d.foe) * (0.25 if main.is_boss(e.kind) else 1.0), "blast", "rifle")
	var to_hero: float = (main.hero_x - train.x) * train.dir
	if main.dash_t > 0.0 and to_hero < float(d.speed) * float(d.early):
		train.safe = true
	if not train.past and to_hero < -float(d.speed) * float(d.late):      # a little late still counts
		train.past = true
		if not train.safe:
			main._hurt(float(d.dmg))
	if to_hero < -long - 24.0:
		main.bg_pic.train_off(tex)
		train = {}


## The omen of the act on the ground and in the air. `l`: the effects layer, U: pixels in a world unit.
func draw_on(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	for f in falls:
		var u: float = 1.0 - f.t / f.full
		c.draw_set_transform(l.at(f.x, 0.02), 0.0, Vector2(1.0, 0.2))
		l.Living.spot(c, Vector2.ZERO, f.r * U, Color(0.45, 0.8, 1.0, 0.18 + 0.32 * u))
		c.draw_arc(Vector2.ZERO, f.r * U * (1.6 - 0.6 * u), 0.0, TAU, 40, Color(0.75, 0.95, 1.0, 0.9), 6.0)
		c.draw_set_transform(Vector2.ZERO)
	if not train.is_empty() and train.wait > 0.0:     # red light runs along the rails from where it will come
		for i in range(9):
			var u := fposmod(clock * 1.6 + i / 9.0, 1.0)
			var p: Vector2 = l.at(main.hero_x - train.dir * 11.0 * (1.0 - u), 0.03)
			var w: float = 0.42 * U * train.dir
			c.draw_polyline(PackedVector2Array([p + Vector2(-w, -0.16 * U), p, p + Vector2(-w, 0.16 * U)]), Color(1.0, 0.25, 0.15, 0.9 * sin(u * PI)), 9.0)
	if not beam.is_empty():
		var a: float = minf(1.0, minf(beam.t * 2.0, (beam.full - beam.t) * 3.0)) * (0.85 + 0.15 * sin(clock * 5.0))
		var r := float(main.tuning.omens.beam.r) * U
		var p: Vector2 = l.at(beam.x, 0.0)
		var top := Vector2(p.x + r * 0.7, p.y - 9.0 * U)
		for w in [1.0, 0.72, 0.42]:
			c.draw_polygon(PackedVector2Array([top - Vector2(r * 0.45 * w, 0), top + Vector2(r * 0.45 * w, 0), p + Vector2(r * w, 0), p - Vector2(r * w, 0)]),
				PackedColorArray([Color(1.0, 0.85, 0.45, 0.02 * a), Color(1.0, 0.85, 0.45, 0.02 * a), Color(1.0, 0.8, 0.35, 0.2 * a), Color(1.0, 0.8, 0.35, 0.2 * a)]))
		c.draw_set_transform(p, 0.0, Vector2(1.0, 0.2))
		l.Living.spot(c, Vector2.ZERO, r, Color(1.0, 0.82, 0.4, 0.32 * a))
		c.draw_arc(Vector2.ZERO, r, 0.0, TAU, 44, Color(1.0, 0.92, 0.6, 0.8 * a), 5.0)
		c.draw_set_transform(Vector2.ZERO)


## What falls and what sleeps, in front of the figures.
func draw_over(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	for f in falls:                                  # a long blue tooth, faster and faster
		var left: float = f.t / 0.32
		if left > 1.0:
			continue
		var p: Vector2 = l.at(f.x, 0.1 + 8.5 * left * (0.4 + 0.6 * left))
		var w := 0.2 * U
		c.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-w * 1.25, -1.62 * U), p + Vector2(w * 1.25, -1.62 * U)]), Color(0.03, 0.05, 0.12))
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -0.13 * U), p + Vector2(-w * 0.9, -1.56 * U), p + Vector2(w * 0.9, -1.56 * U)]), Color(0.5, 0.82, 1.0))
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.1, -0.3 * U), p + Vector2(-w * 0.72, -1.56 * U), p + Vector2(-w * 0.15, -1.56 * U)]), Color(0.9, 0.98, 1.0))
	if warn > 0.0 or sleep > 0.0:                    # rings of the broadcast
		var a: float = 0.5 if warn > 0.0 else 0.28
		for i in range(3):
			var u := fposmod(clock * 0.7 + i / 3.0, 1.0)
			c.draw_arc(l.at(main.hero_x, 5.5), (1.0 + 9.0 * u) * U, 0.0, TAU, 60, Color(0.6, 1.0, 0.92, a * (1.0 - u)), 5.0)
	if sleep > 0.0:
		for e in main.enemies:
			if e.hp <= 0.0 or not asleep(e):
				continue
			var tall := float(main.tuning[e.kind].height)
			for i in range(2):
				var u := fposmod(clock * 0.55 + i * 0.5 + e.seed, 1.0)
				l.letter(c, "z" if i == 0 else "Z", l.at(e.x + 0.3 + 0.35 * u, tall + 0.1 + 0.8 * u), int(22 + 14 * u), Color(0.8, 1.0, 0.96, 1.0 - u))
