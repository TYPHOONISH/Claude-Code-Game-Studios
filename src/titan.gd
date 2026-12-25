## The titans of the boss hunt: an infected so huge that only his shoulders and his head stand behind the arena, and two
## arms as long as the picture beat on its floor. The arms have to be broken first, then he bends down and the head is
## within reach. Everything he does is shown on the floor before it comes. After a blow the hand (later the head) lies on
## the floor for a while: that is when it is worth shooting at. Numbers: "titan" in assets/data/hunt.json.
## In the crowd (main.enemies) he is one unseen body that stands where the aimed part is, so every weapon works on him.
extends "res://src/hunt.gd"

const ARMS := ["arm_l", "arm_r"]
const ALL := ["arm_l", "head", "arm_r"]
const Art := preload("res://src/titan_art.gd")

var hands := {}                 # arm -> {x, y, gx, gy, pace, lie, pose, swing}: where it is, where it wants to be
var head := {}                  # {x, y, lie, jaw, hurt}
var torso := {}                 # {x, gx, pace}: where the body stands behind the platform
var globs: Array = []           # spat, on their way {x0, y0, x, t, full, r, dmg}
var art := Art.new()
var _big := false
var _crates := 0


## Is he one of the titans? A stage with "small" is the old fight against the walking one.
func vast() -> bool:
	return _big


func ids() -> Array:
	return ALL if _big else PARTS


func ids_of(q: Dictionary) -> Array:
	return ALL if q.has("titan") else PARTS


func hint(q: Dictionary, id: String) -> String:
	return d.titan.hints[id] if q.has("titan") else super.hint(q, id)


func habit(q: Dictionary) -> String:
	return q.titan.habit if q.has("titan") else super.habit(q)


func short(id: String) -> String:
	return d.titan.short[id] if _big else super.short(id)


## The middle of the arena.
func mid() -> float:
	return float(d.titan.wide) * 0.5


func begin() -> void:
	super.begin()
	_big = on() and b.has("titan") and not main.stage.m.get("small", false)
	globs.clear()
	hands = {}
	head = {}
	torso = {"x": mid(), "gx": mid(), "pace": 2.0}
	_crates = 0
	if _big:
		b = b.merged(b.titan, true)
		main.lane = float(d.titan.wide) - main.CAM_OVER
		main.hero_x = mid() - 2.0
		_next = float(d.titan.first)
		art.take(String(b.id))


func enter() -> void:
	if not _big:
		super.enter()
		return
	var life: float = float(d.hp) * float(d.titan.hp) * float(b.hp) * main.stage.hp(1)
	e = main._put_enemy(kind, mid(), 2.0, Color.WHITE, life)
	e.node.visible = false
	e.cd = 99.0
	e.face = -1
	main.coop.spawned(e, 2.0)
	for id in ALL:
		var m := life * float(d.titan.share[id])
		parts[id] = {"hp": m, "max": m, "broken": false}
	for id in ARMS:
		var s := side(id)
		hands[id] = {"x": mid() + s * 9.0, "y": 6.0, "gx": mid() + s * float(d.titan.hand[0]), "gy": float(d.titan.hand[1]), "pace": 3.0, "lie": 0.0, "pose": "open", "swing": 0.0, "hurt": 0.0}
	head = {"x": mid(), "y": -2.0, "gx": mid(), "gy": float(d.titan.high), "pace": 1.6, "lie": 0.0, "jaw": 0.0, "hurt": 0.0}
	torso = {"x": mid(), "gx": mid(), "pace": 2.0}
	_in = true
	main.buzz(120)
	main.shake = 1.0
	main.sfx.play("horn")
	main.sfx.later(0.6, "roar", 0.5)
	main.sfx.later(0.9, "boom", 0.6)


## -1 for the arm on the left of the picture, 1 for the other.
func side(arm: String) -> float:
	return -1.0 if arm == "arm_l" else 1.0


## Can this part be hurt now? The head only when both arms are gone.
func ready(id: String) -> bool:
	return id != "head" or broken("arm_l") and broken("arm_r")


func bared() -> bool:
	return lying(aimed()) if _big and not e.is_empty() else super.bared()


## Does this part lie on the floor?
func lying(id: String) -> bool:
	return float((head if id == "head" else hands[id]).lie) > 0.0


func worth(id: String) -> float:
	if not _big:
		return super.worth(id)
	return 0.0 if not ready(id) else float(d.titan.lie_worth) if lying(id) else float(d.titan.head_worth if id == "head" else d.titan.air_worth)


## The tapped part, otherwise what lies on the side he looks to, then what is near there.
func aimed() -> String:
	if not _big:
		return super.aimed()
	if want != "" and parts.has(want) and not broken(want) and ready(want):      # his own choice: he turns to it when he shoots
		return want
	var best := "head"
	var most := -99.0
	for id in ALL:
		if not parts.has(id) or broken(id) or not ready(id):
			continue
		var gap_x: float = (_at(id).x - main.hero_x) * main.hero_face
		var v := (0.0 if gap_x > -0.4 else -40.0) + (6.0 if lying(id) else 0.0) - absf(gap_x) * 0.3
		if v > most:
			most = v
			best = id
	return best


func _at(id: String) -> Vector2:
	var q: Dictionary = head if id == "head" else hands[id]
	return Vector2(float(q.x), float(q.y))


func spot(id: String) -> Vector2:
	if not _big:
		return super.spot(id)
	return _at(id) + Vector2(0.0, 0.0 if id == "head" else 0.55)


func strike(n: float, how: String) -> float:
	if not _big:
		return super.strike(n, how)
	if fin > 0.0 or change > 0.0:
		return 0.0
	var id := aimed()
	var p: Dictionary = parts[id]
	var hurt := minf(n * worth(id) * (1.0 + trophies() / 100.0), float(p.hp))
	var at := spot(id)
	(head if id == "head" else hands[id]).hurt = 1.0
	if _pop <= 0.0:
		_pop = 0.07
		main.fxl.blood(at.x + main.fxl.rnd(-0.5, 0.5), at.y + main.fxl.rnd(-0.3, 0.3), 3, signf(at.x - main.hero_x))
	p.hp -= hurt
	if p.hp <= 0.01:
		if id == "head":
			_end()
			return 0.0
		_break(id)
	return minf(hurt, float(e.hp) - 1.0)


## An arm is gone: he howls, the arena changes, and with the second one he bends down.
func _break(id: String) -> void:
	if not _big:
		super._break(id)
		return
	parts[id].broken = true
	parts[id].hp = 0.0
	if want == id:
		want = ""
	if not move.is_empty():
		move = {}
	globs.clear()
	main.moves.falls.clear()
	var at := spot(id)
	_spill(at, 24)
	main.fxl.gore(at.x, 5)
	main.fxl.boom(at.x, 2.0)
	main.sfx.play("gore", 0.6)
	main._floater(at.x, 4.2, Words.t(short(id)) + "!", Color(1.0, 0.8, 0.3))
	main.loot.append({"x": clampf(at.x, main.left_edge + 1.0, main.lane + main.CAM_OVER - 1.0), "kind": "medkit", "t": 0.0})
	hands[id].lie = 0.0
	hands[id].pose = "stump"
	_home(id)
	_change()
	if phase == 2:
		head.gy = float(d.titan.low)
		main.sfx.later(1.2, "roar", 0.45)


## Where this hand holds on to the platform when the body stands where it is going.
func _grip(id: String) -> float:
	return clampf(float(torso.gx) + side(id) * float(d.titan.hand[0]), main.left_edge + 0.9, main.lane + main.CAM_OVER - 0.9)


## The body goes with the arm that strikes or lies, with the head that bites, otherwise it keeps an eye on the hero.
func _follow() -> void:
	var to := mid() + clampf((main.hero_x - mid()) * 0.35, -2.4, 2.4)
	torso.pace = 1.8
	for id in ARMS:
		if not broken(id) and (lying(id) or not move.is_empty() and move.get("arm", "") == id):
			to = float(hands[id].gx) - side(id) * float(d.titan.reach)
			torso.pace = 5.0
	if head.lie > 0.0 or not move.is_empty() and move.d.kind == "bite":
		to = float(head.gx)
		torso.pace = 4.0
	torso.gx = clampf(to, mid() - 5.4, mid() + 5.4)


## Nothing comes off: the shoulder keeps within an arm's length of the busy hand, head and body are one piece.
func _join() -> void:
	var far := float(d.titan.stretch)
	for id in ARMS:
		if broken(id) or not lying(id) and move.get("arm", "") != id:
			continue
		var off: float = float(hands[id].x) - (float(torso.x) + side(id) * float(d.titan.shoulder))
		torso.x += off - clampf(off, -far, far)
	if head.lie > 0.0 or not move.is_empty() and move.d.kind == "bite":
		torso.x = head.x
	else:
		head.x = torso.x


## The hand goes back to the edge of the platform.
func _home(id: String) -> void:
	var h: Dictionary = hands[id]
	h.gx = _grip(id)
	h.gy = float(d.titan.hand[1]) + (1.6 if broken(id) else 0.0)
	h.pace = 4.0
	if h.pose != "stump":
		h.pose = "open"


# ---------------------------------------------------------------- what he does
func act(dt: float) -> void:
	if not _big:
		super.act(dt)
		return
	e.moving = false
	if fin > 0.0:
		return
	if change > 0.0:
		change -= dt
		return
	for id in ARMS:
		if hands[id].lie > 0.0:
			hands[id].lie -= dt
			if hands[id].lie <= 0.0:
				_home(id)
	if head.lie > 0.0:
		head.lie -= dt
	if not move.is_empty():
		_work(dt)
		return
	var calm: bool = head.lie <= 0.0
	if calm:
		head.gx = float(torso.gx)
		head.gy = float(d.titan.low if phase == 2 else d.titan.high)
		head.pace = 2.2
	_next -= dt
	if _next <= 0.0 and calm:
		_start(_pick())


func able(m: Dictionary) -> bool:
	if not _big:
		return super.able(m)
	if int(m.get("from", 0)) > phase or m.kind == "brood" and main.enemies.size() > 3:
		return false
	return not (m.kind in ["slam", "sweep"] and _free() == "")


## The hand that would strike now: the nearest one that is neither broken nor on the floor.
func _free(not_this := "") -> String:
	var best := ""
	for id in ARMS:
		if broken(id) or lying(id) or id == not_this:
			continue
		if best == "" or absf(hands[id].x - main.hero_x) < absf(hands[best].x - main.hero_x):
			best = id
	return best


func _pick() -> Dictionary:
	if not _big:
		return super._pick()
	var list: Array = b.moves.filter(able)
	if list.size() > 1:
		list = list.filter(func(m: Dictionary) -> bool: return m.id != _last)
	return list[main.rng.randi() % list.size()] if not list.is_empty() else {"id": "bite", "kind": "bite", "warn": 1.4, "dmg": 20, "r": 1.6, "rest": 2.4}


func _start(m: Dictionary) -> void:
	if not _big:
		super._start(m)
		return
	_last = m.id
	var arm := _free() if m.kind in ["slam", "sweep"] else ""
	move = {"d": m, "t": float(m.warn), "full": float(m.warn), "x": main.hero_x, "dir": 1.0, "i": 0, "arm": arm, "hit": false, "on": false, "way": 0.0}
	main.sfx.play("roar" if m.get("strong", false) else "rage", 0.6 if m.get("strong", false) else 0.8, -3.0)
	for v in b.get("voice", []):                 # every one of them also sounds like himself: steam, a bell, roots, chains
		main.sfx.later(float(v[2]), String(v[0]), float(v[1]), -2.0)
	match m.kind:
		"sweep":
			move.dir = -side(arm)
			move.x = mid() + side(arm) * (mid() - 1.2)
			hands[arm].pose = "flat"
		"slam":
			hands[arm].pose = "fist"
		"breath":
			move.dir = 1.0 if main.hero_x >= mid() else -1.0
		"columns":
			move.x = float(_column(main.hero_x) % 2)


## The strip of the floor x lies in, counted from the left.
func _column(x: float) -> int:
	return clampi(int((x - main.left_edge) / (float(d.titan.wide) / int(d.titan.columns))), 0, int(d.titan.columns) - 1)


func _work(dt: float) -> void:
	var m: Dictionary = move.d
	move.t -= dt
	var u: float = 1.0 - maxf(0.0, move.t) / float(move.full)
	match m.kind:
		"slam":
			var h: Dictionary = hands[move.arm]
			if move.t > float(move.full) * (1.0 - float(d.titan.track)):      # it follows him, then it is decided
				move.x = clampf(main.hero_x, main.left_edge + 1.0, main.lane + main.CAM_OVER - 1.0)
			h.gx = move.x
			h.gy = float(d.titan.lift) if move.t > 0.12 else 0.0
			h.pace = 7.0 if move.t > 0.12 else 60.0
			if move.t <= 0.0:
				_land(m, h)
				if int(move.i) + 1 < int(m.get("n", 1)):
					var other := _free()
					if other != "":
						hands[other].pose = "fist"
						move = {"d": m, "t": float(m.warn) * 0.8, "full": float(m.warn) * 0.8, "x": main.hero_x, "dir": 1.0, "i": int(move.i) + 1, "arm": other, "hit": false, "on": false, "way": 0.0}
						return
				_done(m)
		"bite":
			if move.t > float(move.full) * (1.0 - float(d.titan.track)):
				move.x = clampf(main.hero_x, main.left_edge + 1.4, main.lane + main.CAM_OVER - 1.4)
			head.gx = move.x
			head.gy = 4.0 if move.t > 0.14 else 1.5
			head.pace = 5.0 if move.t > 0.14 else 45.0
			head.jaw = u
			if move.t <= 0.0:
				head.lie = float(m.rest)
				head.gy = 1.5
				_crash(move.x, float(m.r), float(m.dmg))
				main.sfx.play("gore", 0.8)
				_done(m)
		"sweep":
			var h: Dictionary = hands[move.arm]
			if move.t > 0.0:
				h.gx = move.x
				h.gy = 0.3
				h.pace = 9.0
				return
			if not move.on:
				move.on = true
				main.sfx.play("dash", 0.6)
			var step := float(m.speed) * dt
			move.way += step
			h.x += float(move.dir) * step
			h.gx = h.x
			h.y = 0.3
			main.shake = maxf(main.shake, 0.25)
			if int(move.way * 1.6) != int((move.way - step) * 1.6):
				main.fxl.dust(h.x, -float(move.dir), 2.6)
			if not move.hit and absf(main.hero_x - float(h.x)) < float(d.titan.sweep):
				if main.dash_t > 0.0:                    # he has gone through under it
					move.hit = true
				elif main.inv <= 0.0:
					move.hit = true
					main._hurt(float(m.dmg))
					main.pull_v = float(move.dir) * 9.0
			if move.way >= float(d.titan.wide) * 0.72:
				h.lie = float(m.rest)
				_done(m)
		"spit":
			head.jaw = u
			if move.t <= 0.0:
				_spit(m)
				_done(m)
		"breath":
			head.jaw = 1.0
			head.gx = float(torso.gx)
			if move.t > 0.0:
				return
			if not move.on:
				move.on = true
				main.sfx.play("fire" if m.look == "fire" else "boom", 0.6)
				main.shake = 1.0
			for i in range(2):
				var x: float = mid() + float(move.dir) * main.fxl.rnd(0.4, float(d.titan.breath))
				_burst({"x": x, "look": m.look, "dir": move.dir})
			if not move.hit and danger_side(main.hero_x):
				move.hit = true
				main._hurt(float(m.dmg))
			if move.t < -0.9:
				head.jaw = 0.0
				_done(m)
		"columns":
			if move.t > 0.0:
				return
			var one := float(d.titan.wide) / int(d.titan.columns)
			for i in range(int(d.titan.columns)):
				if i % 2 != int(move.x):
					continue
				for k in range(3):
					marks.append({"x": main.left_edge + (i + 0.2 + 0.3 * k) * one, "t": -0.03 * k, "look": m.look, "dir": 1.0, "h": main.rng_fx.randf_range(0.9, 1.3), "fresh": true})
			main.shake = 1.0
			main.sfx.play("horn" if m.look == "bell" else "slam", 0.7)
			if _column(main.hero_x) % 2 == int(move.x):
				main._hurt(float(m.dmg))
			move.i = int(move.i) + 1
			if int(move.i) < int(m.n):                   # and now the other ones
				move.x = 1.0 - float(move.x)
				move.t = float(m.warn) * 0.95
				move.full = move.t
			else:
				_done(m)
		"brood":
			if move.t <= 0.0:
				for i in range(int(m.n)):
					main._spawn("walker")
				_done(m)


func _done(m: Dictionary) -> void:
	move = {}
	if head.lie <= 0.0 and m.kind != "spit":
		head.jaw = 0.0
	_next = float(m.rest) * 0.55 + main.rng.randf_range(d.titan.gap[0], d.titan.gap[1]) * float(d.gap_phase[phase])


## A fist comes down and stays for a while.
func _land(m: Dictionary, h: Dictionary) -> void:
	h.x = move.x
	h.y = 0.0
	h.gx = h.x
	h.gy = 0.0
	h.lie = float(m.rest)
	h.pose = "flat"
	_crash(h.x, float(m.r), float(m.dmg))


func _crash(x: float, r: float, dmg: float) -> void:
	main.shake = 1.0
	main.buzz(60)
	main.bg_pic.startle()
	main.sfx.play("slam", 0.7)
	main.sfx.play("boom", 0.9, -5.0)
	main.fxl.slam(x, r)
	for i in range(5):
		_burst({"x": x + (i - 2) * r * 0.45, "look": "slam", "dir": 1.0})
	if absf(main.hero_x - x) < r:
		main._hurt(dmg)


func _spit(m: Dictionary) -> void:
	main.sfx.play("gore", 1.3)
	for i in range(int(m.n)):
		var x := clampf(main.hero_x + float((i + 1) / 2) * (2.3 if i % 2 == 0 else -2.3), main.left_edge + 0.6, main.lane + main.CAM_OVER - 0.6)
		globs.append({"x0": head.x, "y0": head.y - 0.7, "x": x, "t": 0.0, "full": 1.0 + 0.09 * i, "r": float(m.r), "dmg": float(m.dmg), "lay": i == 0})


## Is x under the breath? It ends short of the edge, so there is a way out on both sides.
func danger_side(x: float) -> bool:
	var way: float = (x - mid()) * float(move.dir)
	return way > 0.3 and way < float(d.titan.breath)


func band() -> Array:
	return [] if _big else super.band()


func danger(x: float) -> bool:
	if not _big:
		return super.danger(x)
	for z in zones:
		if z.k in ["fire", "acid"] and absf(x - float(z.x)) < float(z.w) + 0.3:
			return true
	for f in main.moves.falls:
		if absf(x - float(f.x)) < float(f.r) + 0.25:
			return true
	for g in globs:
		if absf(x - float(g.x)) < float(g.r) + 0.15:
			return true
	if move.is_empty():
		return false
	match move.d.kind:
		"slam", "bite": return absf(x - float(move.x)) < float(move.d.r) + 0.25
		"breath": return danger_side(x)
		"columns": return _column(x) % 2 == int(move.x) or _column(x - 0.3) % 2 == int(move.x) or _column(x + 0.3) % 2 == int(move.x)
		"sweep":
			var h: Dictionary = hands[move.arm]
			var from: float = float(h.x) if move.on else float(move.x)
			return (x - from) * float(move.dir) > -1.4 and (x - float(move.x)) * float(move.dir) < float(d.titan.wide) * 0.72 + 1.5
	return false


## Is the sweeping hand so near that only a dash helps?
func must_dash() -> bool:
	return _big and not move.is_empty() and move.d.kind == "sweep" and move.on and not move.hit \
			and (main.hero_x - float(hands[move.arm].x)) * float(move.dir) > 0.0 and absf(main.hero_x - float(hands[move.arm].x)) < 2.6


## What the player should do now, one short line.
func word() -> String:
	if e.is_empty() or fin > 0.0 or change > 0.0:
		return ""
	if not move.is_empty() and move.d.kind == "sweep":
		return "РЫВОК СКВОЗЬ РУКУ!"
	if advice() != 0.0:
		return "УХОДИ!"
	if lying(aimed()):
		return "БЕЙ, ПОКА ЛЕЖИТ!"
	return "СЛОМАЙ ОБЕ РУКИ" if phase < 2 else "ДОБЕЙ ГОЛОВУ"


func tick(dt: float) -> void:
	super.tick(dt)
	if not _big or e.is_empty():
		return
	_follow()
	torso.x = lerpf(torso.x, torso.gx, minf(1.0, float(torso.pace) * dt))
	for id in ARMS:                                  # a free hand keeps its hold; too far from the shoulder it takes a new one
		var h: Dictionary = hands[id]
		if h.pose == "open" and h.lie <= 0.0 and absf(float(h.gx) - _grip(id)) > 1.5:
			h.gx = _grip(id)
			h.pace = 7.0
		_go(h, dt)
	_go(head, dt)
	_join()
	for g in globs.duplicate():
		g.t += dt
		if g.t >= float(g.full):
			globs.erase(g)
			main.fxl.blood(g.x, 0.2, 4)
			main.sfx.play("gore", 1.5, -8.0)
			if absf(main.hero_x - float(g.x)) < float(g.r):
				main._hurt(float(g.dmg))
			if g.lay:
				zones.append({"k": "acid", "x": g.x, "w": float(d.titan.acid.w), "t": 0.0, "warn": 0.0})
	for z in zones.duplicate():
		if z.k == "acid":
			z.t += dt
			if z.t > float(d.titan.acid.burn):
				zones.erase(z)
			elif _bite <= 0.0 and absf(main.hero_x - float(z.x)) < float(z.w):
				_bite = float(d.titan.acid.every)
				main._hurt(float(d.titan.acid.dmg))
	if float(e.hp) > 0.0:
		var now := aimed()
		e.x = _at(now).x
		e.hit = float(d.titan.hit.head if now == "head" else d.titan.hit.arm)


## Every other crate heals.
func _crate() -> String:
	_crates += 1
	return "medkit" if _big and _crates % 2 == 1 else super._crate()


func _go(q: Dictionary, dt: float) -> void:
	var k := minf(1.0, float(q.pace) * dt)
	q.x = lerpf(q.x, q.gx, k)
	q.y = lerpf(q.y, q.gy, k)
	q.hurt = maxf(0.0, float(q.hurt) - dt * 6.0)


func _dying(dt: float) -> void:
	if not _big:
		super._dying(dt)
		return
	main.inv = maxf(main.inv, 0.2)
	globs.clear()
	var was := fin
	fin -= dt
	head.jaw = 1.0
	head.gy = 1.6 if fin > 1.2 else -3.0
	head.pace = 1.2 if fin > 1.2 else 3.0
	if int(was * 4.0) != int(fin * 4.0) and fin > 0.3:
		var at := Vector2(float(head.x) + main.rng_fx.randf_range(-1.6, 1.6), float(head.y) + main.rng_fx.randf_range(-1.2, 1.4))
		_spill(at, 16)
		main.sfx.play("gore", main.rng_fx.randf_range(0.5, 0.8))
		main.shake = maxf(main.shake, 0.7)
	if fin <= 0.0:
		fin = 0.0
		after = 2.2
		e.x = head.x
		main.fxl.boom(float(head.x), 3.6)
		main.sfx.play("boom", 0.5)
		main.shake = 1.0
		main.buzz(150)
		e.hp = 0.0
		main._killed(e, "grenade", "grenade")


# ---------------------------------------------------------------- the picture
func lean() -> float:
	if not _big:
		return super.lean()
	return 1.1 if fin > 0.0 else 1.0


func look() -> float:
	if not _big:
		return super.look()
	return (mid() - main.hero_x) * 0.6


func draw_on(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not _big:
		super.draw_on(c, l, U, clock)
		return
	art.deep(c, l, U, clock, self)
	if not e.is_empty() and (float(e.hp) > 0.0 or after > 0.0):
		art.body(c, l, U, clock, self)
	art.stage(c, l, U, self)
	_floor(c, l, U, clock)
	for z in zones:
		if z.k == "acid":
			var a := minf(1.0, float(z.t) * 5.0) * clampf((float(d.titan.acid.burn) - float(z.t)) * 2.0, 0.0, 1.0)
			c.draw_set_transform(l.at(z.x, 0.0), 0.0, Vector2(1.0, 0.2))
			l.Living.spot(c, Vector2.ZERO, float(z.w) * U, Color(Color(String(b.tone)).darkened(0.35), 0.85 * a))
			l.Living.spot(c, Vector2(0.1 * U, 0.0), float(z.w) * U * (0.6 + 0.05 * sin(clock * 5.0)), Color(Color(String(b.tone)).lightened(0.25), 0.8 * a))
			c.draw_set_transform(Vector2.ZERO)
	for g in globs:
		_ring(c, l, U, clock, float(g.x), float(g.r), float(g.t) / float(g.full))
	if not move.is_empty() and move.t > 0.0:
		var u: float = 1.0 - move.t / move.full
		match move.d.kind:
			"slam", "bite": _ring(c, l, U, clock, float(move.x), float(move.d.r), u)
			"breath": _warn(c, l, U, clock, mid() + float(move.dir) * 0.3, mid() + float(move.dir) * float(d.titan.breath), u)
			"sweep": _warn(c, l, U, clock, float(move.x), float(move.x) + float(move.dir) * float(d.titan.wide) * 0.72, u)
			"columns":
				var one := float(d.titan.wide) / int(d.titan.columns)
				for i in range(int(d.titan.columns)):
					if i % 2 == int(move.x):
						_warn(c, l, U, clock, main.left_edge + i * one, main.left_edge + (i + 1) * one, u)
	for id in ARMS:
		if not e.is_empty() and float(e.hp) > 0.0 and not _over(id):
			art.arm(c, l, U, clock, self, id)


## Is this hand before the figures? While it strikes, not while it lies or hangs raised over the hero.
func _over(id: String) -> bool:
	return not move.is_empty() and move.get("arm", "") == id and hands[id].lie <= 0.0 and float(hands[id].y) < 2.6


## The round shadow of what comes down there.
func _ring(c: CanvasItem, l: Node2D, U: float, clock: float, x: float, r: float, u: float) -> void:
	c.draw_set_transform(l.at(x, 0.0), 0.0, Vector2(1.0, 0.24))
	c.draw_circle(Vector2.ZERO, r * U, Color(0.9, 0.08, 0.05, 0.2 + 0.08 * sin(clock * 16.0)))
	c.draw_circle(Vector2.ZERO, r * U * clampf(u, 0.05, 1.0), Color(0.1, 0.0, 0.02, 0.55))
	c.draw_arc(Vector2.ZERO, r * U, 0.0, TAU, 48, Color(1.0, 0.6, 0.25, 0.95), 9.0)
	c.draw_set_transform(Vector2.ZERO)


func _warn(c: CanvasItem, l: Node2D, U: float, clock: float, x0: float, x1: float, u: float) -> void:
	c.draw_colored_polygon(_strip(l, x0, x1, U), Color(1.0, 0.14, 0.08, 0.24 + 0.08 * sin(clock * 14.0)))
	c.draw_colored_polygon(_strip(l, x0, lerpf(x0, x1, clampf(u, 0.02, 1.0)), U), Color(1.0, 0.22, 0.08, 0.36))
	for x in [x0, x1]:
		c.draw_line(l.at(x, 0.02) + Vector2(0, -0.2 * U), l.at(x, 0.02) + Vector2(0, 0.2 * U), Color(1.0, 0.75, 0.35, 0.95), 7.0)


func draw_over(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not _big:
		super.draw_over(c, l, U, clock)
		return
	if not e.is_empty() and float(e.hp) > 0.0:
		for id in ARMS:
			if _over(id):
				art.arm(c, l, U, clock, self, id)
	for g in globs:
		var u: float = float(g.t) / float(g.full)
		var p: Vector2 = l.at(lerpf(g.x0, g.x, u), lerpf(g.y0, 0.1, u) + 2.2 * sin(u * PI))
		c.draw_circle(p, 0.3 * U, Color(0.05, 0.01, 0.04))
		c.draw_circle(p, 0.25 * U, Color(String(b.tone)))
		c.draw_circle(p + Vector2(-0.08, -0.09) * U, 0.09 * U, Color(1, 1, 1, 0.7))
	_blows(c, l, U, clock)


func draw_light(c: CanvasItem, l: Node2D, U: float, clock: float) -> void:
	if not _big:
		super.draw_light(c, l, U, clock)
		return
	if e.is_empty() or float(e.hp) <= 0.0:
		return
	var tone := Color(String(b.tone))
	l._dot(c, l.at(head.x, float(head.y) - 0.6), 2.2 * U, Color(tone, 0.12 + 0.4 * float(head.jaw)))
	if not move.is_empty() and move.d.kind == "breath" and move.t <= 0.0:
		for i in range(5):
			l._dot(c, l.at(mid() + float(move.dir) * (1.0 + i * 1.8), 0.8), 2.2 * U, Color(tone, 0.4 + 0.1 * sin(clock * 17.0 + i)))
	for g in globs:
		var u: float = float(g.t) / float(g.full)
		l._dot(c, l.at(lerpf(g.x0, g.x, u), lerpf(g.y0, 0.1, u) + 2.2 * sin(u * PI)), 0.8 * U, Color(tone, 0.5))
