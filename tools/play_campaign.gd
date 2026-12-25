## A bot plays stages of the campaign as fast as the machine can, to measure how long they last and how hard they are.
## godot --headless --path . -s tools/play_campaign.gd -- <from> <to> <step> [skill 0..1] [tries]
## godot --headless --path . -s tools/play_campaign.gd -- career [skill] : from nothing to the last stage, buying upgrades
## with the coins it earns and trying a lost stage again; prints a line a chapter and the length of the whole story.
## Anywhere: hero=lisa guns=katana,shotgun ability=dome : the same player with another hero, weapons (far, near) or ability;
## mode=tower floor=12, mode=timed, daily, event ... : that mode with the strength of a player at stage <from>.
## Prints one line a stage: index id won time kills coins hp-left. The upgrades grow with the stage the way a player who
## spends what he earns would have them: see power().
extends SceneTree

var g: Node3D
var think := 0.0
var skill := 0.6
var _blow := {}
var _reads := true
var own := {}                 # what is named on the command line instead of the usual: hero, guns, ability


func _initialize() -> void:
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.ui.set_process(false)
	g.fxl.set_process(false)
	var a: Array = []
	for w in OS.get_cmdline_user_args():
		if "=" in w:
			own[w.get_slice("=", 0)] = w.get_slice("=", 1)
		else:
			a.append(w)
	if a[0] == "career":
		skill = float(a[1]) if a.size() > 1 else 0.6
		await _career(a.size() > 2)
		quit()
		return
	skill = float(a[3]) if a.size() > 3 else 0.6
	var tries := int(a[4]) if a.size() > 4 else 3
	for i in range(int(a[0]), int(a[1]), int(a[2])):
		var sum := [0.0, 0.0, 0.0, 0.0, 0.0]
		for k in range(tries):
			await process_frame
			var r := _play(i, k)
			for q in range(5):
				sum[q] += r[q] / tries
		print("STAGE %d %s win=%.2f time=%.0f kills=%.0f coins=%.0f hp=%.2f%s" % [i, g.tuning.missions[i].id, sum[0], sum[1], sum[2], sum[3], sum[4], " wave=%d" % g.wave if own.has("mode") else ""])
	quit()


## Upgrades of a player at stage i.
func power(i: int) -> void:
	g.upgrades.clear()
	g.meta.s.skills.clear()
	g.stars_best.clear()
	for j in range(i):                              # the road so far, for the abilities it has brought
		g.stars_best[g.tuning.missions[j].id] = 1
	g._front = -1
	g.meta.s.ability = own.get("ability", "mech")   # until the robot is there: the newest one
	g.meta.s.hero = own.get("hero", "vesper")
	g.meta.s.heroes[g.meta.s.hero] = true
	g.owned.minigun = i > 45
	g.owned.plasma = i > 30
	var lv := float(g.upgrade_cap())
	g.loadout = ["rifle" if i <= 30 else "plasma", "shotgun" if i <= 45 else "minigun", "katana"]
	if own.has("guns"):
		g.loadout = Array(own.guns.split(",")) + ["pistol"]
	for id in g.gear.d.order:
		g.upgrades["ab_" + id] = mini(g.gear.d.level.max, int(lv))
	for id in g.loadout + ["armor"]:
		g.owned[id] = true
		g.upgrades[id] = int(lv)
		if id != "armor":
			g.upgrades[id + "/mag"] = int(lv * 0.6)
			g.upgrades[id + "/rate"] = int(lv * 0.5)
	g.total_xp = i * (850 + i)                    # what a stage brought on the average in "career"
	_learn()


const MENU := 40.0        # s between two fights: results, upgrades, the choice of weapons
const LINE := 5.0         # s to read a line of a scene
var purse := 0.0
var spent := 0

## The whole campaign in one go.
func _career(loud: bool) -> void:
	g.owned.clear()
	g.upgrades.clear()
	g.meta.s.skills.clear()
	g.total_xp = 0
	g.stars_best.clear()
	g.loadout = ["rifle", "shotgun", "katana"]
	var hours := 0.0
	var fights := 0.0
	var list: Array = g.tuning.missions
	var tries_ch := 0
	var time_ch := 0.0
	var left_ch := 0.0                              # health left after a won fight
	for i in range(list.size()):
		var story: Dictionary = g.meta.story
		for sid in [list[i].id, story.after.get(list[i].id, "")]:
			if story.scenes.has(sid):
				hours += story.scenes[sid].lines.size() * LINE
		var k := 0
		while k < 40:
			await process_frame                     # frees the fallen of the last fight
			var r := _run(i, k)
			k += 1
			hours += r[1] + MENU
			fights += r[1]
			time_ch += r[1]
			purse += r[3] if r[0] > 0.0 else r[3] * float(g.tuning.death_coin_frac)
			g.total_xp += int(r[2] * float(g.tuning.xp.per_kill) + (float(g.tuning.xp.win_bonus) + 2.0 * float(g.tuning.xp.per_star) if r[0] > 0.0 else 0.0))
			_shopping()
			if loud:
				print("  %d %s try %d win=%d time=%.0f hp=%.2f purse=%.0f" % [i, list[i].id, k, r[0], r[1], r[4], purse])
			if r[0] > 0.0:
				g.stars_best[list[i].id] = 2
				left_ch += r[4]
				break
		tries_ch += k
		if k >= 4:
			print("HARD %d %s %s %s tries=%d" % [i, list[i].id, list[i].get("goal", "waves"), list[i].get("mod", ""), k])
		if k >= 40:
			print("STUCK at ", list[i].id)
			break
		if i % 20 == 19:
			print("CHAPTER %-10s fights=%.2f avg=%.0fs total=%.1fh spent=%d level=%d gun=%d armor=%d hp=%.2f purse=%.0f" % [list[i].id, tries_ch / 20.0, time_ch / tries_ch, hours / 3600.0, spent, g.level(), g.upgrade_level(g.loadout[0]), g.upgrade_level("armor"), left_ch / 20.0, purse])
			left_ch = 0.0
			tries_ch = 0
			time_ch = 0.0
	print("WHOLE %.1f h, fights alone %.1f h" % [hours / 3600.0, fights / 3600.0])


## Buys the cheapest useful thing again and again, new weapons first; spends the points of new levels.
func _shopping() -> void:
	for w in ["plasma", "minigun"]:
		if not g.owned.get(w, false) and purse >= float(g.tuning[w].cost) and spent > 3000:
			purse -= float(g.tuning[w].cost)
			spent += int(g.tuning[w].cost)
			g.owned[w] = true
			g.loadout[0 if w == "plasma" else 1] = w
	while true:
		var best := ""
		var cost := 1e9
		for id in [g.loadout[0], "armor", g.loadout[1], g.loadout[0] + "/rate", g.loadout[1] + "/rate", "armor/mag", g.loadout[0] + "/mag"]:
			if g.upgrade_level(id) < g.upgrade_cap() and g.upgrade_cost(id) < cost:
				best = id
				cost = g.upgrade_cost(id)
		if best == "" or purse < cost:
			break
		purse -= cost
		spent += int(cost)
		g.upgrades[best] = g.upgrade_level(best) + 1
	_learn()


func _learn() -> void:
	for id in ["hp", "dmg", "speed", "heal", "reload", "dash", "regen", "ammo", "crit", "combo", "rage"]:
		while g.meta.learn(id, g.level()):
			pass


func _play(i: int, k: int) -> Array:
	power(i)
	return _run(i, k)


func _run(i: int, k: int) -> Array:
	g.mode = "loadout"
	if own.has("mode"):                             # mode=tower floor=12, mode=timed ...: with the strength of stage i
		g.floor_no = int(own.get("floor", 1))
		g.meta.s.tower = g.floor_no - 1
		g.hunt_id = own.get("boss", "butcher")
		g._set_mode(own.mode)
	else:
		g._set_mission(i)
	g.seed_run = 1000 + i * 7 + k
	seed(g.seed_run)
	if g.game_mode == "rogue":
		g.trail.rng.seed = g.seed_run
	g.set_out()
	var t := 0.0
	var dt := 1.0 / 30.0
	while g.mode in ["play", "perk", "trail"] and t < 2400.0:
		if g.mode == "trail":
			_walk()
			continue
		if g.mode == "perk":
			g._take_perk(g.perk_choices[0])
			g.mode = "play"
		t += dt
		think -= dt
		if think <= 0.0:
			think = lerpf(0.35, 0.1, skill)
			_decide()
		g.step(dt)
		g.fxl.bits.clear()
		g.fxl.marks.clear()
	if g.game_mode == "rogue":                      # circles and waves instead of a victory and the health left
		return [float(g.trail.last.circles), t, float(g.kills), float(g.result.get("gain", 0)), float(g.trail.last.waves)]
	return [float(g.result.get("win", false)), g.play_time, float(g.kills), float(g.coins), maxf(0.0, g.hp / g.hp_max)]


## The expedition between the fights: heals when hurt, else takes what comes.
func _walk() -> void:
	var tr = g.trail
	var hurt: bool = float(tr.run().hp) < 0.5
	match tr.run().view:
		"trophy": tr.choose(0)
		"clear": tr.deeper()
		"shop":
			if hurt:
				tr.bandage()
			for i in range(tr.run().stock.size()):
				tr.buy(i)
			tr.move_on()
		"event":
			var o: Array = tr.event().options
			for turn in range(9):
				if tr.run().said != "" or tr.answer(0 if hurt and turn == 0 else tr.rng.randi() % o.size()):
					break
			tr.move_on()
		_:
			var ways: Array = tr.ways()
			var row: Array = tr.run().map[int(tr.run().row) + 1]
			var like := ways.filter(func(c: int) -> bool: return row[c].k in (["fire", "shop", "event", "chest"] if hurt else ["elite", "chest", "shop"]))
			tr.go(like[0] if not like.is_empty() else ways[tr.rng.randi() % ways.size()])


## The boss hunt: out of the blow when it is seen in time, else to the middle distance, firing all the while.
func _stalk(d: Dictionary) -> void:
	var h: RefCounted = g.hunt
	if h.e.is_empty():
		return
	if not is_same(_blow, h.move) and not (h.vast() and h.move.is_empty()):      # each blow is read or not, and never at once
		_blow = h.move
		_reads = randf() < skill
	var seen: bool = _reads and (h.move.is_empty() or h.move.full - h.move.t > 0.35)
	var to: float = h.advice() if seen else 0.0
	if h.vast():
		_topple(d, h, seen)
		return
	var gap: float = absf(float(h.e.x) - g.hero_x)
	var side := signf(float(h.e.x) - g.hero_x)
	if to == 0.0 and (not seen or not h.danger(g.hero_x + side * (1.0 if gap > 5.6 else -1.0))):
		to = side if gap > 5.6 else -side if gap < 3.6 else 0.0
	if not g.loot.is_empty() and (int(g.ammo.get(g.loadout[0], 0)) < 60 or g.hp < g.hp_max * 0.7) and (not seen or not h.danger(g.hero_x)):
		to = signf(float(g.loot[0].x) - g.hero_x)
	if to != 0.0:
		d["right" if to > 0.0 else "left"] = true
	g.sel = g.loadout[0] if int(g.ammo.get(g.loadout[0], 0)) > 0 else g.loadout[1] if int(g.ammo.get(g.loadout[1], 0)) > 0 else "katana"
	if g.sel == "katana" and gap > 2.8 and to == 0.0:
		d["right" if side > 0.0 else "left"] = true
	d.fire = to == 0.0 or to == side                 # running away the hero looks away
	if h.open > 0.0:
		g.gear.use()
		if g.rage >= 1.0:
			g.ui._edges["rage"] = true


## A titan: out of what is shown on the floor, a dash through the sweeping hand, and fire at whatever is within reach.
func _topple(d: Dictionary, h: RefCounted, seen: bool) -> void:
	seen = seen or h.zones.any(func(z: Dictionary) -> bool: return z.k in ["fire", "acid"] and absf(float(z.x) - g.hero_x) < float(z.w))      # nobody stays in a fire
	var to: float = h.advice() if seen else 0.0
	if not h.move.is_empty() and h.move.d.kind == "sweep" and seen and h.must_dash():
		d["left" if float(h.move.dir) > 0.0 else "right"] = true
		if h.must_dash() and absf(g.hero_x - float(h.hands[h.move.arm].x)) < 2.2:
			g.ui._edges["dash"] = true
		return
	if not h.move.is_empty() and h.move.d.kind == "sweep":
		to = float(h.move.dir) if absf(g.hero_x - float(h.move.x)) < 3.0 and not h.move.on else 0.0      # away from where it comes down, then through
	var side := signf(float(h.e.x) - g.hero_x)
	if to == 0.0 and not g.loot.is_empty() and (int(g.ammo.get(g.loadout[0], 0)) < 60 or g.hp < g.hp_max * 0.7) and not h.danger(g.hero_x):
		to = signf(float(g.loot[0].x) - g.hero_x)
	if to == 0.0 and side != float(g.hero_face):
		to = side
	if to != 0.0:
		d["right" if to > 0.0 else "left"] = true
	g.sel = g.loadout[0] if int(g.ammo.get(g.loadout[0], 0)) > 0 else g.loadout[1] if int(g.ammo.get(g.loadout[1], 0)) > 0 else "katana"
	d.fire = to == 0.0 or to == side
	if h.bared():
		g.gear.use()
		if g.rage >= 1.0:
			g.ui._edges["rage"] = true


func _decide() -> void:
	var d: Dictionary = g.ui._down
	d.left = false
	d.right = false
	d.fire = false
	if g.hunt.on():
		_stalk(d)
		return
	var near: Dictionary = {}
	var gap := 99.0
	var crowd := 0
	for e in g.enemies:
		var x := absf(e.x - g.hero_x)
		if x < 2.2:
			crowd += 1
		if x < gap:
			gap = x
			near = e
	var goal := 0.0
	if g.goal == "reach" and gap > 3.0:
		goal = 1.0
	elif g.goal == "collect" and not g.stage.relics.is_empty():
		var to: float = g.stage.relics[0].x - g.hero_x
		goal = signf(to) if absf(to) > 0.5 else 0.0
	elif not g.loot.is_empty() and g.hp < g.hp_max * 0.7:
		goal = signf(g.loot[0].x - g.hero_x)
	if near.is_empty():
		if goal != 0.0:
			d["right" if goal > 0.0 else "left"] = true
		elif g.camp.is_empty() and absf(g.hero_x - g.lane * 0.5) > 2.0:
			d["right" if g.hero_x < g.lane * 0.5 else "left"] = true
		return
	var side := signf(near.x - g.hero_x)
	g.sel = g.loadout[1] if gap < 3.5 and int(g.ammo.get(g.loadout[1], 0)) > 0 else g.loadout[0]
	if int(g.ammo.get(g.sel, 0)) == 0:
		g.sel = "katana"
	if g.sel == "katana" and gap > 2.4:
		d["right" if side > 0.0 else "left"] = true
	elif goal != 0.0 and gap > 1.6:
		d["right" if goal > 0.0 else "left"] = true
	elif gap < 1.7 and near.kind != "spitter":        # step back and turn to shoot
		if g.dash_cd <= 0.0 and randf() < skill:
			d["right" if side > 0.0 else "left"] = true
			g.ui._edges["dash"] = true
		elif g.sel != "katana" and randf() < 0.5:
			d["left" if side > 0.0 else "right"] = true
	d.fire = true
	if crowd >= 2 or g.hp < g.hp_max * 0.5:
		g.gear.use()
	if g.rage >= 1.0:
		g.ui._edges["rage"] = true
