## The big abilities: a robot the hero sits in, an air strike, a turret, a drone, a dome and a stop of time.
## One of them is taken into a fight; kills and time charge it. Numbers and names: assets/data/abilities.json.
## In a game for two every phone counts what its own player has called; the other one gets the pictures (`fake`).
extends Node

const Words := preload("res://src/words.gd")
const EnemyCast := preload("res://src/enemy_cast.gd")
const PATH := "res://assets/data/abilities.json"
const DROP := 0.55              # s the robot and the turret fall
const CLIMB := 0.7              # s until the glass closes over the hero

var main: Node3D
var d := {}
var charge := 0.0               # 0..1
var mech := {}                  # the robot with my hero in it: {t, full, hp, hpmax, phase, pt, ...}
var things: Array = []          # turrets and drones, mine and the mate's: {kind, x, y, t, full, cd, face, kick, fake}
var bombs: Array = []           # {x, y, t, fake}
var rockets: Array = []         # {x, y, vx, vy, t, to, fake}
var dome := {}                  # {x, t, full, tick, fake}
var frozen := 0.0               # s the time still stands for the dead
var plane := -1.0               # s since the bomber came in, -1 when there is none
var plane_x := 0.0


func _init() -> void:
	read_words()


## Reads the data in the language that is on.
func read_words() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(PATH)))


# ---------------------------------------------------------------- what the player has
## Has the story brought this ability already?
func has(id: String) -> bool:
	if main.admin:
		return true
	var a: String = d.list[id].after
	if not a.ends_with("*"):
		return main.won(a)
	for c in main.meta.d.chapters:               # "city_*": the first stage of that location
		if c.id == a.trim_suffix("_*"):
			return main.won(c.missions[0])
	return false


## The stage that brings it, in words.
func brought_by(id: String) -> String:
	for c in main.meta.d.chapters:
		if c.id == String(d.list[id].after).get_slice("_", 0):
			return c.name
	return ""


func open() -> Array:
	return d.order.filter(func(id: String) -> bool: return has(id))


## The ability taken into the next fight, "" when there is none yet.
func chosen() -> String:
	var id: String = main.meta.s.ability
	if d.list.has(id) and has(id):
		return id
	var all := open()
	return all.back() if not all.is_empty() else ""


func choose(id: String) -> void:
	if has(id):
		main.meta.s.ability = id


## The next one of those that are open, for the button before a fight.
func turn() -> void:
	var all := open()
	if not all.is_empty():
		main.meta.s.ability = all[(all.find(chosen()) + 1) % all.size()]


## The first ability the player has not been told about, "" when there is nothing new.
func news() -> String:
	for id in d.order:
		if has(id) and not main.meta.s.told.has(id):
			return id
	return ""


func level(id: String) -> int:
	return 1 + main.upgrade_level("ab_" + id)


func cost(id: String) -> int:
	return int(d.level.costs[mini(level(id) - 1, d.level.costs.size() - 1)])


func full(id: String) -> bool:
	return level(id) >= int(d.level.max)


## The location to finish for the next level, "" when it can be bought now.
func waits(id: String) -> String:
	return main.cap_place(level(id), int(d.level.max))


## Pays for the next level. False when it is not open, at its top, or too dear.
func train(id: String) -> bool:
	if not has(id) or full(id) or waits(id) != "" or main.total_coins < cost(id):
		return false
	main.total_coins -= cost(id)
	main.upgrades["ab_" + id] = level(id)
	main._write_save()
	return true


func _grow(id: String, what: String) -> float:
	return 1.0 + float(d.level[what]) * (level(id) - 1)


func time_of(id: String) -> float:
	return float(d.list[id].time) * _grow(id, "time")


func hp_of(id: String) -> float:
	return float(d.list[id].get("hp", 0)) * _grow(id, "hp") * (main.hp_max / float(main.tuning.hero.hp_max))


## Its damage is worth as much as the best weapon taken along.
func might(id: String) -> float:
	var best := 1.0
	for it in main.loadout:
		best = maxf(best, main.dmg_mult(it))
	return best * _grow(id, "dmg")


# ---------------------------------------------------------------- the charge
func clear() -> void:
	charge = float(d.charge.start)
	_leave()
	if mech.has("node"):
		mech.node.queue_free()
	mech = {}
	things.clear()
	bombs.clear()
	rockets.clear()
	dome = {}
	frozen = 0.0
	plane = -1.0


## Is something of mine at work, so that the charge waits?
func busy() -> bool:
	return not mech.is_empty() or plane >= 0.0 and plane < 90.0 or not dome.is_empty() and not dome.fake or frozen > 0.0 or things.any(func(q: Dictionary) -> bool: return not q.fake)


func earn(points: float) -> void:
	var id := chosen()
	if id == "" or busy():
		return
	var was := charge
	charge = minf(1.0, charge + points * (1.0 + main.trail.v("charge")) / float(d.list[id].need))
	if was < 1.0 and charge >= 1.0:
		main.sfx.play("level", 1.2)
		main._floater(main.hero_x, 4.0, String(d.list[id].name).to_upper(), Color(0.45, 0.9, 1.0))


func killed(e: Dictionary) -> void:
	earn(float(d.charge.big if main.is_big(e.kind) else d.charge.kill))


## 0..1 of what is running now, for the ring of the button.
func left() -> float:
	if not mech.is_empty():
		return clampf(mech.t / mech.full, 0.0, 1.0)
	if not dome.is_empty() and not dome.fake:
		return dome.t / dome.full
	if frozen > 0.0:
		return frozen / time_of("stasis")
	for q in things:
		if not q.fake:
			return clampf(q.t / q.full, 0.0, 1.0)
	return 0.0


## Calls the ability. False when it is not charged.
func use() -> bool:
	var id := chosen()
	if id == "" or charge < 1.0 or busy() or main.mode != "play" or main.coop.down:
		return false
	charge = 0.0
	main.buzz(90)
	main.meta.add("gear")
	main.sfx.play("horn")
	main._floater(main.hero_x, 3.2, String(d.list[id].name).to_upper() + "!", Color(0.45, 0.9, 1.0))
	match id:
		"mech": _call_mech()
		"turret": _put("turret", main.hero_x + main.hero_face * 1.6, false)
		"drone": _put("drone", main.hero_x, false)
		"strike": _bomb(main.cam.position.x, false)
		"dome": _shut(main.hero_x, time_of("dome"), false)
		"stasis": stop_time(time_of("stasis"), false)
	return true


# ---------------------------------------------------------------- the robot
## Is my hero in the robot (or just getting in)?
func riding() -> bool:
	return not mech.is_empty()


func _call_mech() -> void:
	var a: Dictionary = d.list.mech
	mech = {"node": _body(), "phase": "fall", "pt": DROP, "t": time_of("mech"), "full": time_of("mech"), "hp": hp_of("mech"), "hpmax": hp_of("mech"),
		"fire": 0.0, "rocket": 0.0, "salvo": 0, "gap": 0.0, "stomp": 0.0, "px": main.hero_x, "flash": 0.0, "side": 0, "beep": 0.0}
	main.hero_x = clampf(main.hero_x, main.left_edge + 1.6, main.lane + main.CAM_OVER - 1.6)
	mech.px = main.hero_x
	main.web_t = 0.0
	main.reload_t = 0.0
	main.coop.tell(["mech", "in", snappedf(mech.hpmax, 1.0)])
	if a.has("land"):
		main.sfx.play("fire", 0.6)


func _body() -> Node3D:
	var n: Node3D = EnemyCast.new()
	n.setup("mech", float(d.list.mech.height))
	main._add_shadow(n, 2.4)
	main.add_child(n)
	n.position = Vector3(main.hero_x, 14.0, 0.02)
	return n


## Whatever strikes my hero strikes the robot.
func take(dmg: float) -> void:
	if mech.phase != "run":
		return
	mech.hp -= dmg
	if mech.flash <= 0.0:
		mech.flash = 0.12
		main.sfx.play("shell", 0.8)
		main.shake = maxf(main.shake, 0.25)
		main.fxl.clang(main.hero_x + main.rng_fx.randf_range(-0.6, 0.6), main.rng_fx.randf_range(1.2, 3.4), -float(main.hero_face))


## Instead of main._hero_update while the hero sits in the robot.
func drive(dt: float) -> void:
	var a: Dictionary = d.list.mech
	main.inv = 0.0
	main.dash_t = 0.0
	main.fire_cd = 0.0
	main.calm_t = 0.0
	main.rage_t = maxf(0.0, main.rage_t - dt)
	main.moving = false
	if main.ui.consume("rage"):
		main.go_wild()
	mech.flash = maxf(0.0, mech.flash - dt)
	mech.pt -= dt
	match mech.phase:
		"fall":
			if mech.pt <= 0.0:
				mech.phase = "climb"
				mech.pt = CLIMB
				_quake(main.hero_x, float(a.land), float(a.land_radius), "mech")
			return
		"climb":
			if mech.pt <= 0.0:
				mech.phase = "run"
				main.sfx.play("rack", 0.6)
				main.fxl.sparkle(main.hero_x, 2.6, Color(0.4, 0.9, 1.0))
			return
	mech.t -= dt
	if mech.t < 5.0:                             # it counts its last seconds
		mech.beep -= dt
		if mech.beep <= 0.0:
			mech.beep = 0.5 if mech.t > 2.0 else 0.22
			main.sfx.play("tink", 1.6)
	if mech.t <= 0.0 or mech.hp <= 0.0:
		_burst()
		return
	var go: float = main.axis()
	main.moving = absf(go) > 0.1
	main.hero_x = clampf(main.hero_x + go * float(a.speed) * dt, main.left_edge + 1.4, main.lane + main.CAM_OVER - 1.4)
	if main.moving:
		main.walk_t += dt
		main.hero_face = 1 if go > 0.0 else -1
	mech.stomp -= dt
	if mech.stomp <= 0.0 and main.moving:
		mech.stomp = float(a.stomp.cd)
		main.shake = maxf(main.shake, 0.16)
		main.sfx.play("slam", 1.5, -9.0)
		main.fxl.dust(main.hero_x, float(main.hero_face), 2.0)
		_hit_around(main.hero_x, float(a.stomp.radius), float(a.stomp.dmg) * might("mech"), "mech")
	var foe: Dictionary = main._nearest_enemy()
	mech.fire -= dt
	mech.rocket = maxf(0.0, mech.rocket - dt)
	if main.fire_held() and not foe.is_empty():
		main.hero_face = 1 if foe.x >= main.hero_x else -1
	if main.fire_held() and mech.fire <= 0.0:
		mech.fire = float(a.rate) / (float(main.meta.d.rage.rate) if main.rage_t > 0.0 else 1.0)
		blue(main.hero_x, main.hero_face, false)
		main.coop.tell(["blue"])
	if main.dash_pressed() and mech.rocket <= 0.0:
		mech.rocket = float(a.rocket.cd)
		mech.salvo = int(a.rocket.count)
		mech.gap = 0.18
	if mech.salvo > 0:
		mech.gap -= dt
		if mech.gap <= 0.0:
			mech.gap = float(a.rocket.gap)
			mech.salvo -= 1
			var foes: Array = main.enemies.filter(func(e: Dictionary) -> bool: return e.hp > 0.0 and main.in_view(e.x))
			var to: float = main.hero_x + main.hero_face * (4.0 + mech.salvo)
			if not foes.is_empty():
				to = foes[mech.salvo % foes.size()].x + main.rng_fx.randf_range(-0.4, 0.4)
			launch(main.hero_x, main.hero_face, to, false)
			main.coop.tell(["rocket", snappedf(to, 0.01)])


## A blue charge from the cannon of a robot at x: its barrels fire in turn.
func blue(x: float, face: int, fake: bool) -> void:
	var a: Dictionary = d.list.mech
	var body: Node3D = mech.get("node") if not fake else main.coop.mate.get("mech_body", {}).get("node")
	if body == null:
		return
	var tip: Vector2 = body.fire()
	var mz := Vector2(x + face * tip.x, tip.y)
	main.fxl.flash(mz.x, mz.y, float(face), "plasma", "mech")
	main.sfx.play("plasma", 0.8, -4.0 if not fake else -9.0)
	main.bg_pic.flare(mz.x, mz.y, Color(0.35, 0.75, 1.0), 9.0, 2.6)
	main.bullets.append({"x": x + face * 0.4, "x0": mz.x, "y": mz.y, "base": mz.y, "slope": main.aim_slope(mz.x, mz.y, face), "off": 0.0, "v": face * float(a.shot_speed),
		"life": (float(a.range) + 1.0) / float(a.shot_speed), "age": 0.0, "gun": "mech", "dmg": 0.0 if fake else float(a.dmg) * might("mech"), "pierce": int(a.pierce), "hit": [], "fake": fake, "look": "mech"})


## A rocket goes up from the shoulder and falls on `to`.
func launch(x: float, face: int, to: float, fake: bool) -> void:
	main.sfx.play("fire", main.rng_fx.randf_range(0.95, 1.15), -4.0)
	rockets.append({"x": x - face * 0.3, "y": 4.1, "x0": x - face * 0.3, "to": to, "t": 0.0, "full": 0.62 + absf(to - x) * 0.035, "fake": fake})


## The robot is done: the hero jumps out and it blows up.
func _burst() -> void:
	var a: Dictionary = d.list.mech
	main.coop.tell(["mech", "out"])
	_quake(main.hero_x, float(a.blast), float(a.blast_radius), "mech")
	main.sfx.play("boom", 0.8)
	main.fxl.boom(main.hero_x, float(a.blast_radius))
	main.bg_pic.flare(main.hero_x, 1.6, Color(1.0, 0.6, 0.2), 16.0, 7.0, 5.0)
	main.shots.burst(main.hero_x, 2.2, main.Shots.style("mech"), 14, 1.0, 1.2, 1.4)
	mech.node.queue_free()
	mech = {}
	_leave()


func _leave() -> void:
	if main == null or main.hero == null:
		return
	main.inv = 1.6
	main.dash_t = 0.0


# ---------------------------------------------------------------- the others
func _hit_around(x: float, r: float, dmg: float, by: String) -> void:
	for e in main.enemies.duplicate():
		if e.hp > 0.0 and absf(e.x - x) < r:
			main._damage(e, dmg, "grenade", by)


## Something heavy comes down at x.
func _quake(x: float, dmg: float, r: float, by: String) -> void:
	main.shake = 1.0
	main.buzz(90)
	main.sfx.play("slam")
	main.fxl.slam(x, r)
	main.bg_pic.startle()
	_hit_around(x, r, dmg * might(by), by)


func _put(kind: String, x: float, fake: bool, t := -1.0) -> void:
	x = clampf(x, main.left_edge + 0.8, main.lane + main.CAM_OVER - 0.8)
	t = t if t > 0.0 else time_of(kind)
	things.append({"kind": kind, "x": x, "y": 12.0 if kind == "turret" else 3.6, "fall": DROP if kind == "turret" else 0.0, "t": t, "full": t, "cd": 0.6, "face": main.hero_face, "kick": 0.0, "fake": fake})
	if not fake:
		main.coop.tell(["thing", kind, snappedf(x, 0.01), snappedf(t, 0.1)])


func _bomb(x: float, fake: bool) -> void:
	plane = 0.0
	plane_x = x
	main.sfx.play("engine")
	var a: Dictionary = d.list.strike
	var w: float = main.cam_half_w() - 0.8
	for i in range(int(a.bombs)):
		bombs.append({"x": x - w + (i + 0.5) * w * 2.0 / int(a.bombs), "t": 0.75 + i * float(a.gap), "fake": fake})
	if not fake:
		main.coop.tell(["bombs", snappedf(x, 0.01)])


func _shut(x: float, t: float, fake: bool) -> void:
	dome = {"x": x, "t": t, "full": t, "tick": 0.0, "fake": fake, "hit": 0.0}
	main.sfx.play("tesla", 0.7)
	if not fake:
		main.coop.tell(["dome", snappedf(x, 0.01), snappedf(t, 0.1)])


## Time stands still for the dead.
func stop_time(t: float, fake: bool) -> void:
	frozen = maxf(frozen, t)
	main.sfx.play("void", 0.7)
	main.fxl.sparkle(main.hero_x, 1.6, Color(0.7, 0.5, 1.0))
	if not fake:
		main.coop.tell(["stasis", snappedf(t, 0.1)])


## Does this one stand still now? The great ones wake up sooner.
func held(e: Dictionary) -> bool:
	if frozen <= 0.0:
		return false
	return not main.is_boss(e.kind) or frozen > float(d.list.stasis.time) * (1.0 - float(d.list.stasis.boss))


## Blows on whoever stands in the stopped time hurt more.
func wound() -> float:
	return float(d.list.stasis.wound) if frozen > 0.0 else 1.0


## Is x under the dome? Nothing reaches whoever stands there.
func sheltered(x: float) -> bool:
	return not dome.is_empty() and absf(x - dome.x) < float(d.list.dome.radius)


# ---------------------------------------------------------------- time
func tick(dt: float) -> void:
	earn(float(d.charge.second) * dt)
	frozen = maxf(0.0, frozen - dt)
	if plane >= 0.0:
		plane += dt
		if plane > 3.0:
			plane = -1.0
	_bombs_update(dt)
	_rockets_update(dt)
	_dome_update(dt)
	for q in things.duplicate():
		_thing_update(q, dt)


func _bombs_update(dt: float) -> void:
	var a: Dictionary = d.list.strike
	for b in bombs.duplicate():
		b.t -= dt
		if b.t > 0.0:
			continue
		bombs.erase(b)
		_blow(b.x, float(a.radius), float(a.dmg), "strike", b.fake)


## Every phone sees the blast, only the one who called it counts the harm.
func _blow(x: float, r: float, dmg: float, by: String, fake: bool) -> void:
	main.sfx.play("boom", main.rng_fx.randf_range(0.9, 1.15), -3.0)
	main.shake = maxf(main.shake, 0.6)
	main.fxl.boom(x, r)
	main.bg_pic.flare(x, 1.0, Color(1.0, 0.6, 0.2), 12.0, 5.0, 4.0)
	if not fake:
		main.elements.knock(x - r, x + r, 999.0)
		_hit_around(x, r, dmg * might(by), by)


func _rockets_update(dt: float) -> void:
	var a: Dictionary = d.list.mech.rocket
	for r in rockets.duplicate():
		r.t += dt
		var u: float = clampf(r.t / r.full, 0.0, 1.0)
		r.x = lerpf(r.x0, r.to, u * u * (3.0 - 2.0 * u))
		r.y = lerpf(4.1, 0.5, u) + sin(u * PI) * 2.6
		if u >= 1.0:
			rockets.erase(r)
			_blow(r.x, float(a.radius), float(a.dmg), "mech", r.fake)


func _dome_update(dt: float) -> void:
	if dome.is_empty():
		return
	var a: Dictionary = d.list.dome
	dome.t -= dt
	dome.hit = maxf(0.0, dome.hit - dt * 4.0)
	dome.tick -= dt
	var r := float(a.radius)
	var burn: bool = dome.tick <= 0.0
	if burn:
		dome.tick = float(a.tick)
	for e in main.enemies.duplicate():
		var gap: float = e.x - dome.x
		if e.hp <= 0.0 or absf(gap) > r + 0.35:
			continue
		if not main.coop.guest():                # the host moves them
			e.x = move_toward(e.x, dome.x + (r + 0.4) * (1.0 if gap >= 0.0 else -1.0), dt * (9.0 if not main.is_big(e.kind) else 4.0))
			e.hop = 0.0
		if burn and not dome.fake:
			dome.hit = 1.0
			main._damage(e, float(a.dmg) * might("dome"), "burn", "dome")
	for s in main.spits.duplicate():
		if absf(s.x - dome.x) < r and absf(s.x0 - dome.x) > r:
			main.spits.erase(s)
			dome.hit = 1.0
			main.fxl.sparkle(s.x, s.y, Color(0.4, 0.9, 1.0))
	if dome.t <= 0.0:
		dome = {}
		main.sfx.play("ice", 0.7)


func _thing_update(q: Dictionary, dt: float) -> void:
	var a: Dictionary = d.list[q.kind]
	q.kick = maxf(0.0, q.kick - dt * 8.0)
	if q.fall > 0.0:
		q.fall -= dt
		q.y = maxf(0.0, q.fall / DROP * 12.0)
		if q.fall <= 0.0:
			q.y = 0.0
			if q.fake:
				main.fxl.slam(q.x, float(a.land_radius))
			else:
				_quake(q.x, float(a.land), float(a.land_radius), q.kind)
		return
	q.t -= dt
	if q.t <= 0.0:
		things.erase(q)
		main.fxl.boom(q.x, 0.9)
		main.sfx.play("boom", 1.4, -8.0)
		return
	if q.kind == "drone":
		var who: float = main.coop.mate.get("x", main.hero_x) if q.fake else main.hero_x
		var side: float = float(main.coop.mate.get("face", 1)) if q.fake else float(main.hero_face)
		q.x = lerpf(q.x, who - side * 0.9, 1.0 - exp(-dt * 4.0))
		q.y = 3.55 + 0.14 * sin(q.t * 3.1)
		if not q.fake and main.hp > 0.0 and not main.coop.down:
			main.hp = minf(main.hp_max, main.hp + float(a.heal) * dt)
	var foe := _foe(q.x, float(a.range))
	if foe.is_empty():
		return
	q.face = 1 if foe.x >= q.x else -1
	q.cd -= dt
	if q.cd > 0.0:
		return
	q.cd = float(a.rate)
	q.kick = 1.0
	var mz := Vector2(q.x + q.face * (0.95 if q.kind == "turret" else 0.55), 1.32 if q.kind == "turret" else float(q.y) - 0.28)
	var chest := minf(1.5, main.elements.tall(foe) * 0.5)
	main.fxl.flash(mz.x, mz.y, float(q.face), "rifle", "mech")
	main.sfx.play("rifle", 1.25, -9.0)
	main.bullets.append({"x": mz.x - q.face * 0.7, "x0": mz.x, "y": mz.y, "base": mz.y, "slope": (chest - mz.y) / maxf(absf(foe.x - mz.x), 1.0), "off": 0.0, "v": q.face * float(a.speed),
		"life": (float(a.range) + 1.0) / float(a.speed), "age": 0.0, "gun": q.kind, "dmg": 0.0 if q.fake else float(a.dmg) * might(q.kind), "pierce": int(a.pierce), "hit": [], "fake": q.fake, "look": "mini"})


func _foe(x: float, far: float) -> Dictionary:
	var best := {}
	for e in main.enemies:
		if e.hp > 0.0 and absf(e.x - x) < far and main.in_view(e.x) and (best.is_empty() or absf(e.x - x) < absf(best.x - x)):
			best = e
	return best


## Moves the picture of my robot; the one of the mate is moved by src/coop.gd with the same call.
func show_body(m: Dictionary, x: float, face: int, walking: bool, dt: float) -> void:
	var n: Node3D = m.node
	var y := 0.0
	var sit := 0.0
	if m.phase == "fall":
		y = maxf(0.0, m.pt) / DROP * 13.0
		sit = 1.0
	elif m.phase == "climb":
		sit = 1.0
	n.position = Vector3(x, y, 0.02)
	n.scale.x = float(face)
	n.set_flash(clampf(m.flash / 0.12, 0.0, 1.0) * 0.35)
	n.set_wounds(clampf(1.0 - m.hp / m.hpmax, 0.0, 1.0) * 0.8)
	n.stance = "" if sit == 0.0 else "land" if m.phase == "fall" else "open"
	if m.get("salvo", 0) > 0:
		n.stance = "pods"
	n.animate(dt, walking and sit == 0.0, (x - float(m.px)) * face, 0.0)
	m.px = x


func sync(dt: float) -> void:
	if not mech.is_empty():
		show_body(mech, main.hero_x, main.hero_face, main.moving, dt)
