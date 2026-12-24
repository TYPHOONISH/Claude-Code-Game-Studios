## The rules of the stage being played beyond "shoot them all": its strength, the clock, things to collect, marked
## enemies, champions with a trait of their own, the weather. A stage is a dictionary: a line of
## assets/data/campaign.json, a floor of the Tower or the event of the week. An empty one changes nothing.
extends RefCounted

const Words := preload("res://src/words.gd")

## Numbers of the traits: hp, height, speed and the colour of the glow. Read from assets/data/tuning.json, champions.
var main: Node3D
var m: Dictionary = {}
var relics: Array = []          # things to collect {x, t (seconds stood at it)}
var got := 0
var crowned := 0                # champions killed in this run
var relic_x := 0.0              # where the last one lay
var late := false               # lost to the clock
var stained: Array = []         # clouds a poisonous champion leaves {x, t}


func _init(game: Node3D) -> void:
	main = game


## Takes the rules of a stage; an empty dictionary for the modes that need none.
func take(what: Dictionary) -> void:
	m = what


## Forgets what happened in the last run.
func begin() -> void:
	relics.clear()
	stained.clear()
	got = 0
	crowned = 0
	late = false
	relic_x = main.hero_x


## How strong everybody is on this stage: multipliers of health and of damage.
func hp(wave: int) -> float:
	return float(m.get("hp", 1.0)) * _bend(2) * (1.0 + float(m.get("grow", 0.0)) * (wave - 1))


func dmg() -> float:
	return float(m.get("dmg", 1.0)) * _bend(1) * (1.0 + float(m.get("rise", 0.0)) * maxi(0, main.wave - 1))


## Seconds between two who come: a part of the usual. A road to be walked (escape, escort) keeps its own.
func pace() -> float:
	return float(m.get("pace", 1.0)) * (1.0 if m.has("rule") else _bend(3))


## How many may be on their feet at once.
func crowd() -> int:
	return mini(14, int(m.get("crowd", main.tuning.max_alive)))


func _bend(what: int) -> float:
	return bend(main.tuning.curve, main.cur_mission, what) if main.game_mode == "campaign" else 1.0


## How the strength of stage `i` is bent so that the story grows harder evenly. `curve` holds lines of
## [stage, blows, health, seconds between two who come], measured with tools/play_campaign.gd.
static func bend(curve: Array, i: int, what: int) -> float:
	for k in range(1, curve.size()):
		if i <= int(curve[k][0]):
			return lerpf(curve[k - 1][what], curve[k][what], inverse_lerp(curve[k - 1][0], curve[k][0], i))
	return float(curve.back()[what])


## The same stage in the nightmare: `n` is tuning.json, nightmare.
static func darker(s: Dictionary, n: Dictionary) -> Dictionary:
	var out := s.duplicate()
	out.hp = float(s.get("hp", 1.0)) * float(n.hp) + float(n.hp_add)
	out.dmg = float(s.get("dmg", 1.0)) * float(n.dmg)
	out.elite = float(s.get("elite", 0.0)) + float(n.elite)
	out.pace = float(s.get("pace", 1.0)) * float(n.pace)
	if s.has("crowd"):
		out.crowd = int(s.crowd) + int(n.crowd)
	return out


## Seconds left on the clock, -1 without one.
func clock() -> float:
	return maxf(0.0, float(m.limit) - main.play_time) if m.has("limit") else -1.0


## What has to be done, in words: under the name of the stage and in the fight.
static func task(s: Dictionary) -> String:
	var n := int(s.get("target", 0))
	match s.get("rule", ""):
		"escape": return Words.t("Дойди до самолёта: %d м") % n
		"ride": return Words.t("Пройди поезд насквозь и выйди: %d м") % n
		"escort": return Words.t("Доведи Алису до самолёта: %d м") % n
		"defend": return Words.t("Защити людей: волн %d") % s.waves.size()
	match s.get("goal", "waves"):
		"survive": return Words.t("Продержись %d с") % n
		"kills": return (Words.t("Убей %d за %d с") % [n, int(s.limit)]) if s.has("limit") else Words.t("Убей %d заражённых") % n
		"collect": return Words.t("Собери %d шт.") % n
	if s.has("foe"):
		return Words.t("Цель: %s") % s.boss_name
	if s.has("boss_name"):
		return Words.t("Босс: %s") % s.boss_name
	return Words.t("Отбей волны: %d") % s.waves.size()


## What the first banner of a fight calls for; "" when it is simply the first wave.
static func call_out(s: Dictionary) -> String:
	match s.get("rule", ""):
		"escape": return Words.t("ПРОРВИСЬ К САМОЛЁТУ!")
		"ride": return Words.t("ВЫБЕРИСЬ ИЗ ПОЕЗДА!")
		"escort": return Words.t("БЕРЕГИ АЛИСУ!")
		"defend": return Words.t("ЗАЩИТИ ЛЮДЕЙ!")
	match s.get("goal", "waves"):
		"survive": return Words.t("ПРОДЕРЖИСЬ!")
		"kills": return Words.t("УСПЕЙ ЗА %d СЕКУНД!") % int(s.limit) if s.has("limit") else Words.t("УБЕЙ %d!") % int(s.get("target", 0))
		"collect": return Words.t("СОБЕРИ %d!") % int(s.get("target", 0))
	return ""


## The icon of its kind.
static func icon(s: Dictionary) -> String:
	if s.has("rule"):
		return {"escape": "dash", "escort": "medkit", "defend": "armor", "ride": "dash"}[s.rule]
	if s.has("foe"):
		return "crit"
	if s.has("boss_name"):
		return "king"
	if s.has("limit"):
		return "rate"
	return {"survive": "hourglass", "kills": "skull", "collect": "magnet"}.get(s.get("goal", "waves"), "horde")


# ---------------------------------------------------------------- champions
## Dresses a fresh enemy as the marked one of the stage or, by chance, as a champion.
func crown(e: Dictionary, marked: bool) -> void:
	var c: Dictionary = main.tuning.champions
	if marked:
		e.marked = true
		e.trait = ""
		e.hp = float(c.marked_hp) * hp(1)
		e.hpmax = e.hp
		return
	if main.is_big(e.kind) or main.rng.randf() >= float(m.get("elite", 0.0)):
		return
	var kinds: Array = c.traits.keys()
	e.trait = kinds[main.rng.randi() % kinds.size()]
	e.hp *= float(c.hp)
	e.hpmax = e.hp
	main._floater(e.x, 3.4, Words.t(c.traits[e.trait].name), Color(String(c.traits[e.trait].glow)))


## A number of the trait this enemy has, or 1.
func trait_v(e: Dictionary, key: String) -> float:
	var t: String = e.get("trait", "")
	return float(main.tuning.champions.traits[t].get(key, 1.0)) if t != "" else 1.0


## How many times more coins he pays.
func purse(e: Dictionary) -> int:
	return int(m.get("purse", 1)) * int(main.tuning.champions.marked_coins if e.get("marked", false) else main.tuning.champions.coins if e.get("trait", "") != "" else 1)


## The colour an enemy glows with, transparent for the ordinary ones.
func glow(e: Dictionary) -> Color:
	if e.get("marked", false):
		return Color(1.0, 0.72, 0.2)
	var t: String = e.get("trait", "")
	return Color(String(main.tuning.champions.traits[t].glow)) if t != "" else Color(0, 0, 0, 0)


## A champion fell: his last trick and his purse.
func fallen(e: Dictionary) -> void:
	var c: Dictionary = main.tuning.champions
	if e.get("marked", false) or e.get("trait", "") != "":
		crowned += 1
		main.meta.add("champions")
	if e.get("marked", false):
		main.gems += int(c.marked_gems)
		main.fxl.reward("gem", e.x, int(c.marked_gems))
		return
	if e.get("trait", "") == "":
		return
	match e.trait:
		"bomb": main.blasts.append({"x": e.x, "t": 0.45, "r": float(c.traits.bomb.blast), "dmg": float(c.traits.bomb.blast_dmg)})
		"toxic": stained.append({"x": e.x, "t": float(c.traits.toxic.cloud)})
	main.loot.append({"x": clampf(e.x, main.left_edge + 1.0, main.lane), "kind": "medkit" if main.rng.randf() < 0.5 else "ammo", "t": 0.0})


# ---------------------------------------------------------------- every step
func tick(dt: float) -> void:
	var keep: Array = []
	for s in stained:
		s.t -= dt
		if absf(main.hero_x - s.x) < float(main.tuning.champions.traits.toxic.reach):
			main._hurt(float(main.tuning.champions.traits.toxic.sting))
		if main.rng_fx.randf() < dt * 14.0:
			main.fxl._fog(s.x + main.rng_fx.randf_range(-1.3, 1.3), main.rng_fx.randf_range(0.1, 1.0), Color(0.45, 0.95, 0.3), 0.9, 0.9)
		if s.t > 0.0:
			keep.append(s)
	stained = keep
	for e in main.enemies:
		if e.get("trait", "") == "leech" and e.hp < e.hpmax:
			e.hp = minf(e.hpmax, e.hp + e.hpmax * float(main.tuning.champions.traits.leech.heal) * dt)
	if main.goal == "collect" and main.mode == "play":
		_collect(dt)


## In a shared fight the leader says where the things lie and how many are found.
func told(n: int, lies: Array) -> void:
	if n > got:
		_found(relic_x, n)
	relics.clear()
	for q in lies:
		if q is Array and q.size() >= 2:
			relic_x = float(q[0])
			relics.append({"x": relic_x, "t": float(q[1])})


func _found(x: float, n: int) -> void:
	got = n
	main.fxl.sparkle(x, 1.0, Color(0.5, 1.0, 1.0))
	main.sfx.play("level")
	main._floater(x, 3.2, "%d/%d" % [got, main.goal_target], Color(0.6, 1.0, 1.0))


func _collect(dt: float) -> void:
	if main.coop.guest():
		return
	var c: Dictionary = main.tuning.collect
	if relics.is_empty() and got < main.goal_target:
		var x := relic_x
		for i in range(12):                          # far enough to be a walk
			x = main.rng.randf_range(2.0, main.lane - 2.0)
			if absf(x - relic_x) >= float(c.far):
				break
		relic_x = x
		relics.append({"x": x, "t": 0.0})
	for r in relics.duplicate():
		if absf(main.hero_x - r.x) < float(c.reach) and not main.coop.down or main.coop.standing().any(func(m: Dictionary) -> bool: return absf(m.x - r.x) < float(c.reach)):
			r.t += dt
			if r.t >= float(c.time):
				relics.erase(r)
				_found(r.x, got + 1)
		else:
			r.t = maxf(0.0, r.t - dt * 0.5)


## Is the goal reached, and has the time run out?
func done() -> bool:
	return main.goal == "collect" and got >= main.goal_target


func timed_out() -> bool:
	late = m.has("limit") and main.play_time >= float(m.limit)
	return late
