## The expedition, the roguelike of the game: circles of a map with branching ways, fights, a trader, campfires, strange
## meetings and a master at the end of each. Trophies (boons) add up until the hunter falls or walks out with the loot.
## The whole run lives in meta.s.trail, so it can be put down and gone on with. Numbers and words: assets/data/trail.json.
extends RefCounted

const Words := preload("res://src/words.gd")
const Packs := preload("res://src/packs.gd")
const PATH := "res://assets/data/trail.json"

var main: Node3D
var d: Dictionary = {}
var rng := RandomNumberGenerator.new()
var ambush := false              # the fight being played was sprung by an event
var _sum := {}                   # what all the trophies give together; empty = count again


func _init(game: Node3D) -> void:
	main = game
	rng.randomize()
	read_words()


## Reads the data in the language that is on.
func read_words() -> void:
	d = Words.tell(JSON.parse_string(FileAccess.get_file_as_string(PATH)))


## The run being played, empty when there is none.
func run() -> Dictionary:
	return main.meta.s.trail


func on() -> bool:
	return not run().is_empty()


# ---------------------------------------------------------------- the run
## A new run with the weapons that are chosen now.
func start() -> void:
	main.meta.s.trail = {"circle": 0, "row": -1, "col": 0, "map": [], "view": "map", "hp": 1.0, "skulls": 0, "boons": {}, "coins": 0, "gems": 0,
		"kills": 0, "waves": 0, "combo": 0, "guns": main.loadout.duplicate(), "met": [], "offer": [], "stock": [], "rolls": 0, "event": "", "said": "", "sprung": false, "rose": false}
	_sum = {}
	_draw_map()
	open()


## Back to the map of the run, or wherever it was left.
func open() -> void:
	main.game_mode = "rogue"
	main.mode = "trail"
	main._write_save()


## Lays out a circle: rows of places and the ways between them, which never cross.
func _draw_map() -> void:
	var t := run()
	var zone := _zone()
	var rows: Array = []
	for i in range(d.rows.size()):
		var pool: Array = d.rows[i].duplicate()
		pool.shuffle()
		var many := 1 if i == d.rows.size() - 1 else 3 if pool.size() < 4 else rng.randi_range(3, 4)
		var row: Array = []
		for k in range(many):
			var kind: String = pool[k % pool.size()]
			var n := {"k": kind, "place": zone[rng.randi() % zone.size()], "to": []}
			if kind in ["fire", "chest"]:
				n.ev = kind
			elif kind == "event":
				n.ev = _meeting()
			row.append(n)
		rows.append(row)
	for i in range(rows.size() - 1):
		var a: int = rows[i].size()
		var b: int = rows[i + 1].size()
		for k in range(a):
			var lo := k * b / a
			var hi := maxi(lo, ceili(float((k + 1) * b) / a) - 1)
			if hi + 1 < b and k + 1 < a and (k + 1) * b / a >= hi + 1 and rng.randf() < 0.65:
				hi += 1
			rows[i][k].to = range(lo, hi + 1)
	t.map = rows
	t.row = -1
	t.col = 0


## The places of one circle: they come from one part of the game, so that little has to be fetched on the way.
func _zone() -> Array:
	var parts := {}
	for p in main.meta.d.timed.places:
		var key := Packs.of_place(p)
		if not parts.has(key):
			parts[key] = []
		parts[key].append(p)
	var keys: Array = parts.keys().filter(func(k: String) -> bool: return Packs.has(k))
	return parts[keys[rng.randi() % keys.size()]]


## A meeting that has not happened in this run yet.
func _meeting() -> String:
	var t := run()
	var ids: Array = d.events.map(func(e: Dictionary) -> String: return e.id).filter(func(id: String) -> bool: return not id in ["fire", "chest"])
	var fresh := ids.filter(func(id: String) -> bool: return not id in t.met)
	if fresh.is_empty():
		t.met = []
		fresh = ids
	var id: String = fresh[rng.randi() % fresh.size()]
	t.met.append(id)
	return id


## Places that can be gone to now, as columns of the next row.
func ways() -> Array:
	var t := run()
	if int(t.row) < 0:
		return range(t.map[0].size())
	if int(t.row) >= t.map.size() - 1:
		return []
	return t.map[int(t.row)][int(t.col)].to.map(func(x: Variant) -> int: return int(x))


## Where the hunter stands, empty at the start of a circle.
func node() -> Dictionary:
	var t := run()
	return t.map[int(t.row)][int(t.col)] if int(t.row) >= 0 else {}


## How deep the run has got: every row makes the next fight harder.
func depth() -> int:
	return int(run().circle) * int(d.steps) + maxi(0, int(run().row))


## Goes to a place of the next row. False when no way leads there.
func go(col: int) -> bool:
	if not col in ways():
		return false
	var t := run()
	t.row = int(t.row) + 1
	t.col = col
	var n := node()
	t.said = ""
	t.sprung = false
	match n.k:
		"fight", "elite", "boss":
			t.row = int(t.row) - 1               # the step counts once the fight is won
			_fight(n, col)
			return true
		"shop":
			t.view = "shop"
			t.rolls = 0
			_fill_shop()
		_:
			t.view = "event"
			t.event = n.ev
	open()
	return true


# ---------------------------------------------------------------- fights
var _goal := -1                  # the column being fought for


## The rules of a fight on the way, for src/stage.gd.
func stage_of(n: Dictionary, deep: int) -> Dictionary:
	var a: Node3D = main
	var kind: String = n.k if n.k in ["fight", "elite", "boss"] else "elite"
	var s: Array = a.strength()
	var kinds: Array = (a.tuning.rogue.locals.get(n.place, []) as Array).duplicate()
	for k in a.arena.d.tower.crowd.slice(0, 2 + deep / 2):
		if not kinds.has(k):
			kinds.append(k)
	var budget := minf(float(d.budget_max), float(d.budget) + float(d.budget_step) * deep)
	var out := {"id": "trail", "place": n.place, "hp": maxf(1.0, float(s[0]) * float(d.part)) * (1.0 + float(d.hp_growth) * deep) * pow(float(d.circle_hp), int(run().circle)) * (float(d.elite_hp) if kind == "elite" else 1.0),
		"dmg": maxf(1.0, float(s[1]) * float(d.part)) * (1.0 + float(d.dmg_growth) * deep) * pow(float(d.circle_dmg), int(run().circle)), "elite": minf(0.25, float(d.elite) + float(d.elite_step) * deep), "pace": float(d.pace), "crowd": mini(13, 8 + deep / 4)}
	var waves: Array = []
	for i in range(int(d.waves[kind])):
		waves.append(a.arena.crowd(rng, kinds, budget * (0.9 + 0.15 * i)))
	if kind == "elite":
		var big: Array = kinds.filter(func(k: String) -> bool: return not a.is_big(k))
		out.foe = big[rng.randi() % big.size()] if not big.is_empty() else "sieve"
		out.boss_name = a.arena.d.tower.bosses[rng.randi() % a.arena.d.tower.bosses.size()]
		var last: Dictionary = a.arena.crowd(rng, kinds, budget * 0.6)
		last.foe = 1
		waves.append(last)
	elif kind == "boss":
		out.boss_name = d.bosses[int(run().circle) % d.bosses.size()]
		out.boss_hp = float(d.boss_hp)
		waves.append({"boss": 1, "walker": 4})
	out.waves = waves
	return out


func _fight(n: Dictionary, col: int) -> void:
	var t := run()
	_goal = col
	ambush = col < 0
	main.game_mode = "rogue"
	main.loadout.assign(t.guns.filter(func(id: String) -> bool: return main.is_owned(id)))
	main._set_stage(stage_of(n, depth() + (0 if ambush else 1)))
	main._start_run()
	main._write_save()


## The fight is over. True when the run goes on; after a defeat its sums are handed to the results.
func fought(win: bool) -> bool:
	if not on():
		return false
	var t := run()
	t.kills = int(t.kills) + main.kills
	t.coins = int(t.coins) + main.coins
	t.gems = int(t.gems) + main.gems
	t.combo = maxi(int(t.combo), main.best_combo)
	t.waves = int(t.waves) + (main.cur_waves.size() if win else maxi(0, main.wave - 1))
	if not win:
		close(false)
		return false
	if not ambush:
		t.row = int(t.row) + 1
		t.col = _goal
	var kind: String = "elite" if ambush else node().k
	t.hp = clampf(main.hp / main.hp_max + v("meal") / 100.0 + (float(d.boss_heal) / 100.0 if kind == "boss" else 0.0), 0.05, 1.0)
	earn(int(d.skulls.get(kind, 0)))
	if kind == "boss":
		var again: bool = main.meta.stat("circles") > int(t.circle)
		t.gems = int(t.gems) + (int(d.gems_again) if again else int(d.gems[mini(int(t.circle), d.gems.size() - 1)]))
		main.meta.best("circles", int(t.circle) + 1)
	ambush = false
	offer({"fight": 0, "elite": 1, "boss": 2}[kind])
	main.sfx.play("win")
	open()
	return true


## The fight was left through the pause: what it cost stays.
func fled() -> void:
	var t := run()
	t.hp = clampf(minf(float(t.hp), main.hp / maxf(1.0, main.hp_max)), 0.05, 1.0)
	ambush = false
	open()


## Ends the run and hands its sums to the results screen of the side modes.
func close(win: bool) -> void:
	var t := run()
	main.kills = int(t.kills)
	main.best_combo = int(t.combo)
	main.coins = int(float(t.coins) * float(d.pay if win else d.pay_lost))
	main.gems = int(t.gems) if win else int(t.gems) / 2
	main.wave = int(t.waves)
	last = {"circles": int(t.circle) + (1 if t.view == "clear" else 0), "waves": int(t.waves)}
	main.meta.s.trail = {}
	_sum = {}


var last := {"circles": 0, "waves": 0}     # the run that has just ended


## Home with the loot.
func leave() -> void:
	main.game_mode = "rogue"
	var idle: bool = int(run().waves) == 0
	close(true)
	if idle:
		main._write_save()
		main.mode = "missions"
	else:
		main._finish(true)


## The next circle.
func deeper() -> void:
	run().circle = int(run().circle) + 1
	run().view = "map"
	_draw_map()
	open()


# ---------------------------------------------------------------- trophies
## What all the trophies together add to a number, 0 outside of the run.
func v(key: String) -> float:
	if main.game_mode != "rogue" or not on():
		return 0.0
	if _sum.is_empty():
		_sum = {"_": 0.0}
		for id in run().boons:
			var eff: Dictionary = d.boons[id].eff
			for k in eff:
				_sum[k] = float(_sum.get(k, 0.0)) + float(eff[k]) * int(run().boons[id])
	return _sum.get(key, 0.0)


func have(id: String) -> int:
	return int(run().boons.get(id, 0))


## Takes a trophy or a curse.
func take(id: String) -> void:
	run().boons[id] = mini(have(id) + 1, int(d.boons[id].most))
	_sum = {}


## Trophies that can still be taken, of these grades.
func _free(low: int, high: int) -> Array:
	return d.boons.keys().filter(func(id: String) -> bool: return int(d.boons[id].rare) >= low and int(d.boons[id].rare) <= high and have(id) < int(d.boons[id].most))


## `many` different trophies of the grade `low` or better; a common one is now and then a rare one.
func pick(many: int, low: int, luck := 0.0) -> Array:
	var out: Array = []
	for i in range(many):
		var grade := low
		if low == 0 and rng.randf() < float(d.luck[0]) + float(d.luck[1]) * int(run().circle) + luck:
			grade = 1
		var pool: Array = []
		for g in [grade, 1, 0, 2]:                    # when a grade has run out, the next best
			pool = _free(g, g).filter(func(id: String) -> bool: return not id in out)
			if not pool.is_empty():
				break
		if pool.is_empty():
			break
		out.append(pool[rng.randi() % pool.size()])
	return out


## Puts three trophies to choose from on the screen.
func offer(low: int) -> void:
	run().offer = pick(3, low)
	run().view = "trophy"
	if run().offer.is_empty():
		_after()


## Takes one of the trophies offered, or skulls instead (-1).
func choose(i: int) -> void:
	if i < 0:
		run().skulls = int(run().skulls) + int(d.skip)
	else:
		take(run().offer[i])
	run().offer = []
	_after()
	open()


func _after() -> void:
	run().view = "clear" if node().get("k", "") == "boss" else "map"


## Skulls, the money of the run.
func earn(n: int) -> void:
	run().skulls = int(run().skulls) + int(round(n * (1.0 + v("greed"))))


# ---------------------------------------------------------------- the trader
func _fill_shop() -> void:
	run().stock = pick(4, 0, 0.15)


## Skulls a trophy costs here.
func cost(id: String) -> int:
	return int(round(float(d.cost[int(d.boons[id].rare)]) * (1.0 + float(d.cost_step) * int(run().circle))))


func roll_cost() -> int:
	return int(d.reroll) * (1 + int(run().rolls))


func _pay(n: int) -> bool:
	if int(run().skulls) < n:
		return false
	run().skulls = int(run().skulls) - n
	return true


## Buys the thing on shelf `i`; its place stays empty.
func buy(i: int) -> bool:
	var id: String = run().stock[i]
	if id == "" or not _pay(cost(id)):
		return false
	take(id)
	run().stock[i] = ""
	main._write_save()
	return true


func reroll() -> bool:
	if not _pay(roll_cost()):
		return false
	run().rolls = int(run().rolls) + 1
	_fill_shop()
	main._write_save()
	return true


func bandage() -> bool:
	if float(run().hp) >= 1.0 or not _pay(int(d.heal[0])):
		return false
	_heal(float(d.heal[1]))
	main._write_save()
	return true


func _heal(percent: float) -> void:
	run().hp = clampf(float(run().hp) + percent / 100.0, 0.05, 1.0)


# ---------------------------------------------------------------- meetings
func event() -> Dictionary:
	for e in d.events:
		if e.id == run().event:
			return e
	return {}


func curses() -> Array:
	return run().boons.keys().filter(func(id: String) -> bool: return int(d.boons[id].rare) < 0)


## Trophies already taken that can be made stronger.
func _sharp() -> Array:
	return run().boons.keys().filter(func(id: String) -> bool: return int(d.boons[id].rare) >= 0 and have(id) < int(d.boons[id].most))


## Can this answer be given now?
func can(o: Dictionary) -> bool:
	var e: Dictionary = o.eff
	return int(run().skulls) + int(e.get("skulls", 0)) >= 0 and (not e.has("copy") or not _sharp().is_empty()) and (not e.has("cleanse") or not curses().is_empty())


## Gives answer `i`; what came of it is kept in words.
func answer(i: int) -> bool:
	var o: Dictionary = event().options[i]
	if run().said != "" or not can(o):
		return false
	var said: Array = []
	_apply(o.eff, said)
	if o.eff.has("p"):
		var good := rng.randf() < float(o.eff.p)
		said.append(Words.t("Повезло!") if good else Words.t("Не повезло."))
		_apply(o.eff.good if good else o.eff.bad, said)
	run().said = "\n".join(said) if not said.is_empty() else Words.t("Ничего не случилось. Тоже неплохо.")
	open()
	return true


func _apply(e: Dictionary, said: Array) -> void:
	if e.has("hp"):
		_heal(float(e.hp))
		said.append(Words.t("%+d%% здоровья") % int(e.hp))
	if e.has("skulls"):
		run().skulls = int(run().skulls) + int(e.skulls)
		said.append(Words.t("%+d черепов") % int(e.skulls))
	if e.has("boon"):
		for id in pick(1, int(e.boon)):
			take(id)
			said.append(Words.t("Получено: %s") % d.boons[id].name)
	if e.has("curse"):
		var bad := _free(-1, -1)
		if not bad.is_empty():
			var id: String = bad[rng.randi() % bad.size()]
			take(id)
			said.append(Words.t("Получено: %s") % d.boons[id].name)
	if e.has("cleanse"):
		var id: String = curses()[rng.randi() % curses().size()]
		said.append(Words.t("Снято: %s") % d.boons[id].name)
		run().boons.erase(id)
		_sum = {}
	if e.has("copy"):
		var ids := _sharp()
		var id: String = ids[rng.randi() % ids.size()]
		take(id)
		said.append(Words.t("Стал сильнее: %s") % d.boons[id].name)
	if e.has("fight"):
		run().sprung = true
		said.append(Words.t("Засада! Готовься к бою."))


## Leaves the trader or the meeting: on the way again, or into the ambush.
func move_on() -> void:
	if run().sprung:
		run().sprung = false
		run().view = "map"
		_fight(node(), -1)
		return
	run().view = "map"
	open()


# ---------------------------------------------------------------- in the fight
## The hunter's health at the start of a fight, 0..1.
func health() -> float:
	_sum = {}
	return float(run().hp) if on() else 1.0


## How much harder every blow lands.
func might() -> float:
	var k := 1.0 + v("dmg") + minf(float(d.flow_max), v("flow") * main.combo)
	if v("edge") > 0.0 and main.hp < main.hp_max * 0.4:
		k += v("edge")
	return maxf(0.3, k)


## The part of a blow that gets through to the hunter.
func shield() -> float:
	return maxf(float(d.armor_min), 1.0 - v("armor"))


## A hit of the hunter's own weapon: elements that catch, and the hatred of the great.
func strike(e: Dictionary, how: String, weapon: String) -> float:
	if weapon == "" or how in ["burn", "steam"]:
		return 1.0
	if v("burn") > 0.0 and e.burn <= 0.0 and rng.randf() < v("burn"):
		e.burn = float(main.tuning.status.burn_time)
		e.lick = 0.5
	if v("ice") > 0.0 and e.ice <= 0.0 and rng.randf() < v("ice"):
		e.ice = float(d.ice) * (float(main.tuning.status.boss_resist) if main.is_boss(e.kind) else 1.0)
	return 1.0 + (v("big") if main.is_big(e.kind) or e.get("marked", false) or e.get("trait", "") != "" else 0.0)


## An enemy has fallen: skulls, blood for the fang, powder that goes off.
func killed(e: Dictionary) -> void:
	if main.game_mode != "rogue" or not on():
		return
	earn(int(d.skulls.boss if main.is_boss(e.kind) else d.skulls.big if main.is_big(e.kind) or e.get("marked", false) else d.skulls.kill))
	if main.hp > 0.0:
		main.hp = minf(main.hp_max, main.hp + main.hp_max * v("leech"))
	if v("boom") > 0.0 and rng.randf() < v("boom"):
		main.blasts.append({"x": e.x, "t": 0.12, "r": float(d.boom[0]), "dmg": float(d.boom[1]) * main.dmg_mult("grenade"), "ours": true})


## Whoever stands close when the hunter is hurt gets some of it back.
func thorns() -> void:
	if v("thorn") <= 0.0:
		return
	for e in main.enemies.duplicate():
		if e.hp > 0.0 and absf(e.x - main.hero_x) < float(d.thorn[0]):
			main._damage(e, float(d.thorn[1]) * v("thorn") * main.dmg_mult("katana"), "thorn", "")


## The feather burns once in a run.
func rise() -> bool:
	if v("rise") <= 0.0 or run().rose:
		return false
	run().rose = true
	main.hp = main.hp_max * v("rise")
	return true
