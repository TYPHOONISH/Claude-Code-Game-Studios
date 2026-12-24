## Fire, frost and lightning: what they do to the enemies, how they work together, and the tricks of the monsters that
## came with them (the leap of the hound, the crystal rain and the blinks of the Third). Numbers: tuning.status and the
## lines of the weapons. In a game for two the host counts all of it; the other phone only sees it (`mask`).
extends RefCounted

const Words := preload("res://src/words.gd")
const Shots := preload("res://src/shots.gd")
enum {ICE = 1, BURN = 2, ZAP = 4}

var main: Node3D
var falls: Array = []          # crystals on their way: {x, t, full, r, dmg}
var barrels: Array = []        # red barrels on the lane: {x, hp, fuse}


func clear() -> void:
	falls.clear()
	barrels.clear()


func _d() -> Dictionary:
	return main.tuning.status


## Bits of what an enemy suffers from, for the other phone.
func mask(e: Dictionary) -> int:
	return (ICE if e.ice > 0.0 else 0) | (BURN if e.burn > 0.0 else 0) | (ZAP if e.zap > 0.0 else 0)


## The other phone shows what the host has counted.
func show(e: Dictionary, bits: int) -> void:
	if e.ice > 0.0 and not bits & ICE:
		_ice_off(e)
	e.ice = 0.5 if bits & ICE else 0.0
	e.burn = 0.5 if bits & BURN else 0.0
	e.zap = 0.3 if bits & ZAP else 0.0


## Can it not move at all? The great ones only slow down.
func held(e: Dictionary) -> bool:
	return (e.ice > 0.0 or e.zap > 0.0) and not main.is_boss(e.kind)


## How fast it may walk now, 0..1.
func pace(e: Dictionary) -> float:
	return float(_d().boss_pace) if e.ice > 0.0 or e.zap > 0.0 else 1.0


## A hit lands: puts the element of the weapon on the enemy and counts what two of them do together. Returns the damage.
func strike(e: Dictionary, how: String, weapon: String, d: float) -> float:
	if how in ["burn", "steam"]:
		return d
	var s := _d()
	var firm: float = float(s.boss_resist) if main.is_boss(e.kind) else 1.0
	if e.ice > 0.0 and weapon != "cryo":
		if how in ["katana", "shotgun", "grenade"]:
			d += float(s.shatter) * main.dmg_mult("cryo")
			_ice_off(e)
			_note(e, Words.t("РАСКОЛ!"), Color(0.6, 0.95, 1.0))
		elif weapon == "flamer":
			_ice_off(e)
			_steam(e)
		return d
	match weapon:
		"cryo":
			e.ice = maxf(e.ice, float(main.tuning.cryo.freeze) * (1.0 + main._axis("cryo", 1) / 100.0) * firm)
			e.burn = 0.0
		"flamer":
			if e.burn <= 0.0:
				e.lick = 0.5
			e.burn = float(s.burn_time)
		"tesla":
			e.zap = maxf(e.zap, float(s.stun) * firm)
			if main.tuning[e.kind].get("wet", false):
				d *= float(s.wet)
	return d


func _note(e: Dictionary, text: String, c: Color) -> void:
	main._floater(e.x, 3.4, text, c)
	main.meta.add("combos")


## The ice bursts off.
func _ice_off(e: Dictionary) -> void:
	e.ice = 0.0
	main.shots.burst(e.x, tall(e) * 0.5, Shots.style("cryo"), 7, 0.4, tall(e) * 0.35)
	main.fxl.shower(e.x, tall(e) * 0.5, Shots.style("cryo"), 8)
	main.sfx.play("ice")


## Fire on ice: a cloud of hot steam that scalds everyone around.
func _steam(e: Dictionary) -> void:
	_note(e, Words.t("ПАР!"), Color(1.0, 0.95, 0.85))
	main.sfx.play("steam")
	main.fxl.steam(e.x, float(_d().steam_radius))
	for o in main.enemies.duplicate():
		if o.hp > 0.0 and absf(o.x - e.x) < float(_d().steam_radius):
			main._damage(o, float(_d().steam) * main.dmg_mult("flamer"), "steam", "flamer")


func tall(e: Dictionary) -> float:
	return float(main.tuning[e.kind].height)


## Timers and the bite of the fire.
func tick(dt: float) -> void:
	for e in main.enemies.duplicate():
		e.zap = maxf(0.0, e.zap - dt)
		e.coat_t = maxf(0.0, e.coat_t - dt)
		if main.coop.guest() or e.hp <= 0.0:
			continue
		if e.ice > 0.0:
			e.ice -= dt
			if e.ice <= 0.0:
				_ice_off(e)
		if e.burn > 0.0:
			e.burn = maxf(0.0, e.burn - dt)
			e.lick -= dt
			if e.lick <= 0.0:
				e.lick = 0.5
				main._damage(e, float(_d().burn_dps) * 0.5 * main.dmg_mult("flamer"), "burn", "flamer")
	_falls_update(dt)
	_barrels_update(dt)


## What covers a living enemy now: [material, how much of it 0..1].
func coat(e: Dictionary) -> Array:
	if e.ice > 0.0:
		return ["ice", 0.8]
	if e.burn > 0.0:
		return ["lava", 0.42 + 0.12 * sin(main.play_time * 17.0 + e.seed)]
	if e.zap > 0.0:
		return ["volt", 0.4]
	if e.coat_t > 0.0 and e.look != "":
		return [Shots.style(e.look).get("coat", ""), minf(0.75, e.coat_t * 2.2)]
	return ["", 0.0]


# ---------------------------------------------------------------- lightning
## A bolt from (x, y) that leaps from one enemy to the next. `fake`: drawn for the other player, hurts nobody here.
func chain(x: float, y: float, face: float, id: String, look: String, fake := false) -> void:
	var p: Dictionary = main.tuning[id]
	var from := Vector2(x, y)
	var hurt: float = float(p.dmg) * main.dmg_mult(id)
	var hit: Array = []
	var at := x - face * 0.8
	var far := float(p.range)
	for i in range(int(p.chain) + 1):
		var best := {}
		for e in main.enemies:
			var dx: float = (e.x - at) * (face if i == 0 else 1.0)
			if e.hp > 0.0 and not hit.has(e) and absf(dx) < far and (i > 0 or dx > 0.0) and (best.is_empty() or absf(e.x - at) < absf(best.x - at)):
				best = e
		if best.is_empty():
			break
		hit.append(best)
		var to := Vector2(best.x, minf(1.6, tall(best) * 0.5))
		main.fxl.bolt(from, to, look)
		main.fxl.strike(to.x, to.y, face, look)
		best.look = look
		best.coat_t = 0.4
		if not fake:
			main._damage(best, hurt, "bullet", id)
		hurt *= float(p.fade)
		from = to
		at = best.x
		far = float(p.leap)
	if hit.is_empty():                           # into the empty air and down to the floor
		main.fxl.bolt(from, Vector2(x + face * randf_range(2.6, 4.2), 0.05), look)


# ---------------------------------------------------------------- the tricks of the monsters
## The hound throws itself over the last metres. True while it is in the air.
func leap(e: Dictionary, d: Dictionary, dx: float, dt: float) -> bool:
	if not d.has("leap"):
		return false
	if e.hop > 0.0:
		e.hop = maxf(0.0, e.hop - dt)
		e.x += e.face * float(d.leap_speed) * dt
		e.moving = false
		if absf(dx) < float(d.reach) * 0.8 and not e.bit:
			e.bit = true
			_bite(e, float(d.dmg))
		return true
	if e.cd <= 0.0 and absf(dx) < float(d.leap) and absf(dx) > float(d.reach) and main.in_view(e.x):
		e.hop = float(d.leap_time)
		e.bit = false
		e.cd = float(d.attack_cd)
		e.atk = 0.4
		main.sfx.play("bark")
		main.coop.tell(["attack", e.id])
	return false


## The other tricks a kind may have in the data: a rush, a jump through nothing, healing the others, closing its wounds.
## True while it is busy with one.
func tricks(e: Dictionary, d: Dictionary, dx: float, dt: float) -> bool:
	if d.has("regrow"):
		e.whole = 0.0 if e.flash > 0.0 else float(e.get("whole", 0.0)) + dt
		if e.whole > 2.0 and e.hp < e.hpmax:
			e.hp = minf(e.hpmax, e.hp + e.hpmax * float(d.regrow) * 0.01 * dt)
	if d.has("mend"):
		e.trick = float(e.get("trick", 1.5)) - dt
		if e.trick <= 0.0 and main.in_view(e.x):
			e.trick = float(d.mend_cd)
			_mend(e, d)
	if d.has("blink"):
		e.trick = float(e.get("trick", 1.0)) - dt
		if e.trick <= 0.0 and main.in_view(e.x) and absf(dx) > float(d.blink) + 0.6:
			e.trick = float(d.blink_cd)
			blink(e, e.x + signf(dx) * float(d.blink))
			return true
	if not d.has("charge"):
		return false
	e.trick = maxf(0.0, float(e.get("trick", 1.0)) - dt)
	if float(e.get("brace", 0.0)) > 0.0:         # it paws the ground: the moment to get away
		e.brace -= dt
		e.moving = false
		e.cd = 0.08
		if e.brace <= 0.0:
			e.run = float(d.charge_time)
			e.bit = false
			e.way = signf(dx)
			main.sfx.play("dash", 0.8)
		return true
	if float(e.get("run", 0.0)) > 0.0:
		e.run -= dt
		e.face = int(e.way)
		e.x += e.way * float(d.charge) * dt
		e.moving = true
		e.cd = float(d.attack_cd) * 0.6
		if int(main.play_time * 30.0) % 3 == 0:
			main.fxl.dust(e.x - e.way * 0.4, e.way, 1.6)
		if absf(dx) < 0.95 and not e.bit:
			e.bit = true
			e.atk = 0.4
			main.coop.tell(["attack", e.id])
			_bite(e, float(d.dmg) * 1.3)
		return true
	if e.trick <= 0.0 and absf(dx) > 2.2 and absf(dx) < float(d.charge) * float(d.charge_time) + 1.6 and main.in_view(e.x):
		e.trick = float(d.charge_cd)
		e.brace = 0.5
		main.sfx.play("growl", 1.3)
		main.coop.tell(["brace", e.id])
		return true
	return false


## The orderly's needle: everyone near him but himself gets some of their health back.
func _mend(e: Dictionary, d: Dictionary) -> void:
	var some := false
	for o in main.enemies:
		if o != e and o.hp > 0.0 and o.hp < o.hpmax and absf(o.x - e.x) < float(d.mend_r) and not main.is_boss(o.kind):
			o.hp = minf(o.hpmax, o.hp + o.hpmax * float(d.mend))
			main.fxl.sparkle(o.x, 1.4, Color(0.3, 1.0, 0.8))
			some = true
	if some:
		e.atk = 0.4
		main.coop.tell(["attack", e.id])
		main.sfx.play("heal", 0.7, -4.0)
		main._floater(e.x, 3.3, Words.t("ЛЕЧИТ!"), Color(0.3, 1.0, 0.8))


## What a blow of this kind does to my hero besides the wound. `from`: where it came from.
func sting(d: Dictionary, from: float) -> void:
	if main.gear.riding() or main.gear.sheltered(main.hero_x) or main.coop.down:
		return
	if d.has("steal") and main.coins > 0:
		var n := mini(main.coins, int(d.steal))
		main.coins -= n
		main._floater(main.hero_x, 3.4, Words.t("ШТРАФ: -%d") % n, Color(1.0, 0.7, 0.3))
	if d.has("chill"):
		main.web_t = float(d.chill)
		main.web_look = "ice"
		main._floater(main.hero_x, 3.4, Words.t("ХОЛОДНО!"), Color(0.6, 0.92, 1.0))
	if d.has("stun"):
		main.web_t = maxf(main.web_t, float(d.stun))
		main.web_look = "stun"
	if d.has("pull"):
		main.pull_v = signf(from - main.hero_x) * float(d.pull) * 6.0
		main._floater(main.hero_x, 3.4, Words.t("НА КРЮЧКЕ!"), Color(0.8, 0.9, 1.0))


func _bite(e: Dictionary, dmg: float) -> void:
	match main.prey_of(e)[1]:
		"mate": main.coop.tell(["hurt", dmg, e.kind, snappedf(e.x, 0.1)])
		"hero":
			main._hurt(dmg)
			sting(main.tuning[e.kind], e.x)
		"friend": main._hurt_friend(dmg)
		"camp": main._hurt_camp(dmg)


## The Third: keeps her distance, throws shards, calls the crystal rain, blinks away and whistles for the hounds.
func queen(e: Dictionary, d: Dictionary, dx: float, dt: float) -> void:
	var pace: float = float(d.speed) * pace(e) * (1.35 if e.phase2 else 1.0)
	var side := signf(dx) if dx != 0.0 else 1.0
	e.moving = absf(dx) > 5.5 or not main.in_view(e.x)
	if e.moving:
		e.x += side * pace * dt
	if e.volley > 0:
		e.volley_t -= dt
		if e.volley_t <= 0.0:
			e.volley -= 1
			e.volley_t = 0.28
			e.atk = 0.4
			main.coop.tell(["attack", e.id])
			main._spit(e, float(d.spit_speed), float(d.dmg), "shard")
	if e.cd > 0.0 or not main.in_view(e.x):
		return
	e.cd = float(d.attack_cd) * (0.7 if e.phase2 else 1.0)
	e.atk = 0.4
	main.coop.tell(["attack", e.id])
	match e.turn % 4:
		0:
			e.volley = 3 if not e.phase2 else 5
			e.volley_t = 0.2
		1:
			var n := 4 if not e.phase2 else 7
			var xs: Array = []
			for i in range(n):
				xs.append(snappedf(main.prey_of(e)[0] + (i - (n - 1) * 0.5) * 1.9 + randf_range(-0.4, 0.4), 0.01))
			xs.shuffle()
			rain(xs, float(d.rain_dmg))
			main.coop.tell(["rain", xs, float(d.rain_dmg)])
		2:
			blink(e, clampf(main.prey_of(e)[0] + side * randf_range(4.0, 5.2), main.left_edge + 1.0, main.lane + main.CAM_OVER - 1.0))
			e.volley = 1
			e.volley_t = 0.7
		3:
			main.sfx.play("roar", 1.5)
			for i in range(1 if not e.phase2 else 2):
				main._spawn("hound")
	e.turn += 1


## Vanishes in a cloud of violet mist and steps out of another one at x.
func blink(e: Dictionary, x: float) -> void:
	var s := Shots.style("shard")
	for at in [e.x, x]:
		main.fxl.shower(at, 1.9, s, 9)
		main.fxl.cloud(at, 1.7, s, 7, 1.5)
	main.sfx.play("void")
	e.x = x
	e.px = x
	main.coop.tell(["blink", e.id, snappedf(x, 0.01)])


## Crystals fall on the places `xs`, one after another; circles on the floor warn of them.
func rain(xs: Array, dmg: float) -> void:
	for i in range(mini(xs.size(), 12)):
		var t := 1.0 + 0.13 * i
		falls.append({"x": float(xs[i]), "t": t, "full": t, "r": 0.85, "dmg": dmg})


func _falls_update(dt: float) -> void:
	for f in falls.duplicate():
		f.t -= dt
		if f.t > 0.0:
			continue
		falls.erase(f)
		var s := Shots.style("shard")
		main.sfx.play("ice", 0.8)
		main.shake = maxf(main.shake, 0.3)
		main.shots.burst(f.x, 0.4, s, 5, 0.3, 0.3)
		main.fxl.shower(f.x, 0.4, s, 7)
		main.fxl.cloud(f.x, 0.5, s, 3, 0.8)
		if absf(main.hero_x - f.x) < f.r:        # each phone counts its own hero
			main._hurt(f.dmg)
		if not main.friend.is_empty() and absf(main.friend.x - f.x) < f.r:
			main._hurt_friend(f.dmg)


# ---------------------------------------------------------------- red barrels
## Stands the barrels of the place on the lane; not in a game for two and not where people must be protected.
func place_barrels() -> void:
	var b: Dictionary = main.tuning.barrels
	if main.rule() in ["coop", "defend"] or main.goal == "reach":
		return
	for i in range(int(b.count.get(main.bg, 0))):
		barrels.append({"x": main.hero_x + (4.2 + 3.1 * (i / 2)) * (1.0 if i % 2 == 0 else -1.0), "hp": float(b.hp), "fuse": -1.0, "hit": 0.0})
	barrels = barrels.filter(func(q: Dictionary) -> bool: return q.x > main.left_edge + 1.0 and q.x < main.lane + main.CAM_OVER - 1.0)


## A round, a flame or a blade touches the barrels between x0 and x1.
func knock(x0: float, x1: float, dmg: float) -> void:
	for q in barrels:
		if q.fuse < 0.0 and q.x > minf(x0, x1) - 0.25 and q.x < maxf(x0, x1) + 0.25:
			q.hp -= dmg
			q.hit = 1.0
			if q.hp <= 0.0:
				q.fuse = float(main.tuning.barrels.fuse)
				main.sfx.play("fire")


func _barrels_update(dt: float) -> void:
	for q in barrels.duplicate():
		q.hit = maxf(0.0, q.hit - dt * 6.0)
		if q.fuse < 0.0:
			continue
		q.fuse -= dt
		if randf() < dt * 30.0:
			main.fxl.lick(q.x + randf_range(-0.2, 0.2), 1.1)
		if q.fuse <= 0.0:
			barrels.erase(q)
			main.blasts.append({"x": q.x, "t": 0.0, "r": float(main.tuning.barrels.radius), "dmg": float(main.tuning.barrels.dmg)})
